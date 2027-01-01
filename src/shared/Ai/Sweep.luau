--!strict
-- Where somebody who searches points gun and light: into doorways, up stairs, at
-- windows, and at the edges somebody could stand behind. One after the other,
-- always the nearest turn away, so that the light wanders through a room and
-- doesn't jump about.
local Cover = require("./Cover")
local Thoughts = require("./Thoughts")

type World = Thoughts.World
export type Sweep = { at: Vector3, till: number, done: { Vector3 } }

local flat, between = Thoughts.flat, Thoughts.between

local Sweep = {}

local REACH = 32 -- studs to a door or a window worth a look
local WAYS = 10 -- directions looked for an edge to hide behind
local NEAR, FAR = 8, 19 -- studs: free up to the first and not to the second is an edge
local REMEMBERS = 6 -- places it has just had the light on
local SAME = 6 -- studs, the same place again
local AHEAD = math.cos(math.rad(75)) -- while it walks it looks where it goes, more or less
local TURN = 14 -- studs a half turn counts for
Sweep.SPEED = 75 -- degrees a second, so that one can see the light come

local function level(way: Vector3): Vector3
	local plain = way * Vector3.new(1, 0, 1)
	return if plain.Magnitude > 0.1 then plain.Unit else Vector3.zAxis
end

-- Everything around here worth a look, with how much it's worth.
local function places(w: World, from: Vector3): { { at: Vector3, worth: number } }
	local list: { { at: Vector3, worth: number } } = {}
	local eye = from + Cover.EYE
	for _, place in if w.places then w.places(from, REACH) else {} do
		local at = place.at + Cover.CHEST
		if flat(from, place.at) > 3 and w.clear(eye, at + (from - place.at) * 0.1) then
			-- Somebody could stand in a door or on a staircase, and only look through a window.
			table.insert(list, { at = at, worth = if place.kind == "window" then 4 else 12 })
		end
	end
	local first = w.random() * 2 * math.pi
	for i = 1, WAYS do
		local angle = first + i / WAYS * 2 * math.pi
		local way = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local near = from + Cover.CHEST + way * NEAR
		if w.clear(eye, near) then
			local edge = not w.clear(eye, from + Cover.CHEST + way * FAR)
			table.insert(
				list,
				{ at = near + way * (if edge then 4 else FAR - NEAR), worth = if edge then 6 else 0 }
			)
		end
	end
	return list
end

-- What to look at now. `toward` is the way it walks, `look` where it points
-- already.
function Sweep.step(before: Sweep?, w: World, from: Vector3, look: Vector3, toward: Vector3?): Sweep
	if before and w.now < before.till then
		return before
	end
	local done = if before then before.done else {}
	local facing = level(look)
	local best: Vector3?, score = nil, -math.huge
	for _, place in places(w, from) do
		local way = level(place.at - from)
		if toward and way:Dot(level(toward)) < AHEAD then
			continue
		end
		local worth = place.worth - TURN * (1 - way:Dot(facing)) / 2 + w.random() * 4
		for _, other in done do
			worth -= if (other - place.at).Magnitude < SAME then 20 else 0
		end
		if worth > score then
			best, score = place.at, worth
		end
	end
	local at = best or (from + Cover.CHEST + (if toward then level(toward) else facing) * FAR)
	table.insert(done, at)
	if #done > REMEMBERS then
		table.remove(done, 1)
	end
	-- The time it takes to get there comes on top.
	local turn = math.deg(math.acos(math.clamp(facing:Dot(level(at - from)), -1, 1)))
	return { at = at, till = w.now + turn / Sweep.SPEED + between(w, 0.5, 1.4), done = done }
end

return Sweep
