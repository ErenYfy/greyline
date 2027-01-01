--!strict
-- The last seconds of a raid you got out of, seen through your own eyes: you walk
-- out of the town on foot, or the army train takes you along. The bus has
-- a picture of its own (View/Ride). client/WayOut moves the camera by it.
local Ride = require("./Ride")

-- "bus", "walk" or "train". nil is a way out of which nothing is seen.
export type How = "bus" | "walk" | "train"

local Leave = {}

Leave.PACE = 8.5 -- studs per second, in no hurry any more
Leave.WALK = 4.8 -- seconds of walking until you're home
Leave.TRAIN = 6.2 -- and of riding
Leave.PLAIN = 3.4 -- and where there is nothing to be seen: it only goes dark

local STARTS = 0.7 -- seconds until you walk at that pace
local TURNS = 1.1 -- and until you look where you go
local DARKENS = 1.7 -- seconds it takes at the end
local SOON = 1.1 -- the same on foot, where the steps into the light are the picture
local AHEAD = 9 -- studs to where you look
local CORNER = 2 -- studs before and after a corner that it is rounded
local STRIDE, BOB, SWAY = 5.2, 0.11, 0.05 -- studs: between two steps, down at each, to the sides
local LOW, HIGH = 3, 5.4 -- studs of the eyes over the ground

local function smooth(share: number): number
	share = math.clamp(share, 0, 1)
	return share * share * (3 - 2 * share)
end

-- Seconds from getting out until you're home.
function Leave.time(how: How?): number
	return if how == "bus"
		then Ride.LEAVE
		elseif how == "walk" then Leave.WALK
		elseif how == "train" then Leave.TRAIN
		else Leave.PLAIN
end

-- How dark the screen is by then, 0 to 1.
function Leave.dark(how: How?, since: number): number
	if how == "bus" then
		return Ride.dark(since)
	elseif how == nil then
		return smooth(since / Leave.PLAIN)
	end
	local takes = if how == "walk" then SOON else DARKENS
	return smooth((since - Leave.time(how) + takes + 0.1) / takes)
end

-- Studs walked.
function Leave.walked(since: number): number
	local t = math.max(0, since)
	return if t < STARTS then Leave.PACE * t * t / (2 * STARTS) else Leave.PACE * (t - STARTS / 2)
end

-- How many steps that were.
function Leave.steps(since: number): number
	return math.floor(Leave.walked(since) / STRIDE + 0.5)
end

-- The way from where somebody stands: what of it lies behind them is left out.
-- `clear` says whether one can walk straight from one place to another: nobody is
-- led through a car when another point of the way can be reached without.
function Leave.way(feet: Vector3, points: { Vector3 }, clear: ((Vector3, Vector3) -> boolean)?): Ride.Road
	local first, nearest, open = 1, math.huge, false
	for i, point in points do
		local far = (point - feet).Magnitude
		local free = clear == nil or clear(feet, point)
		if (free and not open) or (free == open and far < nearest) then
			first, nearest, open = i, far, free
		end
	end
	local after = points[first + 1]
	if
		after
		and (after - points[first]):Dot(feet - points[first]) > 0
		and (clear == nil or clear(feet, after))
	then
		first += 1
	end
	local list = { feet }
	table.move(points, first, #points, 2, list)
	return Ride.road(list)
end

-- The short way around.
local function around(turn: number): number
	return (turn + math.pi) % (2 * math.pi) - math.pi
end

-- Which way a look goes: around, and up.
local function angles(look: Vector3): (number, number)
	return math.atan2(-look.X, -look.Z), math.asin(math.clamp(look.Y, -1, 1))
end

local function rounded(way: Ride.Road, far: number): Vector3
	local sum = Vector3.zero
	for i = -2, 2 do
		sum += Ride.along(way, math.max(0, far + i * CORNER / 2))
	end
	return sum / 5
end

-- Where the eyes are `since` seconds after. `from` is how they were.
function Leave.walk(way: Ride.Road, from: CFrame, since: number): CFrame
	local far = Leave.walked(since)
	local start = way.points[1]
	local high = math.clamp(from.Position.Y - start.Y, LOW, HIGH)
	local on = rounded(way, far) - (rounded(way, 0) - start) * (1 - smooth(since / TURNS))
	local phase = far / STRIDE * math.pi
	local goes = smooth(since / STARTS)
	local turned = smooth(since / TURNS)
	local aim = rounded(way, far + AHEAD)
	local at = Vector3.new(on.X, on.Y + high - math.abs(math.sin(phase)) * BOB * goes, on.Z)
	-- Turned like a head: around and up or down, never rolled over.
	local yaw, pitch = angles(from.LookVector)
	local toYaw, toPitch = angles((aim + Vector3.new(0, high - 0.7, 0) - at).Unit)
	-- Left or right is settled by where the way starts, or it could change halfway.
	local first = angles((rounded(way, AHEAD) - start).Unit)
	local turn = around(first - yaw) + around(toYaw - first)
	local eye = CFrame.new(at)
		* CFrame.Angles(0, yaw + turn * turned, 0)
		* CFrame.Angles(pitch + (toPitch - pitch) * turned, 0, 0)
	return eye
		* CFrame.new(math.cos(phase) * SWAY * goes, 0, 0)
		* CFrame.Angles(0, 0, math.cos(phase) * 0.006 * goes)
end

return Leave
