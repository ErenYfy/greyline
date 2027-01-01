--!strict
-- How much a place echoes, from how much of it is closed in. The recordings
-- themselves are dry, except for what comes back after a shot.
export type Place = "open" | "room" | "hall"
export type Tail = Place | "street" -- what a shot comes back from

local Surroundings = {}

Surroundings.REACH = 60 -- studs to look for a roof or wall

-- Which way to look: straight up counts most, then four ways up and out, then
-- four ways level.
Surroundings.LOOKS = {
	{ x = 0, y = 1, z = 0, weight = 3 },
	{ x = 0.6, y = 0.8, z = 0, weight = 1 },
	{ x = -0.6, y = 0.8, z = 0, weight = 1 },
	{ x = 0, y = 0.8, z = 0.6, weight = 1 },
	{ x = 0, y = 0.8, z = -0.6, weight = 1 },
	{ x = 1, y = 0.1, z = 0, weight = 0.5 },
	{ x = -1, y = 0.1, z = 0, weight = 0.5 },
	{ x = 0, y = 0.1, z = 1, weight = 0.5 },
	{ x = 0, y = 0.1, z = -1, weight = 0.5 },
}

local CLOSED = 0.7 -- share of the looks that must hit something
local HALL = 17 -- studs on average, about 5 m

-- `distances` has one entry per look: how far to the first thing, or false.
function Surroundings.judge(distances: { number | false }): Place
	local hit, total, away = 0, 0, 0
	for i, look in Surroundings.LOOKS do
		total += look.weight
		local distance = distances[i]
		if distance then
			hit += look.weight
			away += distance * look.weight
		end
	end
	if hit / total < CLOSED then
		return "open"
	end
	return if away / hit > HALL then "hall" else "room"
end

local WALLS = 2 -- of the four level looks, so one lone house isn't a street

-- Like judge, but outside it tells a street with walls from open ground.
function Surroundings.tail(distances: { number | false }): Tail
	local place = Surroundings.judge(distances)
	if place ~= "open" then
		return place
	end
	local walls = 0
	for i, look in Surroundings.LOOKS do
		if look.y < 0.5 and distances[i] then
			walls += 1
		end
	end
	return if walls >= WALLS then "street" else "open"
end

return Surroundings
