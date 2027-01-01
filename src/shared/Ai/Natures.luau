--!strict
-- How bosses and special enemies differ from everybody else. Each nature may
-- answer first, in a fight or in peace; with nil the usual thinking in Mind
-- goes on.
local Around = require("./Around")
local Cover = require("./Cover")
local Memory = require("./Memory")
local Squad = require("./Squad")
local Stalk = require("./Stalk")
local Thoughts = require("./Thoughts")

type Mind = Thoughts.Mind
type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order

local flat, plain, about, between, leashed =
	Thoughts.flat, Thoughts.plain, Thoughts.about, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE, HURT = Thoughts.REACH, Thoughts.ARRIVE, Thoughts.HURT
local CAUGHT = 45 -- studs at which a lookout fights like anybody

local Natures = {}

local DUEL = 7 -- studs at which someone with a blade stops running
local ARM, APART = 3.3, 5.2 -- studs from middle to middle, for a blow and between two
local LANDS, RESTS = 0.45, 1.15 -- seconds after a swing began: it has landed, and the next may come
local RUSH = 70 -- studs from which someone with a blade comes running
local AT_ARMS = 13 -- studs at which a charge stops and just shoots
local ROOM = 60 -- studs the Dispatcher likes around him
local CALL_AFTER = 2.5 -- seconds into a fight before he picks up the radio
local CALL_AGAIN = 75
local SHOW = 3.5 -- seconds the Ferryman stays in one place once he shoots
local SLIP_AGAIN = 9
local LURK = 14
local STRIDE, STEP_ON = 24, 8 -- studs one of a drilled group runs in one go, and at least
local NEAR = 30 -- studs at which they stop that and go in
local WAIT_FROM, WAIT_TO = 4, 7 -- seconds in the dark before the Foreman comes
local LAMP = 1.5 -- seconds his lamp is on before he does
local WITHIN = 8 -- studs inside of his ground somebody is before he sets out, or one step ends it
local FRESH, HUNTS = 14, 24 -- seconds since they last knew where: for him to set out, and to turn back
local BEFORE, BESIDE = 5, 4 -- studs from him to the guard who shields him
local SCREEN = 14 -- studs ahead of him where the others look for cover
local SETTLES = 5 -- seconds
local SPARES, LATER = 3, 20 -- times the pauses while one of them goes round, and seconds since they knew where
local COLD = 14 -- seconds without a sign of someone
local WATCH_FROM, WATCH_TO = 26, 48 -- studs from the dead to where the Undertaker waits
local VIGIL = 80 -- seconds
local TOO_MANY = 12 -- tries to find a place to watch from
local BODY_AGAIN = 5
-- Miners: seconds into a fight before the first time, and between two; seconds from
-- the knocks until they come, and how long they come for; studs.
local RUSH_AFTER, RUSH_FROM, RUSH_TO = 7, 18, 28
local RUSH_SIGNAL, RUSH_LASTS, RUSH_KNOWS = 2.6, 9, 14
local RUSH_UNSEEN, RUSH_SHOOT = 1, 85
local RUSH_FAR, RUSH_NEAR, RUSH_STOP = 100, 24, 14
-- The one who stays and shoots meanwhile: seconds in which that is settled, share of
-- a magazine he needs, studs he steps out for it, how much of the way to them his
-- shots must have, and how near the others are when he comes after them.
local STAYS, ENOUGH_LEFT, STEPS_OUT, MOST, CLOSED_IN = 4, 0.35, 12, 0.8, 26
local IN_HIS_WAY, AIMS = 1, 1.2 -- seconds
-- Drifters: studs at which they give way, studs per second that count as coming,
-- how often, and seconds until the next time.
local GIVES, COMES, ENOUGH, GIVES_AGAIN = 80, 4, 2, 3
-- and when they come closer: seconds out of sight, between two, studs at a time, and
-- how near.
local UNSEEN, CREEPS, HOP, NEAREST = 3, { 3, 6 }, 26, 42
local SEARCH_BODY = 4.5 -- studs
local GUN = Vector3.new(0, 3.6, 0) -- from the feet to a gun at the shoulder

---------------------------------------------------------------------------
-- In a fight

