--!strict
-- What an enemy decides to do. It knows only what its Memory holds, asks the
-- map through World, and answers with an Order. The server carries orders out
-- in Roblox; the tests carry them out in a small made-up world.
local Cover = require("./Cover")
local Kinds = require("./Kinds")
local Memory = require("./Memory")
local Natures = require("./Natures")
local Rooms = require("./Rooms")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

local flat, plain, about, between, leashed =
	Thoughts.flat, Thoughts.plain, Thoughts.about, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE, HURT = Thoughts.REACH, Thoughts.ARRIVE, Thoughts.HURT

export type World = Thoughts.World
export type Body = Thoughts.Body
export type Pace = Thoughts.Pace
export type Throw = Thoughts.Throw
export type Words = Thoughts.Words
export type Order = Thoughts.Order
export type Mind = Thoughts.Mind
type Fight = Thoughts.Fight
type Bomb = Thoughts.Bomb
type Broken = Thoughts.Broken
type Search = Thoughts.Search

local Mind = {}

local LOST = 3.5 -- seconds out of sight before it changes plan
local SEARCH_PLACES = 5
local NOTICE = 0.35 -- seconds until it understands what just landed there
local DUD = 5 -- seconds it stays away from one that never goes off
local BLAST = 48 -- studs from a grenade at which it runs
local OWN_BLAST = 42 -- never throws one closer than this to itself or a friend
local THROW_FAR = 105
local HANDS_UP = 45 -- studs: from further away it runs instead of giving up
local SAFE = 70 -- studs from the last place it knows of someone
local CLOSE = 26 -- studs: too near to bother with cover
local TOO_NEAR = 7 -- studs between friends in a fight
local WINDOW = 34 -- studs it goes for a window to shoot from
local LISTEN = 45 -- seconds before it waits for a noise again

function Mind.new(kind: Kinds.Kind, home: Vector3, squad: Squad.Squad): Mind
	local m: Mind = {
		kind = kind,
		home = home,
		memory = Memory.new(),
		squad = squad,
		fight = nil,
		search = nil,
		running = nil,
		runTill = 0,
		broken = nil,
		tested = false,
		bomb = nil,
		flashedFor = nil,
		hurtAt = -math.huge,
		wary = 0,
		shouted = -math.huge,
		patrolTo = nil,
		restTill = 0,
		lane = Squad.lane(squad),
		glance = nil,
		glanceTill = 0,
		post = nil,
		listened = -math.huge,
		charge = nil,
		litAt = nil,
		screened = -math.huge,
		slip = nil,
		nextSlip = 0,
		calls = kind.calls,
		nextCall = 0,
		rage = false,
		toll = nil,
		body = nil,
		nextBody = 0,
	}
	Squad.join(squad, m)
	return m
end

-- Hit by a bullet. It can tell roughly which way it came from.
function Mind.hurt(m: Mind, w: World, by: any?, from: Vector3?, at: Vector3)
	m.hurtAt = w.now
	m.wary = w.now + 60
	if by ~= nil and from ~= nil then
		Memory.told(m.memory, by, about(w, from, 2 + 0.12 * flat(from, at)), w.now)
	end
end

-- A noise, or a bullet going past. `position` is already a guess.
function Mind.hear(m: Mind, w: World, who: any?, position: Vector3, weight: number, at: Vector3)
	if flat(position, at) <= m.kind.curious then
		Memory.hear(m.memory, who, position, weight, w.now)
	end
	m.wary = math.max(m.wary, w.now + 20)
end

-- A bullet cracked past without hitting.
function Mind.nearMiss(m: Mind, w: World, who: any?, from: Vector3, at: Vector3)
	m.hurtAt = math.max(m.hurtAt, w.now - 1)
	m.wary = w.now + 60
	Memory.hear(m.memory, who, about(w, from, 4 + 0.2 * flat(from, at)), 1, w.now)
end

-- A live grenade it can see, on every look. A new one takes a moment to sink in.
function Mind.grenade(m: Mind, w: World, position: Vector3, at: Vector3)
	if flat(position, at) > BLAST then
		return
	end
	local bomb = m.bomb
	if bomb == nil then
		m.bomb = { position = position, since = w.now, to = nil }
		m.wary = w.now + 60
		return
	end
	if flat(bomb.position, position) > 6 then
		bomb.to = nil -- it rolled on
	end
	bomb.position = position
end

-- It went off. Whatever it was running from is over.
function Mind.bang(m: Mind)
	m.bomb = nil
end

