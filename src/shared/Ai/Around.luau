--!strict
-- Soldiers who know their trade: when a fight has gone on for a while, one of them
-- goes round to somebody's side while the others keep that one busy from where they
-- are. He runs all the way, so that he can be heard, and his first round goes past.
local Cover = require("./Cover")
local Memory = require("./Memory")
local Rooms = require("./Rooms")
local Squad = require("./Squad")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
type Body = Thoughts.Body
type Order = Thoughts.Order
type Mind = Thoughts.Mind

local flat, plain, between, leashed = Thoughts.flat, Thoughts.plain, Thoughts.between, Thoughts.leashed
local REACH, ARRIVE, HURT = Thoughts.REACH, Thoughts.ARRIVE, Thoughts.HURT

local Around = {}

local MANY = 2 -- it takes two to keep somebody busy
local AFTER, AGAIN_FROM, AGAIN_TO = 10, 30, 45 -- seconds into a fight, and between two
local HIDDEN, KNOWN = 1.5, 10 -- seconds out of sight, and since anybody knew where
local NEAREST, FURTHEST = 40, 140 -- studs
local BESIDE, LEAST, MOST = 0.7, 34, 65 -- studs to their side he ends, by the distance
local SHOWN, STEPS = 6, 6 -- studs of the way that may be in plain sight, and points looked at
local LASTS, THERE = 14, 6 -- seconds for the way, and to find them from there
local SIDE = 0.77 -- cosine of how far round counts
local GAP = 1.5 -- seconds in plain sight he just runs on
local WAITS, HEARD = 1.2, 3 -- seconds he takes before the first round, and since he set off
local TURNS = 1.5 -- seconds to turn round from the run and have a look
local MOVED = 30 -- studs from where they were: no good any more

-- Somebody else is on the way or there: the others spare their rounds meanwhile.
function Around.busy(m: Mind): boolean
	local round = m.squad.round
	return round ~= nil and round.by ~= m
end

local function ends(m: Mind, w: World)
	m.squad.round = nil
	m.squad.nextRound = w.now + between(w, AGAIN_FROM, AGAIN_TO)
end

-- Whether that is another side of them than the one he came from.
local function beside(from: Vector3, now: Vector3, at: Vector3): boolean
	local before, after = (from - at) * Vector3.new(1, 0, 1), (now - at) * Vector3.new(1, 0, 1)
	return before.Magnitude > 1 and after.Magnitude > 1 and before.Unit:Dot(after.Unit) < SIDE
end

-- Studs of the way on which they see him before he is beside them.
local function shown(w: World, from: Vector3, way: { Vector3 }, at: Vector3): number
	local sum, before, eye = 0, from, at + Cover.EYE
	for _, stop in way do
		for i = 1, STEPS do
			local on = before:Lerp(stop, i / STEPS)
			if beside(from, on, at) then
				return sum
			end
			sum += if w.clear(eye, on + Cover.CHEST) then flat(before, stop) / STEPS else 0
		end
		before = stop
	end
	return sum
end

local function sets(m: Mind, w: World, b: Body, c: Memory.Contact, since: number)
	local squad, distance = m.squad, flat(c.position, b.position)
	if
		#squad.members < MANY
		or w.now < squad.nextRound
		or w.now - since < AFTER
		or c.visible
		or w.now - c.seenAt < HIDDEN
		or w.now - c.knownAt > KNOWN
		or distance < NEAREST
		or distance > FURTHEST
		or b.reloading
		or b.healing
		or b.health < 0.6
		or w.now - m.hurtAt < 4
		or b.rounds < b.magSize * 0.5
		or not Squad.covered(squad, m, w.now)
	then
		return
	end
	local way = Rooms.round(w, b.position, c.position, math.clamp(distance * BESIDE, LEAST, MOST))
	if way == nil or shown(w, b.position, way, c.position) > SHOWN or leashed(m, way[#way]) then
		squad.nextRound = w.now + 1 -- somebody else may have a better way
		return
	end
	squad.round = {
		by = m,
		way = way,
		at = c.position,
		from = b.position,
		since = w.now,
		till = w.now + LASTS,
		there = nil,
	}
	squad.sent = { mind = m, at = w.now } -- a friend waves him on
end

-- What he does about it, nil for everybody else.
function Around.order(m: Mind, w: World, b: Body, c: Memory.Contact, since: number): Order?
	local squad = m.squad
	local round = squad.round
	if round and (w.now >= round.till or Squad.index(squad, round.by) == 0) then
		ends(m, w)
		return nil
	elseif round == nil then
		sets(m, w, b, c, since)
		round = squad.round
	end
	if round == nil or round.by ~= m then
		return nil
	elseif w.now - m.hurtAt < HURT or b.healing or b.stuck or flat(round.at, c.position) > MOVED then
		ends(m, w)
		return nil
	end
	local there: number = round.there or w.now
	if round.there == nil then
		local stop = round.way[1]
		if stop and flat(stop, b.position) <= ARRIVE then
			table.remove(round.way, 1)
			stop = round.way[1]
		end
		round.gap = if c.visible then round.gap or w.now else nil
		local side = beside(round.from, b.position, c.position)
		local through = c.visible and not side and w.now - (round.gap or w.now) < GAP
		if stop and (through or not c.visible) then
			local order = plain("bound")
			order.move, order.pace = stop, "run"
			return order
		end
		if c.visible and not side then
			ends(m, w) -- seen from the front: a fight like any other
			return nil
		end
		round.there, round.till = w.now, w.now + THERE
	end
	local order = plain("shoot")
	order.look, order.warns = c.position + REACH, true
	if c.visible then
		local saw = round.saw or w.now
		order.say = if round.saw then nil else "contact"
		round.saw = saw
		if m.shotAt > there then
			ends(m, w) -- they know now, and he goes on like the others
		elseif w.now - saw > WAITS and w.now - round.since > HEARD then
			order.target = c
		end
	elseif w.clear(b.position + Cover.EYE, c.position + Cover.EYE) then
		if w.now - there > TURNS then
			ends(m, w) -- they are gone
		end
	else
		order.move, order.pace = w.ground(c.position) or c.position, "jog"
	end
	return order
end

return Around
