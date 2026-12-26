--!strict
-- How bosses and special enemies differ from everybody else. Each nature may
-- answer first, in a fight or in peace; with nil the usual thinking in Mind
-- goes on.
local Cover = require("./Cover")
local Memory = require("./Memory")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type Mind = Thoughts.Mind
type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order

local flat, plain, about, between, leashed =
	Thoughts.flat, Thoughts.plain, Thoughts.about, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE, HURT = Thoughts.REACH, Thoughts.ARRIVE, Thoughts.HURT

local Natures = {}

local BLADE = 6.5 -- studs at which a swing can land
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
local COLD = 14 -- seconds without a sign of someone
local WATCH_FROM, WATCH_TO = 26, 48 -- studs from the dead to where the Undertaker waits
local VIGIL = 80 -- seconds
local TOO_MANY = 12 -- tries to find a place to watch from
local BODY_AGAIN = 5
local SEARCH_BODY = 4.5 -- studs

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

local function charge(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	local state = m.charge
	if state == nil or w.now >= state.till then
		-- Goes in, then takes a breath behind something, then goes in again.
		local on = state == nil or not state.on
		state = { on = on, till = w.now + (if on then between(w, 7, 11) else between(w, 3, 5)) }
		m.charge = state
		if on then
			m.shouted = w.now
			Squad.push(m.squad, m, (state :: any).till)
		end
		local order = if on then goAt(m, w, b, c, AT_ARMS) else nil
		if order then
			order.say = "charge"
		end
		return order
	end
	local dry = b.rounds <= 0 or b.reloading
	if not state.on or (dry and flat(c.position, b.position) > 20) or w.now - c.knownAt > 12 then
		return nil
	end
	return goAt(m, w, b, c, AT_ARMS)
end

-- Raging: no cover, no rest, until one of them is dead.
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

-- Like soldiers cross a street: one runs a short way closer, the others kneel,
-- light on, and keep that head down. There is always one in the open and always
-- a gun on the place where someone was last.
local function drill(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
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
	if Squad.runs(m.squad, m, c.position, w.now) and b.rounds > 0 and not b.reloading then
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
		if flat(slip.spot, b.position) > ARRIVE and not b.stuck then
			local order = plain("bound")
			order.move, order.pace = slip.spot, "run"
			return order
		end
		Squad.ran(m.squad, m, w.now)
	else
		m.slip = nil
	end
	if c.visible or f.spot then
		return nil -- shoots like anybody, from behind something if there is anything
	end
	local order = plain("overwatch")
	order.crouch, order.look = true, c.position + REACH
	order.reload = b.rounds < b.magSize * 0.4 and b.spares
	if w.now >= f.nextBlind and w.now - c.knownAt < 8 and b.rounds > b.magSize * 0.4 then
		order.target, order.blind = c, true
		if w.now > f.nextBlind + 0.8 then
			f.nextBlind = w.now + between(w, 1.5, 3.5)
		end
	end
	return order
end

-- Shoots from where it is. When it gets hit it ducks, like anybody.
local function post(m: Mind, w: World, _b: Body, c: Memory.Contact): Order?
	if w.now - m.hurtAt < HURT then
		return nil
	end
	local order = plain("watch")
	order.look = c.position + REACH
	order.target = if c.visible then c else nil
	return if w.now - c.knownAt < 25 then order else nil
end

local function blade(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	local distance = flat(c.position, b.position)
	if distance > RUSH or w.now - c.knownAt > 10 then
		return nil
	end
	local order = goAt(m, w, b, c, 3)
	if order then
		order.target, order.pace = nil, "run"
		order.strike = c.visible and distance <= BLADE
	end
	return order
end

-- `since` is when this fight began.
function Natures.fight(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local nature = m.kind.nature
	if m.rage then
		return rage(m, w, b, c)
	elseif nature == "charge" then
		return charge(m, w, b, c)
	elseif nature == "command" then
		return command(m, w, b, c, since)
	elseif nature == "ghost" then
		return ghost(m, w, b, c, since)
	elseif nature == "drill" then
		return drill(m, w, b, c)
	elseif nature == "post" then
		return post(m, w, b, c)
	elseif nature == "blade" then
		return blade(m, w, b, c)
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
		if not m.kind.loots or w.now < m.nextBody then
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