---------------------------------------------------------------------------
-- Getting away

-- Behind something the blast can't get through, or simply as far as it can.
local function dodge(w: World, b: Body, bomb: Bomb): Order
	local order = plain("dodge")
	order.pace = "run"
	if bomb.to == nil then
		local heart = bomb.position + Vector3.new(0, 1.5, 0)
		local spot = Cover.find(w, b.position, heart, 27, false, w.random(), nil)
		if spot then
			bomb.to = spot.position
		else
			local away = (b.position - bomb.position) * Vector3.new(1, 0, 1)
			away = if away.Magnitude > 0.5 then away.Unit else about(w, Vector3.zero, 1)
			local side = away:Cross(Vector3.yAxis)
			for _, way in { away, away + side * 0.8, away - side * 0.8, side, -side } do
				bomb.to = if way.Magnitude > 0.1 then w.ground(b.position + way.Unit * 32) else nil
				if bomb.to then
					break
				end
			end
		end
	end
	local to = bomb.to
	if to and flat(b.position, to) > 1.5 and not b.stuck then
		order.move = to
	else
		order.crouch = true -- as small as it gets
	end
	return order
end

-- Can't see a thing. Bold ones shoot at where someone just was.
local function blinded(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order
	local order = plain("blind")
	order.crouch = true
	if threat then
		order.look = threat.position + REACH
		if m.kind.bold > 0.38 and w.now - threat.seenAt < 2 and flat(threat.position, b.position) < 80 then
			order.target, order.blind = threat, true
		end
	end
	return order
end

-- Runs until nobody is near, never shooting back.
local function flee(m: Mind, w: World, b: Body, broken: Broken, threat: Memory.Contact?): Order?
	local quiet = w.now - m.hurtAt > 6
	if
		threat == nil or (quiet and w.now - threat.seenAt > 8 and flat(threat.position, b.position) > SAFE)
	then
		if threat then
			Memory.forget(m.memory, threat.who)
		end
		m.broken = nil
		m.patrolTo, m.restTill = nil, w.now + 10
		return nil
	end
	local order = plain("flee")
	order.pace = "run"
	local to = broken.to
	if to == nil or flat(b.position, to) <= ARRIVE or b.stuck then
		broken.to = nil
		local away = (b.position - threat.position) * Vector3.new(1, 0, 1)
		away = if away.Magnitude > 0.5 then away.Unit else about(w, Vector3.zero, 1)
		local side = away:Cross(Vector3.yAxis) * (if w.random() < 0.5 then 1 else -1)
		-- Another way each time, so it doesn't run into the same wall again.
		local ways = { away, away + side * 0.6, away - side * 0.6, side, -side }
		for i = 0, #ways - 1 do
			local way = ways[(broken.tries + i) % #ways + 1]
			if way.Magnitude > 0.1 then
				broken.to = w.ground(b.position + way.Unit * between(w, 35, 55))
			end
			if broken.to then
				broken.tries += i + (if b.stuck then 1 else 0)
				break
			end
		end
	end
	order.move = broken.to
	order.crouch = broken.to == nil -- cornered
	return order
end

-- Badly hurt, some of them have had enough. Nil when this one fights on.
local function losingIt(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order?
	local broken = m.broken
	if broken == nil then
		if m.tested or threat == nil or b.health >= m.kind.nerve then
			return nil
		end
		m.tested = true
		if w.random() >= m.kind.breaks then
			return nil
		end
		local up = threat.visible and flat(threat.position, b.position) < HANDS_UP
		local new: Broken =
			{ up = up, till = w.now + between(w, 5, 9), hurtAt = m.hurtAt, to = nil, tries = 0 }
		m.broken = new
		m.fight, m.search, m.running = nil, nil, nil
		Squad.stopFlanking(m.squad, m)
		if not up then
			local order = flee(m, w, b, new, threat)
			if order then
				order.say = "flee"
			end
			return order
		end
		local order = plain("yield")
		order.look, order.crouch, order.say = threat.position + REACH, true, "surrender"
		return order
	end
	if not broken.up then
		return flee(m, w, b, broken, threat)
	end
	-- Runs when they shoot anyway, look away, or let it be.
	if threat and w.now < broken.till and m.hurtAt <= broken.hurtAt and w.now - threat.seenAt < 1.5 then
		local order = plain("yield")
		order.look, order.crouch = threat.position + REACH, true
		return order
	end
	broken.up = false
	local order = flee(m, w, b, broken, threat)
	if order then
		order.say = "flee"
	end
	return order
end

local function wantsOut(m: Mind, b: Body, threat: Memory.Contact?): boolean
	if b.healing then
		return true
	elseif b.heals <= 0 or m.rage then
		return false -- nothing to gain by running
	end
	local bad = b.health < m.kind.nerve or (b.bleeding and b.health < 0.75)
	-- Nobody patches a scratch while someone stands in front of them.
	return bad and not (threat ~= nil and threat.visible and flat(threat.position, b.position) < 14)
end

local function getAway(m: Mind, w: World, b: Body, threat: Memory.Contact?): Order
	local order = plain("retreat")
	if threat == nil then
		order.heal, order.crouch = true, true
		return order
	end
	local eye = threat.position + Cover.EYE
	local spot = m.running
	if spot == nil or (w.now > m.runTill and not Cover.shields(w, spot, eye)) then
		spot = Cover.find(w, b.position, eye, 40, true, w.random(), Squad.taken(m.squad, m))
		m.running = spot
		m.runTill = w.now + 3
	end
	local distance = flat(threat.position, b.position)
	if b.grenades.smoke and threat.visible and distance > 22 and Squad.mayThrow(m.squad, w.now) then
		-- Puts smoke between them.
		local toward = (threat.position - b.position) * Vector3.new(1, 0, 1)
		order.throw = { sort = "smoke", at = b.position + toward.Unit * math.min(18, distance * 0.5) }
	end
	if spot and flat(b.position, spot.position) > ARRIVE and not b.stuck and not b.healing then
		order.move, order.pace = spot.position, "run"
		return order
	end
	order.crouch = true
	order.look = threat.position + REACH
	if threat.visible and not b.healing then
		order.target = threat -- caught in the open: fight
	else
		order.heal = true
	end
	return order
end

---------------------------------------------------------------------------
-- Fighting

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
		stepTill = 0,
	}
end

-- Behind something: down, up, shoot, down again.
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
		order.reload = b.rounds < b.magSize * 0.6 and b.spares
		if c.visible and flat(c.position, b.position) < 45 then
			order.target = c -- they came round the corner
		end
		if w.now >= f.till and not b.reloading and not (order.reload and b.rounds < b.magSize * 0.35) then
			f.phase, f.till = "peek", w.now + between(w, 1.8, 3.6)
			f.empty += 1
		end
		return order
	end
	order.move = if flat(b.position, spot.peek) > 1 then spot.peek else nil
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
	order.reload = b.rounds <= 0
	local distance = flat(c.position, b.position)
	if w.now >= f.stepTill then
		f.stepTill = w.now + between(w, 1, 2.6)
		local toward = (c.position - b.position) * Vector3.new(1, 0, 1)
		local side = if toward.Magnitude > 0.1 then toward.Unit:Cross(Vector3.yAxis) else Vector3.xAxis
		local way = if w.random() < 0.5 then side else -side
		-- Away from a friend who stands too close, so they aren't one big target.
		local crowd = Squad.beside(m.squad, m, b.position, TOO_NEAR)
		if crowd then
			way = if (b.position - crowd):Dot(side) >= 0 then side else -side
			f.step = nil
		end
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

-- They're out of sight. Someone goes round, someone keeps watch, someone walks in.
local function lost(m: Mind, w: World, b: Body, f: Fight, c: Memory.Contact): Order?
	local distance = flat(c.position, b.position)
	if f.role == nil or w.now >= f.roleTill then
		local before = f.role
		f.post = nil
		Squad.stopFlanking(m.squad, m)
		f.goal = nil
		local holds = m.kind.nature == "hold" or m.kind.nature == "shift" or m.kind.nature == "post"
		if holds then
			if before == "hold" then
				return nil -- nothing for a while: have a careful look
			end
			f.role, f.roleTill = "hold", w.now + between(w, 9, 16)
		elseif before == nil and not leashed(m, c.position) and Squad.mayFlank(m.squad, m, w.now) then
			local away = (b.position - c.position) * Vector3.new(1, 0, 1)
			away = if away.Magnitude > 1 then away.Unit else Vector3.xAxis
			local side = away:Cross(Vector3.yAxis) * (if w.random() < 0.5 then 1 else -1)
			local wide = math.clamp(distance * 0.8, 20, 70)
			f.goal = w.ground(c.position + (side + away * 0.25).Unit * wide)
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
	order.reload = b.rounds < b.magSize * 0.6 and b.spares
	if f.role == "hold" then
		order.crouch = true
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
		if flat(b.position, goal) <= ARRIVE or b.stuck then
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

-- What came of an order to throw. `bang` is where it will go off, nil when there
-- was no way to get it there.
function Mind.threw(m: Mind, w: World, throw: Throw, bang: Vector3?)
	if bang == nil then
		m.squad.nextThrow = math.max(m.squad.nextThrow, w.now + 3)
		return
	end
	Squad.threw(m.squad, w.now)
	local f = m.fight
	if throw.sort == "flash" and f then
		m.flashedFor = f.who
	end
end

local function startSearch(m: Mind, w: World, around: Vector3, running: Vector3)
	local places = {}
	for _, place in Rooms.hiding(w, around, running, Squad.searched(m.squad, m), SEARCH_PLACES) do
		if m.kind.nature ~= "post" and not leashed(m, place) then
			table.insert(places, place)
		end
	end
	m.search = { around = around, places = places, waitTill = w.now + 1.5, turn = w.random() * 6 }
	m.wary = w.now + 60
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
	local order = getAway(m, w, b, c)
	order.heal, order.target = false, nil
	return order
end

local function fighting(m: Mind, w: World, b: Body, c: Memory.Contact): Order
	if b.armed and b.rounds <= 0 and not b.spares and not b.reloading then
		return outOfRounds(m, w, b, c)
	end
	local f = m.fight
	if f == nil or f.who ~= c.who then
		f = newFight(c.who, w.now)
		-- Shoots first when it has the drop on someone, and looks for cover after.
		f.nextCover = w.now + (if c.visible then between(w, 0.8, 2.2) else 0)
		m.fight = f
	end
	assert(f, "deciding a fight without one")
	m.search, m.patrolTo, m.post = nil, nil, nil
	m.wary = w.now + 60
	if c.visible then
		f.role, f.post = nil, nil
		Squad.stopFlanking(m.squad, m)
	end

	local eye = c.position + Cover.EYE
	local distance = flat(c.position, b.position)
	local spot = f.spot
	if spot then
		local useless = b.stuck and f.phase == "go"
		-- Hiding on the wrong side of the wall is not hiding.
		if c.visible and f.phase == "hide" then
			useless = useless or not Cover.shields(w, spot, eye)
		end
		if useless or f.empty > 3 then
			f.spot, spot = nil, nil
			f.nextCover = w.now + 2
			f.empty = 0
		end
	end

	local order: Order? = Natures.fight(m, w, b, c, f.since)
	if order then
		-- Knows what to do already.
		f.spot = nil
	elseif spot then
		order = fromCover(m, w, b, f, spot, c)
	else
		local hurt = w.now - m.hurtAt < HURT
		local dry = b.reloading or b.rounds <= 0
		local wants = hurt or dry or (c.visible and distance > CLOSE)
		if wants and w.now >= f.nextCover then
			f.nextCover = w.now + between(w, 1.5, 3)
			local taken = Squad.taken(m.squad, m)
			local found = Rooms.window(w, b.position, eye, WINDOW, taken)
				or Cover.find(w, b.position, eye, 38, false, w.random(), taken)
			if found and not leashed(m, found.position) then
				f.spot, f.phase, f.empty = found, "go", 0
				order = fromCover(m, w, b, f, found, c)
			end
		end
	end
	if order == nil then
		if c.visible or w.now - c.seenAt < LOST then
			order = inTheOpen(m, w, b, f, c)
			if not c.visible and order then
				order.target = nil
			end
		else
			order = lost(m, w, b, f, c)
			if order == nil then
				Squad.stopFlanking(m.squad, m)
				Memory.forget(m.memory, c.who)
				m.fight = nil
				startSearch(m, w, c.position, c.velocity)
				order = plain("search")
			end
		end
	end
	assert(order, "no decision")
	order.throw = order.throw or throwing(m, w, b, f, c)
	if b.rounds <= 0 and b.spares then
		order.reload = true
	end
	if c.visible and w.now - m.shouted > 6 then
		m.shouted = w.now
		if order.say == nil and not m.kind.quiet then
			order.say = "contact"
		end
		Squad.call(m.squad, m, c, w.now)
	end
	return order
end

---------------------------------------------------------------------------
-- Not fighting (yet)

local function lookAround(m: Mind, w: World, b: Body, order: Order)
	if m.glance == nil or w.now >= m.glanceTill then
		local angle = w.random() * 2 * math.pi
		m.glance = Vector3.new(math.cos(angle), 0, math.sin(angle)) * 30
		m.glanceTill = w.now + between(w, 1, 2.8)
	end
	order.look = b.position + REACH * 3 + (m.glance :: Vector3)
end

local function searching(m: Mind, w: World, b: Body, search: Search): Order
	local order = plain("search")
	order.reload = b.rounds < b.magSize * 0.9 and b.spares
	local place = search.places[1]
	if w.now < search.waitTill or place == nil then
		if place == nil and w.now >= search.waitTill then
			m.search = nil
		end
		lookAround(m, w, b, order)
		return order
	end
	if flat(b.position, place) <= ARRIVE or b.stuck then
		table.remove(search.places, 1)
		search.waitTill = w.now + between(w, 1.5, 3.5)
		return order
	end
	order.move, order.pace = place, "jog"
	return order
end

local function checking(m: Mind, w: World, b: Body, lead: Memory.Lead): Order
	local order = plain("check")
	-- Everyone from another side, or they'd all end up in one spot.
	local goal = w.ground(lead.position + m.lane) or w.ground(lead.position) or lead.position
	local distance = flat(b.position, goal)
	if distance <= 8 or b.stuck or leashed(m, lead.position) then
		m.memory.lead = nil
		if not leashed(m, lead.position) then
			startSearch(m, w, lead.position, Vector3.zero)
		end
		order.look = lead.position + REACH
		return order
	end
	lead.at = math.max(lead.at, w.now - 15) -- on its way: don't let it go stale
	if w.now - m.hurtAt > HURT and lead.weight < 0.25 and distance < 60 then
		-- A faint noise nearby: stop and listen a moment, then have a look.
		if m.restTill < lead.at then
			m.restTill = lead.at + 1.6
		end
		if w.now < m.restTill then
			order.look = lead.position + REACH
			return order
		end
	end
	-- Inside, some let them come: they watch the way in for a while.
	local post = m.post
	if post == nil and w.now - m.listened > LISTEN then
		m.listened = w.now
		if w.random() > m.kind.bold and distance > 14 then
			post = Rooms.ambush(w, b.position, lead.position, Squad.taken(m.squad, m))
			if post then
				post.till = w.now + between(w, 7, 15)
			end
			m.post = post
		end
	end
	if post and w.now < post.till and not b.stuck then
		order.state, order.look = "listen", post.look
		if flat(b.position, post.at) > 2 then
			order.move, order.pace = post.at, "jog"
		else
			order.crouch = true
		end
		return order
	end
	m.post = nil
	order.move = goal
	order.pace = if distance > 90 then "jog" else "walk"
	return order
end

-- Stands somewhere sensible while nothing is going on, and looks round now and
-- then. Nil when there is nowhere to stand.
local function standing(m: Mind, w: World, b: Body, around: Vector3): Order?
	local post = m.post
	if post == nil or w.now >= post.till or (b.stuck and flat(b.position, post.at) > 2) then
		post = Rooms.post(w, around, Squad.posts(m.squad, m))
		m.post = post
		if post == nil then
			return nil
		end
		post.till = w.now + between(w, 25, 60)
		m.glance = nil
	end
	assert(post, "nowhere to stand")
	local order = plain("post")
	if flat(b.position, post.at) > 2 then
		order.move = post.at
		return order
	end
	if w.now >= m.glanceTill or m.glance == nil then
		local at = if w.random() < 0.3 then about(w, post.look, 30) else post.look
		m.glance = at - b.position - REACH * 3
		m.glanceTill = w.now + between(w, 2, 6)
	end
	order.look = b.position + REACH * 3 + (m.glance :: Vector3)
	return order
end

local function calm(m: Mind, w: World, b: Body): Order
	local order = plain("patrol")
	order.reload = b.rounds < b.magSize * 0.9 and b.spares
	order.heal = b.heals > 0 and (b.bleeding or b.health < 0.6)
	if order.heal or b.healing then
		order.crouch = true
		return order
	end
	local own = Natures.calm(m, w, b)
	if own then
		if own.move == nil and own.look == nil then
			lookAround(m, w, b, own)
		end
		return own
	end
	local leader = Squad.leader(m.squad)
	if m.squad.holds then
		local order = standing(m, w, b, m.home)
		if order then
			return order
		end
	end
	if leader ~= m and leader ~= nil and m.kind.ward and leader.kind.id == m.kind.ward then
		-- Guards don't spread out: wherever he is, they are round him.
		local place = Squad.round(m.squad, m)
		local spot = if place then w.ground(place) else nil
		order.state = "follow"
		if spot and flat(b.position, spot) > 4 and not b.stuck then
			order.move = spot
			order.pace = if flat(b.position, spot) > 14 then "jog" else "walk"
			return order
		end
		lookAround(m, w, b, order)
		return order
	end
	if leader ~= m and leader ~= nil then
		-- Whoever leads has stopped: spread out and keep watch.
		local at = Squad.where(m.squad, leader)
		if at and leader.patrolTo == nil and w.now < leader.restTill then
			local order = standing(m, w, b, at)
			if order then
				return order
			end
		end
		m.post = nil
		local place = Squad.place(m.squad, m)
		if place then
			local distance = flat(b.position, place)
			if distance > 6 and not b.stuck then
				local spot = w.ground(place)
				order.state = "follow"
				order.move = spot
				order.pace = if distance > 30 then "jog" else "walk"
				if spot then
					return order
				end
			end
			lookAround(m, w, b, order)
			return order
		end
	end
	if w.now < m.restTill then
		lookAround(m, w, b, order)
		return order
	end
	local to = m.patrolTo
	if to == nil then
		m.patrolTo = w.patrol()
	elseif flat(b.position, to) <= ARRIVE or b.stuck then
		m.patrolTo = nil
		m.restTill = w.now + between(w, 3, 11)
	end
	order.move = m.patrolTo
	return order
end

---------------------------------------------------------------------------

local function decide(m: Mind, w: World, b: Body): Order
	Squad.update(m.squad, m, b.position, w.now)
	local threat = Memory.worst(m.memory, b.position)
	local bomb = m.bomb
	if bomb and w.now - bomb.since > DUD then
		m.bomb, bomb = nil, nil
	end
	if bomb and w.now - bomb.since >= NOTICE then
		m.fight = nil
		Squad.stopFlanking(m.squad, m)
		return dodge(w, b, bomb)
	end
	if b.blind then
		return blinded(m, w, b, threat)
	end
	local lost = losingIt(m, w, b, threat)
	if lost then
		return lost
	end
	if wantsOut(m, b, threat) then
		m.fight = nil
		Squad.stopFlanking(m.squad, m)
		return getAway(m, w, b, threat)
	end
	m.running = nil
	if threat then
		return fighting(m, w, b, threat)
	end
	m.fight = nil
	local hunch = Memory.hunch(m.memory)
	if hunch then
		-- Something's there. Stand still and stare until it's sure.
		if not hunch.visible then
			Memory.hear(m.memory, nil, hunch.position, 0.2, w.now)
			Memory.forget(m.memory, hunch.who)
		end
		local order = plain("stare")
		order.look = hunch.position + REACH
		return order
	end
	local lead = Memory.freshLead(m.memory, w.now)
	if lead then
		m.search = nil
		return Natures.stay(m, w, b, lead.position) or checking(m, w, b, lead)
	end
	if m.search then
		return searching(m, w, b, m.search)
	end
	return calm(m, w, b)
end

-- What it does when all is quiet.
local QUIET: { [string]: boolean } = { patrol = true, follow = true, post = true }

function Mind.think(m: Mind, w: World, b: Body): Order
	local order = decide(m, w, b)
	if Memory.worst(m.memory, b.position) or (Squad.alarmed(m.squad, w.now) and not QUIET[order.state]) then
		Squad.alarm(m.squad, w.now)
	elseif not Squad.alarmed(m.squad, w.now) and m.kind.nature == "shift" then
		m.charge = nil -- the next fight starts from the beginning
	end
	order.dark = Natures.dark(m, w.now)
	if m.rage and m.charge == nil then
		m.charge = { on = true, till = math.huge }
		order.say = "rage"
	end
	if not b.armed then
		order.target, order.blind, order.reload = nil, false, false
	end
	return order
end

-- Someone died at this place. Only some care.
Mind.toll = Natures.toll

-- The body it was busy with is searched.
Mind.searched = Natures.searched

-- Called over the radio: someone is there.
function Mind.sent(m: Mind, w: World, to: Vector3)
	m.wary = w.now + 60
	Memory.hear(m.memory, nil, to, 1, w.now)
end

-- On edge it notices people sooner.
function Mind.sharpness(m: Mind, now: number): number
	return if now < m.wary then 1.6 else 1
end

function Mind.leave(m: Mind)
	Squad.leave(m.squad, m)
	for _, member in m.squad.members do
		local other = member.mind :: Mind
		if other.kind.kin == m.kind.id then
			other.rage, other.charge = true, nil
		end
	end
end

return Mind
