--!strict
-- The supply crate that comes down by parachute in the middle of a raid: when,
-- where, and how high it is at a given moment. The server decides, every client
-- works out the same way down from two times.
local Supply = {}

export type Side = { x: number, z: number, name: string }
export type Place = { at: Vector3, name: string } -- "on the station square"

Supply.SIZE = Vector3.new(7, 5, 5) -- the crate
Supply.FALL = 48 -- seconds in the air
Supply.HIGH = 330 -- studs above the ground where the chute opens
Supply.AWAY = 780 -- as far from the middle of the map as it can land

local FIRST = { 5 * 60, 9 * 60 } -- seconds into the raid at which it is down, earliest and latest
local AGAIN = { 19 * 60, 25 * 60 }
local APART = 2 * 60 -- at least, between it and the army train: one thing at a time
local SECOND = 0.35 -- chance of another one
local SWAY = math.rad(5)
local LEVEL = 1.5 -- studs the ground may be uneven under it
local TRIES = 80

-- Seconds after the start of the raid at which one leaves the plane. The first is
-- down well before the army train stops, another comes only once that has left;
-- `stands` and `leaves` are its times in this raid, if it comes.
function Supply.times(roll: () -> number, stands: number?, leaves: number?): { number }
	local last = math.min(FIRST[2], (stands or math.huge) - APART)
	local times = { FIRST[1] + (last - FIRST[1]) * roll() - Supply.FALL }
	if roll() < SECOND then
		local from = math.max(AGAIN[1], (leaves or 0) + APART)
		table.insert(times, from + math.max(0, AGAIN[2] - from) * roll() - Supply.FALL)
	end
	return times
end

-- Open, level ground. `top` says what a thing falling at x, z would land on, and
-- whether that is the ground itself.
function Supply.spot(roll: () -> number, top: (x: number, z: number) -> (number, boolean)): Vector3?
	local halfX, halfZ = Supply.SIZE.X / 2 + 3, Supply.SIZE.Z / 2 + 3
	for _ = 1, TRIES do
		local x, z = (roll() * 2 - 1) * Supply.AWAY, (roll() * 2 - 1) * Supply.AWAY
		local low: number = math.huge
		local high: number = -math.huge
		local open = true
		-- Close enough together to notice the trunk of a tree.
		for step = 0, 24 do
			local across, along = step % 5 / 2 - 1, step // 5 / 2 - 1
			local y, ground = top(x + across * halfX, z + along * halfZ)
			open = open and ground
			low = math.min(low, y)
			high = math.max(high, y)
			if not open or high - low > LEVEL then
				open = false
				break
			end
		end
		if open then
			return Vector3.new(x, (low + high) / 2, z)
		end
	end
	return nil
end

-- One of the places the map has for it, each only once in a raid while there are
-- others. `places` gets shorter.
function Supply.take(roll: () -> number, places: { Place }): Place?
	if #places == 0 then
		return nil
	end
	return table.remove(places, math.min(#places, 1 + math.floor(roll() * #places)))
end

-- Where the bottom of the crate is, some seconds after it left the plane.
function Supply.at(land: Vector3, turn: number, since: number): CFrame
	local left = math.clamp(1 - since / Supply.FALL, 0, 1)
	local sway = math.sin(since * 0.9) * SWAY * math.min(1, left * 8)
	return CFrame.new(land + Vector3.new(0, Supply.HIGH * left, 0))
		* CFrame.Angles(0, turn, 0)
		* CFrame.Angles(sway, 0, sway * 0.6)
end

-- Where to look for it, in words: the nearest place with a name.
function Supply.words(land: Vector3, sides: { Side }): string
	local best: Side?, near = nil, math.huge
	for _, side in sides do
		local away = math.sqrt((land.X - side.x) ^ 2 + (land.Z - side.z) ^ 2)
		if away < near then
			best, near = side, away
		end
	end
	if best == nil then
		return "Supply crate landing"
	elseif near < 120 then
		return `Supply crate landing at the {string.lower(best.name)}`
	end
	local x, z = land.X - best.x, land.Z - best.z
	local way = if math.abs(x) > math.abs(z)
		then (if x > 0 then "east" else "west")
		else (if z > 0 then "south" else "north")
	return `Supply crate landing {way} of the {string.lower(best.name)}`
end

local CLOSE = 90 -- studs
local WAYS = { "east", "south-east", "south", "south-west", "west", "north-west", "north", "north-east" }

-- The same for one person: names mean nothing yet to somebody who is new in town,
-- but everybody has a compass.
function Supply.from(words: string, land: Vector3, here: Vector3?): string
	if here == nil then
		return words
	end
	local x, z = land.X - here.X, land.Z - here.Z
	if math.sqrt(x * x + z * z) < CLOSE then
		return `{words}, close to you`
	end
	local way = math.floor(math.atan2(z, x) / (math.pi / 4) + 0.5) % 8 + 1
	return `{words}, {WAYS[way]} of you`
end

return Supply
