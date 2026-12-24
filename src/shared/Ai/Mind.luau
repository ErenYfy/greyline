--!strict
-- What an enemy decides to do. It knows only what its Memory holds, asks the
-- map through World, and answers with an Order. The server carries orders out
-- in Roblox; the tests carry them out in a small made-up world.
local Cover = require("./Cover")
local Kinds = require("./Kinds")
local Memory = require("./Memory")
local Squad = require("./Squad")

export type World = Cover.Map & {
	now: number,
	random: () -> number,
	-- A place to walk to while nothing is going on.
	patrol: () -> Vector3?,
}

-- How the enemy itself is doing.
export type Body = {
	position: Vector3, -- feet
	look: Vector3,
	health: number, -- 0 to 1
	bleeding: boolean,
	heals: number, -- patches left
	rounds: number, -- in the gun
	magSize: number,
	spares: boolean, -- has another magazine
	reloading: boolean,
	healing: boolean,
	blind: boolean, -- by a flash
	grenades: { [string]: boolean }, -- which sorts it has: frag, flash, smoke
	stuck: boolean, -- can't get where it was told to go
}

export type Pace = "walk" | "jog" | "run"

-- `sort` is frag, flash or smoke. The server finds out whether it can get there.
export type Throw = { sort: string, at: Vector3 }

-- "contact" tells friends where someone is.
export type Words = "contact" | "surrender" | "flee"

export type Order = {
	state: string,
	move: Vector3?,
	pace: Pace,
	look: Vector3?, -- nil looks where it walks
	crouch: boolean,
	target: Memory.Contact?, -- shoot at this one
	blind: boolean, -- shoot where it thinks they are, to keep their head down
	reload: boolean,
	heal: boolean,
	throw: Throw?,
	say: Words?, -- shouts this
}

type Fight = {
	who: any,
	spot: Cover.Spot?,
	phase: "go" | "hide" | "peek",
	till: number, -- when the phase ends
	empty: number, -- peeks in a row without seeing anyone
	role: ("hold" | "flank" | "push")?,
	roleTill: number,
	goal: Vector3?,
	nextCover: number,
	nextBlind: number,
	step: Vector3?, -- side-step in the open
	stepTill: number,
}

type Bomb = { position: Vector3, since: number, to: Vector3? }

-- Lost its courage: hands up, or as far away as it can get.
type Broken = { up: boolean, till: number, hurtAt: number, to: Vector3?, tries: number }

type Search = { around: Vector3, places: { Vector3 }, waitTill: number, turn: number }

export type Mind = {
	kind: Kinds.Kind,
	home: Vector3,
	memory: Memory.Memory,
	squad: Squad.Squad,
	fight: Fight?,
	search: Search?,
	running: Cover.Spot?, -- breaking off to patch up
	runTill: number,
	broken: Broken?,
	tested: boolean, -- its courage, once in its life
	bomb: Bomb?, -- a live grenade it knows of
	flashedFor: any?, -- someone it already threw a flash at
	hurtAt: number,
	wary: number, -- until when it's on edge
	shouted: number,
	patrolTo: Vector3?,
	restTill: number,
	glance: Vector3?,
	glanceTill: number,
}

local Mind = {}

local REACH = Vector3.new(0, 1.2, 0) -- a chest seen from the feet up, for looking
local ARRIVE = 3.5
local HURT = 2.5 -- seconds a hit keeps it wanting cover
local LOST = 3.5 -- seconds out of sight before it changes plan
local SEARCH_PLACES = 4
local NOTICE = 0.35 -- seconds until it understands what just landed there
local DUD = 5 -- seconds it stays away from one that never goes off
local BLAST = 48 -- studs from a grenade at which it runs
local OWN_BLAST = 42 -- never throws one closer than this to itself or a friend
local THROW_FAR = 105
local HANDS_UP = 45 -- studs: from further away it runs instead of giving up
local SAFE = 70 -- studs from the last place it knows of someone
local CLOSE = 26 -- studs: too near to bother with cover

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
		glance = nil,
		glanceTill = 0,
	}
	Squad.join(squad, m)
	return m
end

local function flat(a: Vector3, b: Vector3): number
	return ((a - b) * Vector3.new(1, 0, 1)).Magnitude
end

local function plain(state: string): Order
	return {
		state = state,
		move = nil,
		pace = "walk",
		look = nil,
		crouch = false,
		target = nil,
		blind = false,
		reload = false,
		heal = false,
		throw = nil,
		say = nil,
	}
