--!strict
-- Where a dropped thing comes to lie: in front of whoever drops it, never behind a wall
-- they stand at, not over an edge when there is floor beside it, and next to what lies there
-- already, not in it. The server asks this; Lying.rest then lays it on the ground.
local Dropped = {}

export type Room = {
	-- How far one gets from a point along a way, 1 is all of it.
	free: (from: Vector3, way: Vector3) -> number,
	-- The floor under a point.
	floor: (at: Vector3) -> Vector3?,
	-- What lies near already.
	others: { Lies },
}

-- Its length is along X.
export type Lies = { at: CFrame, long: number, wide: number }

local AHEAD = { 2, 3, 3.8, 1.3 } -- studs from the middle of the body
local TURNS = { 0, 30, -30, 60, -60, 90, -90, 130, -130, 180 } -- degrees from where they look
local LIES = { 80, 55, 105, 30, 130, 0 } -- degrees from there: rather across than along
local STEP = 3.6 -- studs the floor can be below the feet
local FEET = 3 -- and the feet below the middle of the body
local WALL = 0.25 -- studs it stays away from one
local LOW = Vector3.new(0, 0.35, 0) -- over the floor, where it lies
local OVER = 0.6 -- an end in the air this far above the floor sticks out over an edge
local STEEP = 0.9 -- how much stairs rise with every stud
local SAME = 1 -- studs: nothing lies right on another thing, if there is any other room
local CLOSE = 0.9 -- things may touch a little: they aren't boxes

-- How far two things lie in each other, seen from above. Not at all below 0.
local function inside(a: Lies, b: Lies): number
	local gap = b.at.Position - a.at.Position
	if math.abs(gap.Y) > 1 then
		return -1 -- on another floor, or a table
	end
	local least = math.huge
	for _, axis in { a.at.RightVector, a.at.LookVector, b.at.RightVector, b.at.LookVector } do
		local size = 0
		for _, one in { a, b } do
			size += math.abs(one.at.RightVector:Dot(axis)) * one.long + math.abs(one.at.LookVector:Dot(axis)) * one.wide
		end
		least = math.min(least, size / 2 * CLOSE - math.abs(gap:Dot(axis)))
	end
	return least
end

-- How much of `half` a thing lying on `on` has for its one end. Over an edge counts as half
-- closed: there may be a banister, and those stop no ray.
local function reach(room: Room, on: Vector3, half: Vector3): number
	local free = room.free(on + LOW, half)
	if free < 1 then
		return free
	end
	local under = room.floor(on + LOW + half)
	local down = if under then on.Y - under.Y else math.huge
	return if down > OVER + half.Magnitude * STEEP then 0.5 else 1
end

-- `from` is the middle of the body and where it looks, `long` and `wide` how much
-- room the thing takes up. Returns where on the floor, and turned how, its length along X.
function Dropped.find(from: CFrame, long: number, wide: number, askew: number, room: Room): CFrame
	local _, yaw = from:ToOrientation()
	local middle = from.Position
	local best: CFrame? = nil
	local least = math.huge
	for i, ahead in AHEAD do
		for j, turn in TURNS do
			local face = yaw + math.rad(turn)
			local way = CFrame.Angles(0, face, 0).LookVector
			if room.free(middle, way * (ahead + wide / 2 + WALL)) < 1 then
				continue
			end
			local on = room.floor(middle + way * ahead)
			if on == nil then
				continue
			end
			local bad = (i - 1) * 2 + (j - 1) * 0.6 -- the first ones are the best
			local drop = middle.Y - FEET - on.Y
			if drop > STEP then
				bad += 40 + drop
			end
			if bad >= least then
				continue
			end
			-- Turned so that neither end is in a wall.
			local lies, clear = CFrame.Angles(0, face, 0), 0
			for _, side in LIES do
				local at = CFrame.Angles(0, face + math.rad(side) + askew, 0)
				local half = at.RightVector * (long / 2 + WALL * 0.5)
				local open = math.min(reach(room, on, half), reach(room, on, -half))
				if open > clear then
					lies, clear = at, open
				end
				if open >= 1 then
					break
				end
			end
			bad += (1 - clear) * 30
			local here = CFrame.new(on) * lies
			for _, other in room.others do
				local deep = inside({ at = here, long = long, wide = wide }, other)
				if deep > 0 then
					bad += 8 + deep * 3
					bad += if (other.at.Position - on).Magnitude < SAME then 25 else 0
				end
			end
			if bad < least then
				best, least = here, bad
			end
		end
	end
	-- Walled in: at their own feet.
	return best or CFrame.Angles(0, yaw + askew, 0) + (room.floor(middle) or middle - Vector3.new(0, FEET, 0))
end

return Dropped