-- Straight at them. `safe` keeps it from running into its leash.
local function goAt(m: Mind, w: World, b: Body, c: Memory.Contact, stop: number): Order?
	if leashed(m, c.position) or b.stuck then
		return nil
	end
	local order = plain("charge")
	local distance = flat(c.position, b.position)
	order.look = c.position + REACH
	order.target = if c.visible then c else nil
	if distance > stop or not c.visible then
		order.move = w.ground(c.position) or c.position
		order.pace = if distance > 55 then "run" else "jog"
		if order.pace == "run" and not c.visible then
			order.look = nil
		end
	end
	if distance <= 5 and not c.visible then
		return nil -- went there, nobody home
	end
	order.reload = b.rounds <= 0 and b.spares
	return order
end

-- Nothing to hide behind: across their line, where the next wall may be.
local function sideways(m: Mind, w: World, b: Body, c: Memory.Contact): Vector3?
	local away = (b.position - c.position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.5 then away.Unit else Vector3.xAxis
	local side = away:Cross(Vector3.yAxis) * (if w.random() < 0.5 then 1 else -1)
	for _, far in { 32, 16 } do
		for _, way in { side, -side, away } do
			local to = w.ground(b.position + way * far)
			if to and not leashed(m, to) then
				return to
			end
		end
	end
	return nil
end

-- Too far for his gun: out of their sight, and leaves it to the others.
function Natures.away(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	local reach = m.kind.reach or b.reach or math.huge
	local slip = m.slip
	local off = slip ~= nil and not slip.there and w.now < slip.till -- keeps running, hit or not
	local hit = w.now - m.hurtAt < HURT and not c.visible and not off
	if flat(c.position, b.position) <= reach or hit or b.healing then
		return nil
	end
	local eye = c.position + Cover.EYE
	if slip == nil or (c.visible and slip.there) or w.now >= slip.till then
		local spot = Cover.find(w, b.position, eye, 38, true, w.random(), Squad.taken(m.squad, m))
		local to = if spot and not leashed(m, spot.position) then spot.position else sideways(m, w, b, c)
		if to == nil then
			m.slip = nil
			return nil
		end
		slip = { spot = to, till = w.now + 6, there = false }
		m.slip = slip
		m.nextCreep = math.max(m.nextCreep, w.now + SETTLES) -- not straight out again
	end
	assert(slip, "nowhere to go")
	local order = plain("wait")
	order.reload = b.rounds < b.magSize * 0.7 and b.spares
	if flat(slip.spot, b.position) > ARRIVE and not b.stuck then
		order.move, order.pace, order.reload = slip.spot, "run", false
		return order
	end
	slip.there = true
	order.crouch, order.look = true, c.position + REACH
	return order
end

-- The Foreman and his night shift. All their lamps go out when they know of
-- someone. Then his alone comes on, and a moment later he comes himself: goes
-- in, takes a breath in the dark, goes in again. Once he is alone it stays on.
local function shift(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	m.charge = m.charge or { on = false, lit = false, till = w.now + between(w, WAIT_FROM, WAIT_TO) }
	local state = m.charge
	assert(state, "no plan")
	local alone = #m.squad.members < 2
	if state.on and m.litAt == nil then
		state.on, state.till = false, w.now -- had to break off: the lamp comes first again
	end
	if state.on and (w.now >= state.till or b.stuck) then -- or no way there: not again at once
		state.on, state.lit = false, false
		state.till = w.now + (if alone then between(w, 1, 2) else between(w, 1.5, 3))
	end
	local lights = state.lit and m.litAt ~= nil and w.now - m.litAt < LAMP -- and then he comes
	local cold = not lights and (w.now - c.knownAt > FRESH or leashed(m, c.position, WITHIN))
	if alone then
		state.lit = true
		state.till = if state.on then state.till else math.min(state.till, w.now + 2)
	elseif cold then
		state.lit = false
	end
	if not state.on then
		local loads = b.reloading and not state.lit -- in the dark, before he shows himself
		if w.now < state.till or cold or loads then
			return if alone or cold then nil else Natures.away(m, w, b, c)
		end
		state.lit = true
		if m.litAt == nil or w.now - m.litAt < LAMP then
			-- Up on his feet, loads, and everybody can see where he is.
			local order = plain("lamp")
			order.look = c.position + REACH
			order.target = if c.visible then c else nil
			order.reload = b.rounds <= 0 and b.spares
			return order
		end
		state.on, state.till = true, w.now + between(w, 7, 11)
		m.shouted = w.now
		Squad.push(m.squad, m, state.till)
		local order = goAt(m, w, b, c, AT_ARMS)
		if order then
			order.say = "charge"
		end
		return order
	end
	local dry = b.rounds <= 0 or b.reloading
	if (dry and flat(c.position, b.position) > 20) or w.now - c.knownAt > HUNTS then
		return nil
	end
	return goAt(m, w, b, c, AT_ARMS)
end

-- Raging: no cover, no rest, until one of them is dead or it wears off.
local function rage(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	return if w.now - c.knownAt < 20 then goAt(m, w, b, c, 10) else nil
end

local function command(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local order: Order? = nil
	if c.visible and flat(c.position, b.position) < ROOM and not b.stuck then
		if m.slip == nil or w.now > m.slip.till then
			local found = Cover.find(
				w,
				b.position,
				c.position + Cover.EYE,
				38,
				true,
				w.random(),
				Squad.taken(m.squad, m)
			)
			local to = if found then found.position else b.position
			m.slip = { spot = if leashed(m, to) then b.position else to, till = w.now + 3, there = false }
		end
		local slip = m.slip
		if slip and flat(slip.spot, b.position) > ARRIVE then
			local new = plain("withdraw")
			new.move, new.pace, new.look, new.target = slip.spot, "jog", c.position + REACH, c
			order = new
		end
	end
	if m.calls > 0 and w.now >= m.nextCall and w.now - since > CALL_AFTER then
		m.calls -= 1
		m.nextCall = w.now + CALL_AGAIN
		local new = order or plain("call")
		if order == nil then
			new.look, new.crouch = c.position + REACH, true
		end
		new.say = "call"
		order = new
	end
	return order
end

local function ghost(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local slip = m.slip
	if slip then
		local order = plain(if slip.there then "lurk" else "slip")
		if not slip.there then
			if flat(slip.spot, b.position) > ARRIVE and not b.stuck and w.now < slip.till then
				order.move, order.pace = slip.spot, "run"
				return order
			end
			slip.there, slip.till = true, w.now + between(w, LURK * 0.6, LURK)
		end
		-- Quiet as a mouse until somebody walks into view.
		order.state, order.crouch, order.look = "lurk", true, c.position + REACH
		order.reload = b.rounds < b.magSize and b.spares
		if c.visible or w.now >= slip.till or w.now - m.hurtAt < 0.5 then
			m.slip = nil
			m.nextSlip = w.now + SHOW
		end
		return order
	end
	local seen = c.visible and w.now - since > SHOW
	local hit = w.now - m.hurtAt < HURT
	if w.now < m.nextSlip or not (seen or hit) or b.healing then
		return nil
	end
	m.nextSlip = w.now + SLIP_AGAIN
	local eye = c.position + Cover.EYE
	local spot = Cover.find(w, b.position, eye, 38, true, w.random(), Squad.taken(m.squad, m))
	if spot == nil or leashed(m, spot.position) or flat(spot.position, b.position) < 12 then
		return nil
	end
	m.slip = { spot = spot.position, till = w.now + 7, there = false }
	local order = plain("slip")
	order.move, order.pace = spot.position, "run"
	if b.grenades.smoke then
		local toward = (c.position - b.position) * Vector3.new(1, 0, 1)
		local away = math.min(16, toward.Magnitude * 0.5)
		if toward.Magnitude > 8 then
			order.throw = { sort = "smoke", at = b.position + toward.Unit * away }
		end
	end
	return order
end

-- Down on a knee, gun on the place where someone was last, a few rounds at it
-- now and then.
local function overwatch(m: Mind, w: World, b: Body, f: Thoughts.Fight, c: Memory.Contact): Order
	local order = plain("overwatch")
	order.crouch, order.look = true, c.position + REACH
	order.reload = b.rounds < b.magSize * 0.4 and b.spares
	local busy = Around.busy(m)
	if
		w.now >= f.nextBlind
		and w.now - c.knownAt < (if busy then LATER else 8)
		and b.rounds > b.magSize * 0.4
	then
		order.target, order.blind = c, true
		if w.now > f.nextBlind + 0.8 then
			f.nextBlind = w.now + between(w, 1.5, 3.5) * (if busy then SPARES else 1)
		end
	end
	return order
end

-- In front of the one it guards (`at`), on the side danger comes from.
local function shield(m: Mind, w: World, b: Body, at: Vector3, from: Vector3, c: Memory.Contact?): Order?
	if b.healing then
		return nil
	end
	local offset = (from - at) * Vector3.new(1, 0, 1)
	local distance = offset.Magnitude
	local toward = if distance > 1 then offset.Unit else Vector3.xAxis
	local side = toward:Cross(Vector3.yAxis)
	local visible = c ~= nil and c.visible
	-- A little to one side, or he'd stand in the way of both guns.
	local ahead = at + toward * math.min(BEFORE, distance * 0.5)
	-- On the side he's on. Only well over on the other one does he stay there.
	local over = (b.position - at):Dot(side)
	if m.guards == nil or over * m.guards < -BESIDE then
		m.guards = if over >= 0 then 1 else -1
	end
	local own = side * (m.guards or 1)
	local spot = w.ground(ahead + own * BESIDE) or w.ground(ahead - own * BESIDE) or w.ground(ahead)
	local order = plain("shield")
	order.look = from + REACH
	order.target = if visible then c else nil
	order.reload = b.rounds < b.magSize * (if visible then 0.01 else 0.4) and b.spares
	local off = if spot then flat(spot, b.position) else 0
	if spot and off > 2 and not b.stuck then
		order.move, order.pace = spot, if off > 7 then "run" else "jog"
	else
		order.crouch = not visible
	end
	return order
end

-- Something is there and nobody knows what: the others go and look, he doesn't
-- leave the one he guards.
function Natures.stay(m: Mind, w: World, b: Body, lead: Vector3): Order?
	local boss = if m.kind.ward then Squad.one(m.squad, m.kind.ward) else nil
	local at = if boss then Squad.where(m.squad, boss) else nil
	if at == nil or Squad.shieldOf(m.squad, boss) ~= m then
		return nil
	end
	return shield(m, w, b, at, lead, nil)
end

-- Guards somebody. One of them is always right in front of him, the others get
-- behind something between him and them, and shoot while he goes in.
local function ward(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	local boss = Squad.one(m.squad, m.kind.ward :: string)
	local at = if boss then Squad.where(m.squad, boss) else nil
	local f = m.fight
	if boss == nil or at == nil or f == nil then
		return nil
	end
	if Squad.shieldOf(m.squad, boss) == m then
		return shield(m, w, b, at, c.position, c)
	end
	local offset = (c.position - at) * Vector3.new(1, 0, 1)
	local distance = offset.Magnitude
	local toward = if distance > 1 then offset.Unit else Vector3.xAxis
	local side = toward:Cross(Vector3.yAxis)
	if m.screened < m.squad.alarmAt then
		m.screened = m.squad.alarmAt
		local own = if (b.position - at):Dot(side) >= 0 then side else -side
		local ahead = at + toward * math.min(SCREEN, distance * 0.5) + own * SCREEN * 0.6
		local spot =
			Cover.find(w, ahead, c.position + Cover.EYE, 18, false, w.random(), Squad.taken(m.squad, m))
		local to = if spot then spot.position else w.ground(ahead)
		m.slip = if to and not leashed(m, to) then { spot = to, till = w.now + 5, there = false } else nil
	end
	local slip = m.slip
	if slip then
		if flat(slip.spot, b.position) > ARRIVE and not b.stuck and w.now < slip.till then
			local order = plain("screen")
			order.move, order.pace = slip.spot, "run"
			if c.visible then
				order.look, order.target, order.pace = c.position + REACH, c, "jog"
			end
			return order
		end
		m.slip = nil
	end
	if c.visible or f.spot or w.now - m.hurtAt < HURT or not Squad.busy(m.squad, m, w.now) then
		return nil
	end
	return overwatch(m, w, b, f, c)
end

-- Like soldiers cross a street: one runs a short way closer, the others kneel,
-- light on, and keep that head down. There is always one in the open and always
-- a gun on the place where someone was last.
local function drill(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local round = Around.order(m, w, b, c, since)
	if round then
		m.slip = nil
		return round
	end
	local f = m.fight
	local distance = flat(c.position, b.position)
	if
		#m.squad.members < 2
		or f == nil
		or distance < NEAR
		or w.now - c.knownAt > COLD
		or w.now - m.hurtAt < HURT
		or b.healing
		or leashed(m, c.position)
	then
		m.slip = nil
		Squad.ran(m.squad, m, w.now)
		return nil
	end
	local stays = Around.busy(m) and #m.squad.members < 3 -- nobody else keeps them busy
	if not stays and Squad.runs(m.squad, m, c.position, w.now) and b.rounds > 0 and not b.reloading then
		local slip = m.slip
		if slip == nil then
			local toward = ((c.position - b.position) * Vector3.new(1, 0, 1)).Unit
			local aside = toward:Cross(Vector3.yAxis) * between(w, -10, 10)
			local ahead = b.position + toward * math.min(STRIDE, distance - NEAR + STEP_ON) + aside
			local taken = Squad.taken(m.squad, m)
			local spot = Cover.find(w, ahead, c.position + Cover.EYE, 14, false, w.random(), taken)
			local to = if spot then spot.position else w.ground(ahead)
			if to and flat(to, c.position) > distance - STEP_ON then
				to = w.ground(ahead) -- that would be no step forward
			end
			slip = { spot = to or b.position, till = 0, there = false }
			m.slip = slip
		end
		assert(slip, "nowhere to run")
		if not slip.there and flat(slip.spot, b.position) > ARRIVE and not b.stuck then
			local order = plain("bound")
			order.move, order.pace = slip.spot, "run"
			return order
		end
		slip.there = true -- or a step to the side would send it back there
		Squad.ran(m.squad, m, w.now)
	else
		m.slip = nil
	end
	if c.visible or f.spot then
		return nil -- shoots like anybody, from behind something if there is anything
	end
	return overwatch(m, w, b, f, c)
end

-- Shoots from where it is. When it gets hit it ducks, like anybody, and it
-- doesn't stay there either once somebody was right in front of it.
local function post(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	if w.now - m.hurtAt < HURT or flat(c.position, b.position) < CAUGHT then
		return nil
	end
	local order = plain(if c.visible then "shoot" else "watch")
	order.look = c.position + REACH
	order.target = if c.visible then c else nil
	return if w.now - c.knownAt < 25 then order else nil
end

-- At arm's length nobody pushes on into somebody's face: in for the blow, out of
-- reach again, a step round them, and in once more.
local function duel(m: Mind, w: World, b: Body, c: Memory.Contact, distance: number): Order
	local order = plain("charge")
	order.look, order.pace, order.near = c.position + REACH, "jog", true
	local swung = b.swung or math.huge
	local away = (b.position - c.position) * Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else -b.look
	if swung < LANDS or swung > RESTS then
		order.move = c.position + away * ARM
		order.strike = swung > RESTS and distance <= ARM + 0.9
		if math.abs(distance - ARM) < 0.4 then
			order.move = nil
		end
		return order
	end
	-- Which way round stays the same for a few seconds.
	local side = if math.floor(w.now / 5 + m.home.X) % 2 == 0 then 1 else -1
	for _, turn in { 0.5 * side, -0.5 * side, 0 } do
		local to = c.position + CFrame.Angles(0, turn, 0):VectorToWorldSpace(away) * APART
		local at = w.ground(to)
		if at and w.clear(b.position + Cover.LOW, at + Cover.LOW) then
			order.move = at
			break
		end
	end
	return order
end

local function blade(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	local distance = flat(c.position, b.position)
	if distance > RUSH or w.now - c.knownAt > 10 then
		return nil
	end
	if c.visible and distance < DUEL and not leashed(m, c.position) then
		return duel(m, w, b, c, distance)
	end
	local order = goAt(m, w, b, c, 3)
	if order then
		order.target, order.pace = nil, "run"
	end
	return order
end

local function slink(c: Memory.Contact, b: Body, gives: { spot: Vector3, till: number, back: boolean }): Order
	local order = plain(if gives.back then "withdraw" else "creep")
	order.move, order.pace = gives.spot, "run"
	if c.visible and flat(c.position, b.position) < GIVES then
		order.look, order.target, order.pace = c.position + REACH, c, "jog"
	end
	return order
end

-- Closer, from one piece of cover to the next, while nobody sees it. `turn`: how far
-- round them instead of straight.
local function creep(m: Mind, w: World, b: Body, c: Memory.Contact, turn: number): Order?
	local distance = flat(c.position, b.position)
	if w.now < m.nextCreep or w.now - c.seenAt < UNSEEN or b.health < m.kind.nerve then
		return nil
	end
	if m.fight and m.fight.role == "flank" then
		return nil -- on a longer way round already
	end
	m.nextCreep = w.now + between(w, CREEPS[1], CREEPS[2])
	local toward = (c.position - b.position) * Vector3.new(1, 0, 1)
	local side = if m.lane:Dot(toward:Cross(Vector3.yAxis)) >= 0 then 1 else -1
	local way = CFrame.Angles(0, -side * turn, 0):VectorToWorldSpace(toward.Unit)
	local from = w.ground(b.position + way * HOP)
	local taken = Squad.taken(m.squad, m)
	local spot = from and Cover.find(w, from, c.position + Cover.EYE, 18, false, w.random(), taken)
	if spot and flat(spot.position, c.position) < distance - 6 and not leashed(m, spot.position) then
		local new = { spot = spot.position, till = w.now + 6, back = false }
		m.gives = new
		return slink(c, b, new)
	end
	return nil
end

-- Whether shots from there get most of the way to where somebody hides, past walls
-- and friends.
local function reaches(m: Mind, w: World, from: Vector3, c: Memory.Contact): boolean
	local way = c.position - from
	return w.clear(from + GUN, from + GUN + way * MOST) and not Squad.ahead(m.squad, m, from, way)
end

-- The first of them who can keeps shooting at where somebody hides while the others
-- run, and comes after them once they are nearly there or in his way. He takes aim
-- while the last knocks sound.
local function keepsBusy(m: Mind, w: World, b: Body, c: Memory.Contact, rush: any): Order?
	local f, reach = m.fight, m.kind.reach or b.reach or math.huge
	if f == nil or flat(c.position, b.position) > reach then
		return nil -- with a shotgun he is no help from here
	elseif rush.stays == nil and not (w.now < rush.go + STAYS and b.rounds > b.magSize * ENOUGH_LEFT) then
		return nil
	elseif rush.stays ~= nil and rush.stays ~= m then
		return nil
	end
	local free, from = reaches(m, w, b.position, c), rush.from
	if from == nil or not (free or reaches(m, w, from, c)) then
		-- From where he is, where he last saw them from, or a few steps to the side.
		local saw = if f.saw and flat(f.saw, b.position) < STEPS_OUT then f.saw else nil
		from = nil
		for _, at in
			{ b.position, saw or b.position, w.ground(about(w, b.position, STEPS_OUT)) or b.position }
		do
			if reaches(m, w, at, c) and w.clear(b.position + GUN, at + GUN) then
				from = at
				break
			end
		end
	end
	if from then
		rush.stays, rush.from, rush.shut = m, from, nil
	elseif rush.stays == nil then
		return nil
	else
		rush.shut = rush.shut or w.now -- they may be past in a moment
	end
	local nearly = Squad.nearest(m.squad, m, c.position) < CLOSED_IN
	if b.rounds <= 0 or nearly or (rush.shut and w.now - rush.shut > IN_HIS_WAY) then
		rush.stays = false -- his turn to run
		return nil
	end
	local order = plain("shoot")
	order.look = c.position + REACH
	if w.now > rush.go - AIMS then
		order.target, order.blind = c, not c.visible
	end
	order.move, order.pace = if free or b.stuck then nil else from, "jog"
	return order
end

-- Miners do everything together. They stay down and shoot from where they are until
-- one of them knocks faster and faster on his gun. Then they come all at once, for a
-- few seconds, while one stays and shoots. Whoever is left needs a long breath. Who hears the knocks
-- has time to get out of the way, or to wait for them.
local function crew(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local squad, distance = m.squad, flat(c.position, b.position)
	local rush = squad.rush
	if rush and w.now >= rush.stop then
		squad.rush, rush = nil, nil
		squad.nextRush = w.now + between(w, RUSH_FROM, RUSH_TO)
	end
	local able = b.armed and b.rounds > 0 and not b.healing and b.health > m.kind.nerve
	if since == w.now then
		m.gives, m.nextCreep = nil, w.now + between(w, CREEPS[1], CREEPS[2])
	end
	if rush == nil then
		local gives = m.gives
		if gives then
			if
				flat(gives.spot, b.position) > ARRIVE
				and not b.stuck
				and w.now < gives.till
				and not c.visible
			then
				return slink(c, b, gives)
			end
			m.gives = nil
		end
		if able and not c.visible and distance > RUSH_FAR and not b.reloading then
			return creep(m, w, b, c, 0)
		end
		if
			not able
			or w.now < squad.nextRush
			or w.now - since < RUSH_AFTER
			or c.visible
			or w.now - c.seenAt < RUSH_UNSEEN -- once they hide
			or w.now - c.knownAt > RUSH_KNOWS
			or distance > RUSH_FAR
			or distance < RUSH_NEAR
			or leashed(m, c.position)
		then
			return nil
		end
		local many = 0
		for _, member in squad.members do
			many += if member.mind.character.habit == "crew" and member.mind.fight then 1 else 0
		end
		if many < 2 then
			return nil -- alone he stays where he is
		end
		local go = w.now + RUSH_SIGNAL
		squad.rush = { by = m, go = go, stop = go + RUSH_LASTS, stays = nil, from = nil, shut = nil }
		local order = plain("wait")
		order.crouch, order.look, order.say = true, c.position + REACH, "ready"
		return order
	end
	if w.now < rush.go then
		if c.visible and m ~= rush.by then
			return nil
		end
		local stays = if m ~= rush.by and able then keepsBusy(m, w, b, c, rush) else nil
		if stays then
			return stays
		end
		local order = plain("wait")
		order.crouch, order.look = true, c.position + REACH
		order.reload = b.rounds < b.magSize * 0.7 and b.spares
		return order
	elseif not able or b.reloading then
		return nil
	end
	local stays = keepsBusy(m, w, b, c, rush)
	if stays then
		return stays
	end
	local order = goAt(m, w, b, c, RUSH_STOP)
	if order and c.visible and distance < RUSH_SHOOT then
		order.pace = "jog" -- shooting
	end
	return order
end

-- Drifters want what somebody has, not to die for it. Who walks up to one sees him
-- run back to the next corner, and the third time he has had enough. Who hides and
-- stays where he is gets them round him, corner by corner.
local function wary(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	if since == w.now then
		m.gives, m.pressed, m.nextCreep = nil, 0, w.now + between(w, CREEPS[1], CREEPS[2])
	end
	local gives = m.gives
	if gives then
		local there = flat(gives.spot, b.position) <= ARRIVE or b.stuck or w.now >= gives.till
		if not there and (gives.back or not c.visible) then
			return slink(c, b, gives)
		end
		m.gives = nil
		if gives.back then
			m.nextGive = w.now + GIVES_AGAIN
		end
		return nil
	end
	local distance = flat(c.position, b.position)
	if b.healing or b.reloading or b.rounds <= 0 then
		return nil
	end
	local eye, toward = c.position + Cover.EYE, (c.position - b.position) * Vector3.new(1, 0, 1)
	if not c.visible then
		if distance < NEAREST then
			return nil
		end
		for _, member in m.squad.members do
			local other = member.mind.gives
			if other and not other.back then
				return nil -- one at a time, the others watch
			end
		end
		return creep(m, w, b, c, math.rad(40))
	elseif distance > GIVES or distance < 1 or w.now < m.nextGive then
		return nil
	end
	if c.velocity:Dot(-toward.Unit) < COMES and distance > GIVES / 4 then
		return nil
	end
	m.pressed += 1
	if m.pressed >= ENOUGH and m.kind.breaks > 0 then
		m.broken = { up = false, till = w.now, hurtAt = m.hurtAt, to = nil, tries = 0 }
		local order = plain("withdraw")
		order.say = "flee"
		return order
	end
	local spot = Cover.find(w, b.position, eye, 38, true, w.random(), Squad.taken(m.squad, m))
	if spot == nil or leashed(m, spot.position) or flat(spot.position, c.position) < distance + 6 then
		m.nextGive = w.now + 1
		return nil -- nowhere to go: stands and fights
	end
	local new = { spot = spot.position, till = w.now + 5, back = true }
	m.gives = new
	return slink(c, b, new)
end

-- `since` is when this fight began.
function Natures.fight(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local nature = m.kind.nature
	if m.rage or w.now < m.fury then
		return rage(m, w, b, c)
	elseif m.kind.ward then
		return ward(m, w, b, c)
	elseif nature == "shift" then
		return shift(m, w, b, c)
	elseif nature == "command" then
		return command(m, w, b, c, since)
	elseif nature == "ghost" then
		return ghost(m, w, b, c, since)
	elseif nature == "drill" then
		return drill(m, w, b, c, since)
	elseif nature == "post" then
		return post(m, w, b, c)
	elseif nature == "stalk" then
		return Stalk.fight(m, w, b, c)
	elseif nature == "blade" then
		return blade(m, w, b, c)
	elseif nature == nil and m.character.habit == "crew" then
		return crew(m, w, b, c, since)
	elseif nature == nil and m.character.habit == "wary" then
		return wary(m, w, b, c, since)
	end
	return nil
end

---------------------------------------------------------------------------
-- In peace

-- Goes to a place from where the dead can be watched, and waits for whoever
-- comes to search them.
local function vigil(m: Mind, w: World, b: Body): Order?
	local toll = m.toll
	if toll == nil then
		return nil
	end
	local watch = toll.watch
	if watch == nil then
		for _ = 1, 3 do
			local away = about(w, Vector3.zero, 1)
			away = if away.Magnitude > 0.05 then away.Unit else Vector3.xAxis
			local at = w.ground(toll.at + away * between(w, WATCH_FROM, WATCH_TO))
			if at and w.clear(at + Cover.EYE, toll.at + REACH) then
				watch = at
				break
			end
		end
		toll.tries += 1
		if watch == nil and toll.tries >= TOO_MANY then
			watch = w.ground(about(w, toll.at, 8)) or toll.at
		end
		toll.watch = watch
	end
	local order = plain("walk")
	if watch == nil then
		return order
	end
	if toll.till == nil then
		if flat(watch, b.position) > ARRIVE and not b.stuck then
			order.move = watch
			order.pace = if flat(watch, b.position) > 250 then "jog" else "walk"
			return order
		end
		toll.till = w.now + VIGIL * between(w, 0.7, 1.2)
	end
	if w.now >= (toll.till :: number) then
		m.toll = nil
		return nil
	end
	order.state, order.crouch, order.look = "vigil", true, toll.at + REACH
	return order
end

-- Whether the lamp on its hat is out. Only the Foreman and his guards do that.
function Natures.dark(m: Mind, now: number): boolean
	if m.kind.nature ~= "shift" and m.kind.ward == nil then
		return false
	end
	local charge = m.charge
	local lit = not Squad.alarmed(m.squad, now)
		or (charge ~= nil and charge.lit == true and (m.fight ~= nil or #m.squad.members < 2))
	m.litAt = if lit then m.litAt or now else nil
	return not lit
end

-- Someone died there.
function Natures.toll(m: Mind, at: Vector3)
	local toll = m.toll
	-- Once it waits somewhere, it takes more than news to make it move.
	if m.kind.nature == "vulture" and (toll == nil or toll.till == nil) then
		m.toll = { at = at, watch = nil, tries = 0, till = nil }
	end
end

-- Searches a body close by. The server does the searching and says when it's done.
local function search(m: Mind, w: World, b: Body): Order?
	local body = m.body
	if body == nil then
		if not (m.kind.loots or m.squad.strips) or w.now < m.nextBody then
			return nil
		end
		m.nextBody = w.now + BODY_AGAIN
		local at = w.body()
		if at == nil or leashed(m, at) then
			return nil
		end
		body = { at = at, since = w.now }
		m.body = body
	end
	assert(body, "no body to search")
	if b.stuck or w.now - body.since > 45 then
		m.body, m.nextBody = nil, w.now + 40
		return nil
	end
	local order = plain("loot")
	if flat(body.at, b.position) > SEARCH_BODY then
		order.move = body.at
		return order
	end
	order.crouch, order.look, order.loot = true, body.at, body.at
	return order
end

-- Done with the body, or somebody else has it.
function Natures.searched(m: Mind, now: number)
	m.body, m.nextBody = nil, now + BODY_AGAIN
end

function Natures.calm(m: Mind, w: World, b: Body): Order?
	if m.kind.nature == "post" then
		local order = plain("post")
		if flat(m.home, b.position) > 3 and not b.stuck then
			order.move = m.home
		end
		return order
	end
	return vigil(m, w, b) or search(m, w, b)
end

return Natures
