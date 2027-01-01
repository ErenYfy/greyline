--!strict
-- What an enemy does about someone it knows of: cover, going round, going in, a
-- grenade.
local Cover = require("./Cover")
local Instincts = require("./Instincts")
local Memory = require("./Memory")
local Natures = require("./Natures")
local Quiet = require("./Quiet")
local Rooms = require("./Rooms")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Throw = Thoughts.Throw
type Mind = Thoughts.Mind
type Fight = Thoughts.Fight

local flat, plain, between, leashed = Thoughts.flat, Thoughts.plain, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE, HURT = Thoughts.REACH, Thoughts.ARRIVE, Thoughts.HURT
local UNDER = 0.45 -- how often it stays down to shoot, where that works

local Fights = {}

local LOST = 3.5 -- seconds out of sight before it changes plan
local OWN_BLAST = 42 -- never throws one closer than this to itself or a friend
local THROW_FAR = 105
local CLOSE = 26 -- studs: too near to bother with cover
-- Studs: whoever has a gun comes no closer than this to somebody they see, and
-- backs off from somebody who comes closer still.
local KEEPS, GIVE_WAY, STRIDE = 12, 8, 4
local BACK = { 7, 4, 2.5 } -- studs they back off at once, where there is room
local TOO_NEAR = 7 -- studs between friends in a fight
local WINDOW = 34 -- studs it goes for a window to shoot from
local HITS = 2 -- behind the same cover before it looks for another
local BAD = 3 -- places it remembers as bad
local THROUGH = 45 -- studs to somebody behind a door that are worth a few rounds
local REMEMBERS = 4 -- seconds since they knew where they are
local SHIFT = 2 -- times up from one place before it thinks of another
local HOP = 14 -- studs forward or back to the next cover
local SHUT = 0.5 -- seconds it takes them to see that the gun points into something
local GLOW = 15 -- studs round a fire where everybody sees them
local LOOKS = { 0.7, 45 } -- seconds after which, and studs within which it steps back to where it saw them
local OUT = { 2.5, 5, 9 } -- studs they go for a free way
local BARREL = Vector3.new(0, 3.6, 0) -- from the feet to a gun at the shoulder
local LOSING = 0.5 -- of its health: goes back instead of forward
local FLASH = 1.2 -- seconds it shoots at where a gun flashed in the dark
local WAIT = 3 -- seconds it waits for a friend to shoot before it goes round
local STALK = 22 -- studs from where someone was at which it slows down
local ONWARD = 0.8 -- how often the next step in the open goes the same way
local ASIDE = 5 -- studs
local STEPS = 10 -- studs to cover it still walks with an empty gun

local function newFight(who: any, now: number): Fight
	return {
		who = who,
		since = now,
		spot = nil,
		phase = "go",
		till = 0,
		empty = 0,
		role = nil,
		straight = false,
		roleTill = 0,
		goal = nil,
		post = nil,
		nextCover = 0,
		nextBlind = 0,
		step = nil,
		side = nil,
		stepTill = 0,
		hits = 0,
		peeks = 0,
		bad = {},
		dry = false,
		way = nil,
		waited = nil,
		free = nil,
		freeTill = 0,
		saw = nil,
	}
end

-- Gives this cover up. `bad` remembers it as a place not to come back to.
local function leaveCover(f: Fight, bad: boolean)
	local spot = f.spot
	if spot and bad then
		table.insert(f.bad, spot.position)
		if #f.bad > BAD then
			table.remove(f.bad, 1)
		end
	end
	f.spot, f.empty, f.hits, f.peeks = nil, 0, 0, 0
end

local function takeCover(f: Fight, spot: Cover.Spot)
	f.spot, f.phase, f.empty, f.hits, f.peeks = spot, "go", 0, 0, 0
end

