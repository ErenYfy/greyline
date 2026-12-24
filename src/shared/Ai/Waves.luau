--!strict
-- How many enemies a raid gets, when, and where they may appear.
export type Point = { position: Vector3, zone: string, danger: number, kind: string }

type Choice = { point: Point, score: number }

local Waves = {}

Waves.TIMES = { 0, 4 * 60, 11 * 60, 19 * 60 } -- seconds into the raid
Waves.MOST = 20 -- Drifters alive at once
Waves.BOSS = 0.75 -- how often the Foreman is in
Waves.GUARDS = 3
Waves.CLEAR = 130 -- studs from any player
Waves.QUIET_START = 170 -- studs from where players start, for the first wave

-- How many should join in this wave.
function Waves.size(wave: number, players: number, alive: number): number
	local wanted = if wave == 1 then 6 + 2 * players else 2 + players
	return math.clamp(wanted, 0, math.max(0, Waves.MOST - alive))
end

-- Splits them into groups of one to three.
function Waves.groups(count: number, random: () -> number): { number }
	local groups = {}
	while count > 0 do
		local group = math.min(count, 1 + math.floor(random() * 3))
		table.insert(groups, group)
		count -= group
	end
	return groups
end

-- A place for one group, or nil when players are everywhere. `seen` asks the
-- map whether a player could watch them appear; `crowd` is who's there already.
function Waves.place(
	points: { Point },
	kind: string,
	keepFrom: { { position: Vector3, distance: number } },
	crowd: { [string]: number },
	seen: (point: Vector3) -> boolean,
	random: () -> number
): Point?
	local choices: { Choice } = {}
	for _, point in points do
		if point.kind ~= kind then
			continue
		end
		local fine = true
		for _, keep in keepFrom do
			fine = fine and (keep.position - point.position).Magnitude >= keep.distance
		end
		if fine then
			table.insert(choices, { point = point, score = (crowd[point.zone] or 0) + random() * 2 })
		end
	end
	table.sort(choices, function(a: Choice, b: Choice): boolean
		return a.score < b.score
	end)
	for _, choice in choices do
		if not seen(choice.point.position) then
			return choice.point
		end
	end
	return nil
end

return Waves
