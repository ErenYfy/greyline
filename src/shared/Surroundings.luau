--!strict
-- How much a place echoes, from how much of it is closed in. The recordings
-- themselves are dry; this is the only echo in the game besides far-off shots.
export type Place = "open" | "room" | "hall"

local Surroundings = {}

Surroundings.REACH = 60 -- studs to look for a roof or wall

-- Which way to look: straight up counts double, then four ways up and out, then
-- four ways level.
Surroundings.LOOKS = {
	{ x = 0, y = 1, z = 0, weight = 2 },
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

return Surroundings
