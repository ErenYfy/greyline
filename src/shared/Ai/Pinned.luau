--!strict
-- Shot at from far away by somebody it can't see: out of the line first, a look
-- round the corner once it is quiet, then nearer from one cover to the next.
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
local REACH, ARRIVE = Thoughts.REACH, Thoughts.ARRIVE

local Pinned = {}

local FAR = 45 -- studs from which on a shot is one from far away
local OFF, PER = 2, 0.06 -- studs they are wrong about where it came from, and for each stud
local KNOWS = 0.03 -- and once it has heard more than one
local FAITH = 0.4 -- of every new shot
local SETTLED = 1 -- seconds behind something after which another shot means they still see it
local REACHES = 38 -- studs to the first cover
local HOP, ROUND, GAIN = 26, 18, 8 -- studs to the next one, around there, and at least nearer
local AGAIN = 1 -- seconds until it looks for cover once more
local DOWN = { 2.5, 5 } -- seconds without a shot before the head comes up
local LOOKS = { 1.5, 3 }
local OVER = 30 -- seconds without a shot

-- A bullet from `from` went past or hit.
function Pinned.shot(m: Mind, w: World, from: Vector3, at: Vector3)
	local far = flat(from, at)
	if far < FAR then
		m.pinned = nil
		return
	end
	local p = m.pinned
	local guess = about(w, from, OFF + (if p then KNOWS else PER) * far)
	if p == nil then
		m.pinned = {
			from = guess,
			shotAt = w.now,
			spot = nil,
			phase = "go",
			till = w.now,
			since = w.now,
			looked = false,
		}
		return
	end
	p.from, p.shotAt = p.from:Lerp(guess, FAITH), w.now
	if p.phase == "look" then
		p.phase, p.since, p.till = "down", w.now, w.now + between(w, DOWN[1], DOWN[2])
	elseif p.phase == "down" and w.now - p.since > SETTLED then
		p.spot, p.till = nil, w.now
	elseif p.phase == "down" then
		p.till = math.max(p.till, w.now + between(w, DOWN[1], DOWN[2]))
		p.looked = false
	end
end

-- No time to stop and stare at something.
function Pinned.hurries(m: Mind): boolean
	return m.pinned ~= nil and m.pinned.phase ~= "look"
end

local function settle(m: Mind, w: World, from: Vector3, reach: number, eye: Vector3): Cover.Spot?
	local spot = Cover.find(w, from, eye, reach, false, w.random(), Squad.taken(m.squad, m))
	return if spot and not leashed(m, spot.position) then spot else nil
end

-- Nil when there is nothing to hide from, or nothing to hide behind.
function Pinned.order(m: Mind, w: World, b: Body, lead: Memory.Lead): Order?
	local p = m.pinned
	if p == nil then
		return nil
	end
	local distance = flat(p.from, b.position)
	if w.now - p.shotAt > OVER or distance < FAR then
		m.pinned = nil
		return nil
	end
	local eye = p.from + Cover.EYE
	local spot = p.spot
	if spot and p.phase ~= "look" and not Cover.shields(w, spot, eye) and w.now - p.shotAt < 1 then
		spot = nil -- came from somewhere else than it thought
	end
	if spot and p.phase == "go" and b.stuck then
		spot = nil
	end
	if spot == nil then
		p.spot = nil
		if w.now < p.till then
			return nil
		end
		p.till = w.now + AGAIN
		spot = settle(m, w, b.position, REACHES, eye)
		if spot == nil then
			return nil
		end
		p.spot, p.phase, p.looked = spot, "go", false
	end
	assert(spot, "nowhere to go")
	lead.at = math.max(lead.at, w.now - 5)
	local order = plain("cover")
	order.look = p.from + REACH
	if p.phase == "go" then
		if flat(spot.position, b.position) > ARRIVE then
			order.move, order.pace, order.look = spot.position, "run", nil
			return order
		end
		p.phase, p.since = "down", w.now
		p.till = w.now + between(w, DOWN[1], DOWN[2])
	end
	if p.phase == "down" then
		order.crouch = true
		order.move = if flat(spot.position, b.position) > 1.5 then spot.position else nil
		order.reload = b.rounds < b.magSize * 0.7 and b.spares
		if w.now < p.till or b.reloading or b.healing then
			return order
		end
		if not p.looked then
			p.looked, p.phase, p.till = true, "look", w.now + between(w, LOOKS[1], LOOKS[2])
			return order
		end
		-- Nobody to be seen from here: nearer.
		local way = (p.from - b.position) * Vector3.new(1, 0, 1)
		local next = settle(m, w, b.position + way.Unit * HOP, ROUND, eye)
		if next and distance - flat(next.position, p.from) >= GAIN then
			p.spot, p.phase, p.looked = next, "go", false
			order.move, order.pace = next.position, "run"
			return order
		end
		m.pinned = nil -- no more cover that way
		return nil
	end
	local short = flat(spot.peek, b.position)
	order.move = if short > (if spot.lean then 0.4 else 1) then spot.peek else nil
	order.near, order.pace = true, "jog"
	order.lean = if short < 2 then spot.lean else nil
	if w.now >= p.till then
		p.phase, p.since, p.till = "down", w.now, w.now + between(w, 0.5, 2)
	end
	return order
end

return Pinned