-- Cover it won't go to: taken by a friend, or it was shot at there.
local function avoided(m: Mind, f: Fight): { Vector3 }
	local list = Squad.taken(m.squad, m)
	return table.move(f.bad, 1, #f.bad, #list + 1, list)
end

-- Comes up somewhere else than the last time: the other side of the same wall, or
-- other cover, nearer when it's bold and further away when it's losing.
local function elsewhere(m: Mind, w: World, b: Body, f: Fight, spot: Cover.Spot, c: Memory.Contact)
	if f.peeks < 1 or w.random() >= m.character.switches then
		return
	end
	local eye = c.position + Cover.EYE
	if f.peeks >= SHIFT and not Squad.moving(m.squad, m) then
		local toward = (c.position - b.position) * Vector3.new(1, 0, 1)
		local distance = toward.Magnitude
		local losing = b.health < LOSING
		local closer = not losing and distance > CLOSE and w.random() < m.kind.bold
		if (losing or closer) and distance > 1 then
			local from = b.position + toward.Unit * (if closer then HOP else -HOP)
			local taken = avoided(m, f)
			table.insert(taken, spot.position)
			local new = Cover.find(w, from, eye, 18, false, w.random(), taken)
			if new and flat(new.position, b.position) > 5 and Cover.shoots(w, new, eye) then
				if not leashed(m, new.position) then
					takeCover(f, new)
					return
				end
			end
		end
	end
	local other = Cover.other(w, spot, eye, if w.random() < 0.5 then 1 else -1)
	if other and not leashed(m, other.position) then
		f.spot, f.peeks = other, 0
		if flat(other.position, b.position) > ARRIVE then
			f.phase = "go"
		end
	end
end

-- Whether now is the time for a new magazine: behind something, and not while a
-- friend does the same unless there's nothing left in it.
local function reloads(m: Mind, b: Body): boolean
	if not b.spares then
		return false
	elseif b.rounds < b.magSize * 0.2 and m.character.reloads > 0 then
		return true
	end
	return b.rounds < b.magSize * m.character.reloads and not Squad.loading(m.squad, m)
end

-- Behind something: down, up, shoot, down again.
-- Out from behind a wall and back is a step or two, straight there: no way to look
-- for, which would say that it's there already.
local function aside(w: World, b: Body, to: Vector3?): boolean?
	return if to
			and flat(b.position, to) < ASIDE
			and w.clear(b.position + Cover.LOW, to + Cover.LOW)
		then true
		else nil
end

local function fromCover(m: Mind, w: World, b: Body, f: Fight, spot: Cover.Spot, c: Memory.Contact): Order
	local order = plain("cover")
	order.look = c.position + REACH
	local distance = flat(b.position, spot.position)
	if f.phase == "go" then
		if distance <= ARRIVE then
			f.phase, f.till = "hide", w.now + between(w, 0.5, 1.4)
		else
			order.move, order.pace = spot.position, "run"
			if c.visible and flat(c.position, b.position) < 60 then
				order.target, order.pace = c, "jog"
			else
				order.look = nil
			end
			return order
		end
	end
	if f.phase == "hide" then
		order.crouch = true
		order.move = if distance > 1.5 then spot.position else nil
		order.near = aside(w, b, order.move)
		order.reload = reloads(m, b)
		if c.visible and flat(c.position, b.position) < 45 then
			order.target = c -- they came round the corner
		end
		if
			w.now >= f.till
			and w.now >= m.low
			and not b.reloading
			and not (order.reload and b.rounds < b.magSize * 0.35)
		then
			elsewhere(m, w, b, f, spot, c)
			if f.phase == "go" then
				return order -- off to the next one
			end
			f.phase, f.till = "peek", w.now + between(w, 1.8, 3.6)
			-- Nobody should know where the head comes up next.
			f.under = spot.under ~= nil and w.random() < UNDER
			f.empty += 1
			f.peeks += 1
		end
		return order
	end
	local under = if f.under then spot.under else nil
	local peek, lean = spot.peek, spot.lean
	if under then
		peek, lean, order.crouch = under.at, under.lean, true
	end
	local short = flat(b.position, peek)
	order.move = if short > (if lean then 0.4 else 1) then peek else nil
	order.near = aside(w, b, order.move)
	order.lean = if short < 2 then lean else nil
	order.pace = "jog"
	order.target = c
	if c.visible then
		f.empty = 0
	elseif f.empty >= 2 and w.now >= f.nextBlind and w.now - c.knownAt < 8 then
		order.blind = b.rounds > b.magSize * 0.4
	end
	if not order.blind and not c.visible then
		order.target = nil
	end
	local rattled = w.now - m.hurtAt < 0.4
	if w.now >= f.till or rattled or b.rounds <= 0 then
		f.phase, f.till = "hide", w.now + between(w, 0.9, if rattled then 3 else 2)
		if order.blind then
			f.nextBlind = w.now + between(w, 3, 6)
		end
	end
	return order
end

local function inTheOpen(m: Mind, w: World, b: Body, f: Fight, c: Memory.Contact): Order
	local order = plain("shoot")
	order.look, order.target = c.position + REACH, c
	local distance = flat(c.position, b.position)
	if w.now >= f.stepTill then
		f.stepTill = w.now + between(w, 1, 2.6)
		local toward = (c.position - b.position) * Vector3.new(1, 0, 1)
		local side = if toward.Magnitude > 0.1 then toward.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
		-- Mostly on the same way as before: back and forth on one spot looks lost.
		local same = f.side and f.side:Dot(side) > 0 or f.side == nil and w.random() < 0.5
		if f.side and w.random() > ONWARD then
			same = not same
		end
		local way = if same then side else -side
		-- Away from a friend who stands too close, so they aren't one big target.
		local crowd = Squad.beside(m.squad, m, b.position, TOO_NEAR * math.min(1, m.character.apart))
		if crowd then
			way = if (b.position - crowd):Dot(side) >= 0 then side else -side
			f.step = nil
		end
		f.side = way
		if m.kind.bold > w.random() and distance > 30 then
			way += toward.Unit
		end
		-- Steps now and then; standing still shoots better.
		f.step = if crowd or w.random() < 0.65 then w.ground(b.position + way * between(w, 5, 9)) else nil
	end
	local step = f.step
	if step and not leashed(m, step) and flat(b.position, step) > 1.5 then
		order.move, order.pace = step, "jog"
	elseif distance > 90 then
		order.crouch = true -- steadier, and smaller
	end
	return order
end

-- The dark next to the fire they sat at: everybody out there sees them, and they
-- see nobody.
local function outOfLight(m: Mind, w: World, b: Body, c: Memory.Contact): Vector3?
	if w.dark ~= true or w.haunts == nil then
		return nil
	end
	for _, haunt in w.haunts(b.position, GLOW) do
		if haunt.kind == "fire" then
			local way = (b.position - haunt.at) * Vector3.new(1, 0, 1)
			way = if way.Magnitude > 0.5 then way.Unit else Vector3.xAxis
			local from = (c.position - haunt.at) * Vector3.new(1, 0, 1)
			from = if from.Magnitude > 0.5 then from.Unit else -way
			-- Behind it first, seen from them, else to the side.
			for _, to in { way - from, way:Cross(Vector3.yAxis), -way:Cross(Vector3.yAxis), way } do
				local at = to.Magnitude > 0.1 and w.ground(haunt.at + to.Unit * (GLOW + 5)) or nil
				if at and not leashed(m, at) then
					return at
				end
			end
		end
	end
	return nil
end

-- The best way back from somebody who is too close: as far away from them as the
-- room lets it, past them on one side if there is nothing but wall behind it.
local function backwards(w: World, b: Body, from: Vector3): Vector3?
	local away = (b.position - from) * Vector3.new(1, 0, 1)
	local straight = if away.Magnitude > 0.1 then away.Unit else -b.look
	local best, most = nil, away.Magnitude + 0.8
	for _, far in BACK do
		if best then
			break -- shorter steps only where there is no room for longer ones
		end
		for turn = -2, 2 do
			local way = CFrame.Angles(0, turn * math.pi / 4, 0):VectorToWorldSpace(straight)
			local room = w.ground(b.position + way * far)
			if room and flat(room, from) > most and w.clear(b.position + Cover.LOW, room + Cover.LOW) then
				best, most = room, flat(room, from)
			end
		end
	end
	return best
end

-- It sees them over a sill or a table, but the gun is lower than the eyes and
-- would only hit that. Up from the knees, then to the nearest place from where the
-- barrel has a free way too.
local function unblock(m: Mind, w: World, b: Body, f: Fight, order: Order, c: Memory.Contact)
	local shut = b.shut
	if shut == nil or not c.visible or order.target == nil or order.pace == "run" then
		f.free, f.freeTill = nil, 0
		return
	end
	order.crouch = false
	if shut < SHUT then
		return
	end
	if w.now >= f.freeTill then
		f.free, f.freeTill = nil, w.now + 2.5
		local eye, chest = c.position + Cover.EYE, c.position + Cover.CHEST
		local least = math.min(flat(b.position, c.position) - 3, KEEPS)
		local turn = w.random() * math.pi * 2
		for _, far in OUT do
			for i = 1, 8 do
				local angle = turn + i * math.pi / 4
				local at = w.ground(b.position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * far)
				if
					at
					and flat(at, c.position) > least
					and not leashed(m, at)
					and w.clear(at + BARREL, chest)
					and w.clear(at + Cover.EYE, eye)
					and w.clear(b.position + Cover.LOW, at + Cover.LOW)
				then
					f.free = at
					break
				end
			end
			if f.free then
				break
			end
		end
		if f.spot then
			leaveCover(f, true) -- no good to shoot from
			f.nextCover = w.now + 3
		end
	end
	local free = f.free
	if free and flat(free, b.position) > 0.8 then
		order.state, order.move, order.pace, order.lean = "shoot", free, "jog", nil
	elseif free == nil and not leashed(m, c.position) and flat(b.position, c.position) > KEEPS then
		order.state, order.move, order.pace, order.lean = "shoot", c.position, "jog", nil
	end
end

-- Nobody with a gun walks into somebody they see. A blade has to.
local function keepApart(w: World, b: Body, order: Order, c: Memory.Contact)
	if not (b.armed and c.visible) or order.strike or order.heal then
		return
	end
	local distance = flat(b.position, c.position)
	local goal = order.move
	local ends = if goal then flat(goal, c.position) else distance
	if distance < GIVE_WAY and ends < KEEPS then
		-- Whoever is on the way out already keeps going.
		order.move, order.pace, order.lean = nil, "walk", nil
		if not b.stuck then
			-- With a wall behind it, at least a step to the side.
			order.move = backwards(w, b, c.position) or (if ends >= distance - 1 then goal else nil)
		end
	elseif goal and ends < KEEPS and ends < distance and distance < KEEPS + STRIDE then
		order.move = nil -- close enough; from further off they may well come
	else
		return
	end
	order.look, order.target = c.position + REACH, order.target or c
	order.crouch = order.crouch and order.move == nil
end

-- They slipped behind a door just now, and wood stops no bullet.
local function throughDoor(m: Mind, w: World, b: Body, c: Memory.Contact, distance: number): boolean
	return w.thin ~= nil
		and b.armed
		and b.rounds > b.magSize * 0.25
		and distance < THROUGH
		and w.now - c.knownAt < REMEMBERS
		and w.thin(b.position + Cover.EYE, c.position + Cover.CHEST)
		and Squad.shootsThrough(m.squad, m, w.now, between(w, 0.5, 1), between(w, 2, 4))
end

-- They're out of sight. Someone goes round, someone keeps watch, someone walks in.
local function lost(m: Mind, w: World, b: Body, f: Fight, c: Memory.Contact): Order?
	local distance = flat(c.position, b.position)
	if f.role == nil or w.now >= f.roleTill then
		local before = f.role
		f.post = nil
		Squad.stopFlanking(m.squad, m)
		f.goal = nil
		local holds = m.kind.nature == "hold"
			or m.kind.nature == "shift"
			or m.kind.nature == "post"
			or m.character.habit == "crew" -- until all of them come
		if holds then
			if before == "hold" then
				return nil -- nothing for a while: have a careful look
			end
			f.role, f.roleTill = "hold", w.now + between(w, 9, 16)
		elseif before == nil and not leashed(m, c.position) and Squad.mayFlank(m.squad, m, w.now) then
			f.way = Rooms.round(w, b.position, c.position, math.clamp(distance * 0.8, 20, 70))
			f.goal, f.waited = if f.way then f.way[1] else nil, w.now
		end
		if f.role == "hold" and f.roleTill > w.now then
			f.goal = nil
		elseif f.goal then
			Squad.flank(m.squad, m, w.now)
			f.role, f.roleTill = "flank", w.now + 22
		elseif before == "hold" or (before == nil and w.random() < m.kind.bold) then
			f.role, f.roleTill = "push", w.now + 25
		elseif before == "push" or before == "flank" then
			return nil -- went there, nobody home
		else
			f.role, f.roleTill = "hold", w.now + between(w, 5, 12)
		end
	end
	if f.role == "push" and leashed(m, c.position) then
		f.role, f.roleTill = "hold", w.now + between(w, 8, 14)
	end

	local order = plain(f.role :: string)
	order.look = c.position + REACH
	order.reload = reloads(m, b)
	if f.role ~= "flank" then
		order.look = Quiet.aim(m, w, b, c.position)
	end
	if f.role == "hold" then
		order.crouch = true
		if throughDoor(m, w, b, c, distance) then
			order.target, order.blind, order.look = c, true, c.position + REACH
			return order
		end
		-- Indoors it waits in a corner for them to come through the door or up the
		-- stairs.
		if f.post == nil and w.now >= f.nextCover then
			f.nextCover = w.now + 4
			f.post = Rooms.ambush(w, b.position, c.position, Squad.taken(m.squad, m))
		end
		local post = f.post
		if post then
			order.look = post.look
			if flat(b.position, post.at) > 2 and not b.stuck then
				order.move, order.pace, order.crouch = post.at, "jog", false
			end
			return order
		end
		if w.now >= f.nextBlind and w.now - c.knownAt < 10 and Squad.busy(m.squad, m, w.now) then
			-- Keeps their head down while a friend goes round, or straight in.
			order.target, order.blind = c, b.rounds > b.magSize * 0.4
			if w.now > f.nextBlind + 1 then
				f.nextBlind = w.now + between(w, 2, 4)
			end
		end
		return order
	end
	local goal = f.goal
	if f.role == "flank" and goal then
		local way: { Vector3 } = f.way or {}
		if f.waited then
			-- Not before somebody keeps their head down.
			if not Squad.covered(m.squad, m, w.now) and w.now - f.waited < WAIT then
				order.crouch = true
				return order
			end
			f.waited = nil
		end
		if flat(b.position, goal) <= ARRIVE and way[2] then
			table.remove(way, 1)
			f.goal, order.move = way[1], way[1]
			order.pace, order.look = "run", nil
			return order
		elseif flat(b.position, goal) <= ARRIVE or b.stuck then
			f.role, f.roleTill, f.goal = "push", w.now + 20, nil
			Squad.stopFlanking(m.squad, m)
		else
			order.move, order.pace, order.look = goal, "run", nil
			return order
		end
	end
	if distance <= 6 or b.stuck then
		return nil
	end
	-- The two ways can start in opposite directions, so it sticks to one.
	if distance <= 30 then
		f.straight = true
	elseif distance > 45 then
		f.straight = false
	end
	order.move = if f.straight then c.position else w.ground(c.position + m.lane) or c.position
	order.pace = if distance > 60 then "run" else "jog"
	if m.character.stalks and distance < STALK then
		order.pace = "walk"
	end
	if distance > 60 then
		order.look = nil
	end
	return order
end

-- Someone it can't see is sitting behind something: get them out with a grenade.
local function throwing(m: Mind, w: World, b: Body, f: Fight, c: Memory.Contact): Throw?
	local unseen = w.now - c.seenAt
	if c.visible or unseen < 1.2 or w.now - c.knownAt > 9 or b.healing or b.reloading then
		return nil
	end
	-- Only while it stands behind something or keeps watch anyway.
	if not (f.role == "hold" or f.role == "push" or (f.spot ~= nil and f.phase == "hide")) then
		return nil
	end
	if not Squad.mayThrow(m.squad, w.now) then
		return nil
	end
	local distance = flat(c.position, b.position)
	local friend = Squad.nearest(m.squad, m, c.position)
	if b.grenades.frag and distance > OWN_BLAST and distance < THROW_FAR and friend > OWN_BLAST then
		return { sort = "frag", at = c.position }
	end
	if b.grenades.flash and f.role == "push" and m.flashedFor ~= c.who then
		if distance > 22 and distance < THROW_FAR then
			return { sort = "flash", at = c.position }
		end
	end
	return nil
end

-- Not a round left for the gun: out of here, and once nobody follows, that was it.
local function outOfRounds(m: Mind, w: World, b: Body, c: Memory.Contact): Order
	m.fight, m.search, m.patrolTo, m.post = nil, nil, nil, nil
	Squad.stopFlanking(m.squad, m)
	if not c.visible and w.now - c.seenAt > LOST * 2 then
		Memory.forget(m.memory, c.who)
		m.running = nil
		return plain("patrol")
	end
	local order = Instincts.getAway(m, w, b, c)
	order.heal, order.target = false, nil
	if order.move == nil and c.visible then
		return Instincts.empty(m, w, b, c) or order -- nowhere to hide
	end
	return order
end

function Fights.fighting(m: Mind, w: World, b: Body, c: Memory.Contact): Order
	if b.armed and b.rounds <= 0 and not b.spares and not b.reloading then
		return outOfRounds(m, w, b, c)
	end
	local f = m.fight
	if f == nil or f.who ~= c.who then
		local old = f
		f = newFight(c.who, w.now)
		if old and old.spot and Cover.shields(w, old.spot, c.position + Cover.EYE) then
			-- Somebody else now, but what it hides behind is good against them too.
			f.spot, f.phase, f.till, f.bad = old.spot, old.phase, old.till, old.bad
		end
		-- Shoots first when it has the drop on someone, and looks for cover after.
		f.nextCover = w.now + (if c.visible then between(w, 0.8, 2.2) else 0)
		m.fight, m.frozen = f, m.frozen and w.now - m.hurtAt < 4
	end
	assert(f, "deciding a fight without one")
	m.search, m.patrolTo, m.post = nil, nil, nil
	m.wary = w.now + 60
	if c.visible then
		f.role, f.post, f.saw = nil, nil, b.position
		Squad.stopFlanking(m.squad, m)
	end

	local eye = c.position + Cover.EYE
	local distance = flat(c.position, b.position)
	local spot = f.spot
	if spot then
		local useless = b.stuck and f.phase == "go"
		-- Hiding on the wrong side of the wall is not hiding, and where it was hit
		-- twice they know where it is.
		local flanked = c.visible and f.phase == "hide" and not Cover.shields(w, spot, eye)
		local known = f.hits >= HITS and f.phase ~= "go"
		if useless or flanked or known or f.empty > 3 then
			leaveCover(f, flanked or known)
			spot = nil
			f.nextCover = w.now + (if flanked or known then 0 else 2)
		end
	end

	local order: Order? = Natures.fight(m, w, b, c, f.since)
	local far = m.kind.reach or b.reach
	local beyond = far ~= nil and distance > far and (c.visible or w.now - c.seenAt < LOST)
	if beyond and spot and f.phase ~= "go" and Cover.shields(w, spot, eye) then
		f.phase, f.till = "hide", math.max(f.till, w.now + 1) -- as good as any other place
	elseif order == nil and beyond then
		order = Natures.away(m, w, b, c) -- waits where they can't see it, or gets closer unseen
	end
	if order then
		-- Knows what to do already.
		leaveCover(f, false)
	elseif spot then
		order = fromCover(m, w, b, f, spot, c)
	else
		local hurt = w.now - m.hurtAt < HURT or w.now < m.low
		local dry = b.reloading or b.rounds <= 0
		if dry and not f.dry then
			f.nextCover = w.now -- an empty gun can't wait for the next look round
		end
		f.dry = dry
		local dark = outOfLight(m, w, b, c)
		local wants = hurt or dry or dark ~= nil or (c.visible and distance > CLOSE)
		if wants and w.now >= f.nextCover then
			f.nextCover = w.now + between(w, 1.5, 3)
			local taken = avoided(m, f)
			local found = Rooms.window(w, b.position, eye, WINDOW, taken)
				or Cover.find(w, b.position, eye, 38, false, w.random(), taken)
			local use = found ~= nil and (hurt or dry or Cover.shoots(w, found, eye))
			if found and far and not (hurt or dry) and flat(found.position, c.position) > far then
				use = false -- his gun doesn't get that far
			end
			if found and use and not leashed(m, found.position) then
				takeCover(f, found)
				order = fromCover(m, w, b, f, found, c)
			end
		end
		if order == nil and dark and not b.stuck and distance > KEEPS then
			local out = plain("shoot")
			out.move, out.pace, out.look, out.target =
				dark, "run", c.position + REACH, if c.visible then c else nil
			order = out
		end
	end
	if order == nil then
		if c.visible or w.now - c.seenAt < LOST then
			order = inTheOpen(m, w, b, f, c)
			if not c.visible and order then
				order.target = nil
				-- Lost them by a step of its own: takes it back.
				local saw = f.saw
				local gone = w.now - c.seenAt
				if saw and gone > LOOKS[1] and distance < LOOKS[2] and b.rounds > 0 and not b.reloading then
					if flat(saw, b.position) < 1 or b.stuck then
						f.saw = nil -- they really are gone
					elseif not leashed(m, saw) then
						order.move, order.pace = saw, "jog"
					end
				end
			end
		else
			order = lost(m, w, b, f, c)
			if order == nil then
				Squad.stopFlanking(m.squad, m)
				Memory.forget(m.memory, c.who)
				m.fight = nil
				Quiet.startSearch(m, w, c.position, c.velocity)
				order = plain("search")
			end
		end
	end
	assert(order, "no decision")
	unblock(m, w, b, f, order, c)
	keepApart(w, b, order, c)
	if far and distance > far then
		order.target, order.blind = nil, false
	end
	local flash = c.flashAt
	if order.target == nil and flash and w.now - flash < FLASH and order.pace ~= "run" and not order.heal then
		-- Sees nothing but the flash in the dark, and shoots at that.
		if b.rounds > 0 and not b.reloading and not (far and distance > far) then
			order.target, order.blind, order.look = c, true, c.position + REACH
		end
	end
	order.throw = order.throw or throwing(m, w, b, f, c)
	if b.rounds <= 0 and b.spares then
		-- Two steps from cover it takes those first.
		local near = f.spot ~= nil and f.phase == "go" and flat(b.position, f.spot.position) < STEPS
		order.reload = not near or b.stuck
	end
	if c.visible and w.now - m.shouted > m.character.calls then
		local first = m.shouted < f.since
		m.shouted = w.now
		if order.say == nil and not m.kind.quiet then
			local points = first and m.character.signs >= 1 and #m.squad.members > 1
			order.say = if points then "there" else "contact"
		end
		Squad.call(m.squad, m, c, w.now)
	end
	if m.character.signs >= 2 and order.say == nil and not order.reload and not order.heal then
		if Squad.waves(m.squad, m, w.now) then
			order.say = "go"
		end
	end
	return order
end

return Fights
