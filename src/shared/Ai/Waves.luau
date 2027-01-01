--!strict
-- How many drifters each area has over a raid, when more come, and where they
-- may appear.
export type Point = { position: Vector3, zone: string, danger: number, kind: string }

-- For a full raid. `most` is how many it is filled up to again, `raid` how many
-- come in all.
export type Crowd = { start: number, most: number, raid: number }

type Choice = { point: Point, score: number }

local Waves = {}

Waves.MOST = 26 -- drifters alive at once
Waves.CLEAR = 130 -- studs from any player
Waves.QUIET_START = 170 -- studs from where players start, for the first ones
-- The same in the new town; distances from players only. `full` players get the numbers
-- below, one alone gets the share `alone` of them: its streets must not be empty for him.
-- Measured with pretend players who play carefully:
-- two in five get out alone or with a friend, three in ten in a full raid.
Waves.SMALL = {
	most = 18,
	clear = 70,
	start = 140,
	boss = 200,
	pull = 120, -- studs from which a shot calls them over
	calm = { 45, 280 },
	early = 120, -- seconds: until then `start` counts for the first ones
	full = 10,
	alone = 0.8,
}

-- At night in the new town so many areas begin with a full group instead of one or
-- two alone. They camp: at a fire or in a house with beds (Outings). Who came early
-- is missing later, so a raid has no more of them.
Waves.CAMPS = { most = 2, chance = 0.5, size = 3 }

local AGAIN = { 4 * 60, 7 * 60 } -- seconds until an area may get more
local LAST = 28 * 60 -- nobody new so close to the end
local ALONE = 0.5 -- share of the numbers below for a single player
local FULL = 16

-- Bosses, their men and lookouts come on top (Bosses).
Waves.areas = {
	["Gas station"] = { start = 2, most = 2, raid = 6 },
	["Town centre"] = { start = 4, most = 5, raid = 14 },
	["Apartment blocks"] = { start = 4, most = 5, raid = 13 },
	["Rail yard"] = { start = 3, most = 4, raid = 11 },
	["Factory"] = { start = 3, most = 4, raid = 10 },
	["Foreman's building"] = { start = 1, most = 2, raid = 4 },
	["Docks"] = { start = 2, most = 3, raid = 8 },
	["Canal bridge"] = { start = 1, most = 2, raid = 4 },
	["Sawmill"] = { start = 2, most = 3, raid = 7 },
	["Radio hill"] = { start = 1, most = 2, raid = 4 },
	["South checkpoint"] = { start = 1, most = 1, raid = 3 },
	-- Small places: empty at first, somebody passes by later.
	["Hunters' camp"] = { start = 0, most = 1, raid = 2 },
	["Field farm"] = { start = 0, most = 1, raid = 2 },
	["Evacuation point"] = { start = 0, most = 1, raid = 2 },
	["South line"] = { start = 0, most = 1, raid = 2 },
	-- The new town.
	["Railway station"] = { start = 2, most = 3, raid = 7 },
	["Goods yard"] = { start = 2, most = 3, raid = 6 },
	["Station square"] = { start = 1, most = 2, raid = 4 },
	["Miners' flats"] = { start = 2, most = 3, raid = 7 },
	["Upper street"] = { start = 2, most = 3, raid = 6 },
	["Old street"] = { start = 2, most = 3, raid = 6 },
	["Number 9"] = { start = 1, most = 2, raid = 4 },
	["Allotments"] = { start = 0, most = 1, raid = 2 },
	["Listening post"] = { start = 0, most = 1, raid = 2 },
} :: { [string]: Crowd }

-- A place no area is named for, a test range for example.
local ANYWHERE: Crowd = { start = 16, most = 18, raid = 50 }

function Waves.crowd(zone: string, players: number, small: boolean?): Crowd
	local full = Waves.areas[zone] or ANYWHERE
	local alone, all = ALONE, FULL
	if small then
		alone, all = Waves.SMALL.alone, Waves.SMALL.full
	end
	local share = alone + (1 - alone) * math.clamp((players - 1) / (all - 1), 0, 1)
	local function part(count: number): number
		return if count == 0 then 0 else math.max(1, math.floor(count * share + 0.5))
	end
	return { start = part(full.start), most = part(full.most), raid = part(full.raid) }
end

-- How many should join an area now. `there` are alive in it, `came` have been in
-- it so far, `alive` are on the whole map.
function Waves.size(
	crowd: Crowd,
	first: boolean,
	there: number,
	came: number,
	alive: number,
	most: number?
): number
	local wanted = (if first then crowd.start else crowd.most) - there
	return math.max(0, math.min(wanted, crowd.raid - came, (most or Waves.MOST) - alive))
end

-- Seconds into the raid when the area is looked at again; nil when that's it.
function Waves.again(time: number, random: () -> number): number?
	local at = time + AGAIN[1] + (AGAIN[2] - AGAIN[1]) * random()
	return if at < LAST then at else nil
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
