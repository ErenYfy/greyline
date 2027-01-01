--!strict
-- Nobody loots a house for ten minutes without once holding their breath. Who has had no
-- enemy anywhere near for a while hears some come past: a group that is in the town anyway
-- takes its next round by there. They know nothing of anybody, walk as they always do and
-- can be heard from far off, so whoever sits still is often passed by.
local Visits = {}

export type Wait = { near: number, long: number } -- when somebody was last near, and how long is too long
export type Group = { at: Vector3, size: number }

Visits.NEAR = 90 -- studs: closer ones are company enough
Visits.FIRST = 150 -- seconds into the raid before the first one
local SHORTEST, LONGEST = 120, 210 -- seconds without anybody
local REACH = 340 -- studs they come from at most
local BESIDE, WIDE = 28, 70 -- studs from the player they pass: the next house, not his lap
local FLOOR = 14 -- studs up or down

function Visits.wait(now: number, random: () -> number): Wait
	return { near = now, long = SHORTEST + (LONGEST - SHORTEST) * random() }
end

function Visits.due(wait: Wait, now: number): boolean
	return now - wait.near >= wait.long
end

-- Which group: the nearest. Several come before somebody on his own.
function Visits.pick(groups: { Group }, player: Vector3): number?
	local best, least = nil, math.huge
	for i, group in groups do
		local away = (group.at - player).Magnitude
		local score = away + (if group.size < 2 then 80 else 0)
		if away >= Visits.NEAR and away <= REACH and score < least then
			best, least = i, score
		end
	end
	return best
end

-- Where they go: one of the places of their rounds that lies beside the player.
function Visits.past(places: { Vector3 }, player: Vector3, random: () -> number): Vector3?
	local fits: { Vector3 } = {}
	for _, place in places do
		local way = place - player
		local away = (way * Vector3.new(1, 0, 1)).Magnitude
		if away >= BESIDE and away <= WIDE and math.abs(way.Y) < FLOOR then
			table.insert(fits, place)
		end
	end
	return if #fits > 0 then fits[1 + math.floor(random() * #fits)] else nil
end

return Visits
