--!strict
-- How the Moles hunt. Years in the dark: they hear a footstep three houses away
-- and hardly see past the next one. They follow a noise without a word, stand
-- still while somebody looks their way, and come from behind when the hands are
-- busy. A few quick shots, then they are gone and it starts again. Whoever goes
-- slowly and looks back is left alone, and a lamp in the face sends them running.
local Cover = require("./Cover")
local Memory = require("./Memory")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type Mind = Thoughts.Mind
type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order

local flat, plain, between, leashed = Thoughts.flat, Thoughts.plain, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE = Thoughts.REACH, Thoughts.ARRIVE

local Stalk = {}

-- What they do with the gun down. It only comes up to shoot, and that is the warning.
Stalk.LOW = { creep = true, still = true, lurk = true } :: { [string]: boolean }

local SIDE = math.cos(math.rad(52)) -- somebody looks their way
local BEAM, DAZZLE = math.cos(math.rad(16)), 60 -- a lamp right in the face, studs it reaches
local STARE, FAR_STARE = 0.8, 0.15 -- seconds they stand still in somebody's view before they go, close by and further off
local FAR = 32
local FEARS = 75 -- studs from which being looked at matters at all
local BEHIND = 7 -- studs behind someone's back is where they want to be
local JOG, WALK = 70, 38 -- studs from which they hurry, and from which they walk upright
local BUSY, BACK, CLOSE = 30, 17, 8 -- studs to somebody with busy hands, to a back, and to anyone
local TURNED = 1.6 -- seconds a back has to be turned
local STOP = 9 -- studs at which they stand and shoot
local HURT = 1 -- seconds a hit sends them away
local AGAIN = 12 -- seconds without anybody after which a hunt is over
local ENOUGH = 4 -- times they slip away before they fight like anybody

export type State = {
	way: "creep" | "strike" | "slip",
	till: number,
	at: number,
	watched: number, -- seconds somebody has been looking
	turned: number, -- and looking elsewhere
	spot: Vector3?,
	there: boolean,
	slips: number,
}

function Stalk.new(now: number): State
	return {
		way = "creep",
		till = 0,
		at = now,
		watched = 0,
		turned = 0,
		spot = nil,
		there = false,
		slips = 0,
	}
end

-- Somewhere they can't be seen from, at a run. False when there is no such place.
local function slip(s: State, m: Mind, w: World, b: Body, c: Memory.Contact): boolean
	local eye = c.position + Cover.EYE
	local found = Cover.find(w, b.position, eye, 42, true, w.random(), Squad.taken(m.squad, m))
	if found == nil or leashed(m, found.position) or s.slips >= ENOUGH then
		return false
	end
	s.way, s.spot, s.there, s.till = "slip", found.position, false, w.now + 6
	s.slips += 1
	return true
end

local function hidden(s: State, w: World, b: Body, c: Memory.Contact): Order?
	local spot = s.spot
	if not s.there then
		if spot and flat(spot, b.position) > ARRIVE and not b.stuck and w.now < s.till then
			local order = plain("slip")
			order.move, order.pace = spot, "run"
			return order
		end
		s.there, s.till = true, w.now + between(w, 4, 9)
	end
	if w.now >= s.till or (c.visible and flat(c.position, b.position) < CLOSE) then
		s.way, s.watched, s.turned = "creep", 0, 0
		return nil
	end
	local order = plain("lurk")
	order.crouch, order.look = true, c.position + REACH
	order.reload = b.rounds < b.magSize * 0.7 and b.spares
	order.heal = b.heals > 0 and (b.bleeding or b.health < 0.6) and not b.healing
	return order
end

function Stalk.fight(m: Mind, w: World, b: Body, c: Memory.Contact): Order?
	local s: State = m.stalk or Stalk.new(w.now)
	if w.now - s.at > AGAIN then
		s = Stalk.new(w.now) -- another hunt
	end
	m.stalk = s
	local dt = math.clamp(w.now - s.at, 0, 0.5)
	s.at = w.now
	local distance = flat(c.position, b.position)
	local sight = if c.visible and w.sight then w.sight(c.who) else nil
	local facing = -1
	if sight and distance > 0.5 then
		local level = (sight.look * Vector3.new(1, 0, 1))
		if level.Magnitude > 0.05 then
			facing = level.Unit:Dot(((b.position - c.position) * Vector3.new(1, 0, 1)).Unit)
		end
	end
	local seen = facing > SIDE and distance < FEARS
	s.watched = if seen then s.watched + dt else math.max(0, s.watched - dt)
	s.turned = if c.visible and not seen then s.turned + dt else 0

	-- Eyes like that can't stand a lamp.
	local dazzled = sight ~= nil and sight.lamp and facing > BEAM and distance < DAZZLE
	if s.way ~= "slip" and (dazzled or w.now - m.hurtAt < HURT) and (dazzled or distance > STOP) then
		if not slip(s, m, w, b, c) and s.slips >= ENOUGH then
			return nil
		end
	end
	if s.way == "slip" then
		local order = hidden(s, w, b, c)
		if order then
			return order
		end
	end

	if s.way == "creep" then
		local busy = sight ~= nil and sight.busy
		if
			c.visible
			and b.rounds > 0
			and not b.reloading
			and (distance < CLOSE or (busy and distance < BUSY) or (s.turned > TURNED and distance < BACK))
		then
			s.way, s.till = "strike", w.now + between(w, 2.5, 4)
		elseif seen and s.watched > (if distance > FAR then FAR_STARE else STARE) then
			if not slip(s, m, w, b, c) then
				return nil -- nowhere to go: fights like anybody
			end
			return hidden(s, w, b, c)
		elseif seen then
			local order = plain("still")
			order.crouch, order.look = true, c.position + REACH
			return order
		end
	end

	if s.way == "strike" then
		if w.now < s.till and not b.stuck and b.rounds > 0 and w.now - c.knownAt < 2 then
			local order = plain("strike")
			order.look, order.target = c.position + REACH, if c.visible then c else nil
			if distance > STOP or not c.visible then
				order.move, order.pace = w.ground(c.position) or c.position, "jog"
			end
			return order
		end
		if slip(s, m, w, b, c) then
			return hidden(s, w, b, c)
		end
		s.way = "creep"
		return nil
	end

	-- After them, to where they aren't looking.
	if leashed(m, c.position) or b.stuck or (not c.visible and distance < ARRIVE + 2) then
		return nil
	end
	local order = plain("creep")
	local goal = c.position
	if sight then
		local back = (sight.look * Vector3.new(1, 0, 1))
		if back.Magnitude > 0.05 then
			goal = w.ground(c.position - back.Unit * BEHIND) or goal
		end
	end
	order.move = goal
	order.pace = if distance > JOG then "jog" else "walk"
	order.crouch = distance < WALK
	order.look = if c.visible then c.position + REACH else nil
	order.reload = b.rounds < b.magSize * 0.7 and b.spares and distance > WALK
	return order
end

return Stalk