end

local function about(w: World, at: Vector3, far: number): Vector3
	local angle, distance = w.random() * 2 * math.pi, math.sqrt(w.random()) * far
	return at + Vector3.new(math.cos(angle), 0, math.sin(angle)) * distance
end

local function between(w: World, low: number, high: number): number
	return low + (high - low) * w.random()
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
	elseif b.heals <= 0 then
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

local function newFight(who: any): Fight
	return {
		who = who,
		spot = nil,
		phase = "go",
		till = 0,
		empty = 0,
		role = nil,
		roleTill = 0,
		goal = nil,
		nextCover = 0,
		nextBlind = 0,
		step = nil,
		stepTill = 0,
	}
end

local function leashed(m: Mind, to: Vector3): boolean
	return m.kind.leash ~= nil and flat(to, m.home) > m.kind.leash :: number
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
		if m.kind.bold > w.random() and distance > 30 then
			way += toward.Unit
		end
		-- Steps now and then; standing still shoots better.
		f.step = if w.random() < 0.65 then w.ground(b.position + way * between(w, 5, 9)) else nil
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
		Squad.stopFlanking(m.squad, m)
		f.goal = nil
		if before == nil and not leashed(m, c.position) and Squad.mayFlank(m.squad, m, w.now) then
			local away = (b.position - c.position) * Vector3.new(1, 0, 1)
			away = if away.Magnitude > 1 then away.Unit else Vector3.xAxis
			local side = away:Cross(Vector3.yAxis) * (if w.random() < 0.5 then 1 else -1)
			local wide = math.clamp(distance * 0.8, 20, 70)
			f.goal = w.ground(c.position + (side + away * 0.25).Unit * wide)
		end
		if f.goal then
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
		if w.now >= f.nextBlind and w.now - c.knownAt < 10 and Squad.flanking(m.squad) then
			-- Keeps them busy while a friend goes round.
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
	order.move = c.position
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
	local from = around
	for i = 1, SEARCH_PLACES do
		-- First where they were heading, then wider and wider.
		local guess = if i == 1 and running.Magnitude > 2
			then around + running.Unit * 25
			else about(w, from, 14 + 9 * i)
		local place = w.ground(guess)
		if place and not leashed(m, place) then
			table.insert(places, place)
		end
	end
	m.search = { around = around, places = places, waitTill = w.now + 1.5, turn = w.random() * 6 }
	m.wary = w.now + 60
end

local function fighting(m: Mind, w: World, b: Body, c: Memory.Contact): Order
	local f = m.fight
	if f == nil or f.who ~= c.who then
		f = newFight(c.who)
		-- Shoots first when it has the drop on someone, and looks for cover after.
		f.nextCover = w.now + (if c.visible then between(w, 0.8, 2.2) else 0)
		m.fight = f
	end
	assert(f, "deciding a fight without one")
	m.search, m.patrolTo = nil, nil
	m.wary = w.now + 60
	if c.visible then
		f.role = nil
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

	local order: Order?
	if spot then
		order = fromCover(m, w, b, f, spot, c)
	else
		local hurt = w.now - m.hurtAt < HURT
		local dry = b.reloading or b.rounds <= 0
		local wants = hurt or dry or (c.visible and distance > CLOSE)
		if wants and w.now >= f.nextCover then
			f.nextCover = w.now + between(w, 1.5, 3)
			local found = Cover.find(w, b.position, eye, 38, false, w.random(), Squad.taken(m.squad, m))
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
	order.throw = throwing(m, w, b, f, c)
	if b.rounds <= 0 and b.spares then
		order.reload = true
	end
	if c.visible and w.now - m.shouted > 6 then
		m.shouted = w.now
		order.say = "contact"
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
	local distance = flat(b.position, lead.position)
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
	order.move = w.ground(lead.position) or lead.position
	order.pace = if distance > 90 then "jog" else "walk"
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
	local leader = Squad.leader(m.squad)
	if leader ~= m and leader ~= nil then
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

function Mind.think(m: Mind, w: World, b: Body): Order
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
		return checking(m, w, b, lead)
	end
	if m.search then
		return searching(m, w, b, m.search)
	end
	return calm(m, w, b)
end

-- On edge it notices people sooner.
function Mind.sharpness(m: Mind, now: number): number
	return if now < m.wary then 1.6 else 1
end

function Mind.leave(m: Mind)
	Squad.leave(m.squad, m)
end

return Mind
