--!strict
-- What the new town doesn't bring along by itself: where squads start, where
-- enemies come from and walk to, and its ways out. In studs, as that part of the
-- map was made (see Map/Here); the heights are the floor there. Somebody can walk
-- to all of them. The server makes the parts out of it (server/Marks).
local Here = require("./Here")

export type Mark = {
	tag: string,
	part: string,
	at: Vector3,
	size: Vector3?,
	turn: number?, -- degrees
	way: CFrame?, -- how it is turned where it stands
	solid: boolean?,
	attributes: { [string]: any },
}

local TOWN, FLATS = "station", "miners_flats"

local list: { Mark } = {}

local function mark(tag: string, part: string, at: Vector3, attributes: { [string]: any }, size: Vector3?)
	table.insert(list, { tag = tag, part = part, at = at, size = size, attributes = attributes })
end

local function walk(part: string, zone: string, x: number, y: number, z: number)
	mark("EnemyPatrol", part, Vector3.new(x, y + 0.3, z), { Zone = zone })
end

local function drifters(part: string, zone: string, danger: number, x: number, y: number, z: number)
	mark("EnemySpawn", part, Vector3.new(x, y + 0.3, z), { Zone = zone, Danger = danger })
	walk(part, zone, x, y, z)
end

-- A boss with his men, or a lookout.
local function party(
	part: string,
	zone: string,
	danger: number,
	kind: string,
	x: number,
	y: number,
	z: number
)
	mark("EnemySpawn", part, Vector3.new(x, y + 0.3, z), { Zone = zone, Danger = danger, Kind = kind })
end

local function begin(part: string, group: string, x: number, y: number, z: number)
	mark("PlayerSpawn", part, Vector3.new(x, y, z), { Group = group })
end

local function way(part: string, id: string, x: number, y: number, z: number, size: Vector3)
	mark("Extract", part, Vector3.new(x, y + size.Y / 2 - 2, z), { Id = id }, size)
end

way(TOWN, "west_line", -78, -0.9, -93, Vector3.new(10, 14, 16)) -- along the rails, past the waggons
way(TOWN, "freight_gate", -79, 0, -43.5, Vector3.new(9, 14, 11)) -- the iron gate behind the coal yard
way(TOWN, "roadblock", 15.5, -11.9, 421, Vector3.new(22, 14, 14)) -- where the soldiers shut Station Street
way(TOWN, "bus_stop", 357, -15, 14, Vector3.new(12, 14, 12)) -- in front of the miners' flats

-- Burning drums. They stand in the town with a glow of their own (`Lit`); this
-- gives them flames, a sound, and somebody who warms up there (Ai/Outings).
-- `apart`: behind a fence, so nobody can get there.
local function drum(part: string, x: number, y: number, z: number, apart: boolean?)
	mark("Fire", part, Vector3.new(x, y + 2.75, z), { Size = 1, Lit = true, Apart = apart })
end

drum(TOWN, 27.6, -0.2, 14.6) -- on the station square
drum(TOWN, 19, -12.3, 439.4, true) -- at the roadblock

-- The piece of rail the Foreman calls his men with (Ai/Rollcall), on chains from
-- the roof over the dock of the goods shed. `High` is how far it hangs over the
-- floor, `Up` how long the chains are.
mark("Iron", TOWN, Vector3.new(108.2, 3 + 3.7, -48.5), { High = 3.7, Up = 4.9 })

-- Beds somebody sleeps in at night (Ai/Outings). `x`, `y`, `z` is the floor under
-- the middle, `high` the top of the mattress, `turn` the way to the pillow in
-- degrees, and `side` where one gets in: 1 is to the right of that way, 0 when
-- there is no room to (nobody sleeps in that one). The town
-- only draws its beds, so this also makes them something one can't walk through.
local function bed(
	part: string,
	x: number,
	y: number,
	z: number,
	high: number,
	wide: number,
	long: number,
	turn: number,
	side: number
)
	table.insert(list, {
		tag = "Bed",
		part = part,
		at = Vector3.new(x, y + high / 2, z),
		size = Vector3.new(wide, high, long),
		turn = turn,
		solid = true,
		attributes = { Side = side },
	})
end

bed(TOWN, -21.1, 2.79, 338.6, 2.15, 3.4, 6, -90, 1)
bed(TOWN, -18.4, 9.25, 87.4, 2.15, 3.8, 7, 90, 1)
bed(TOWN, -12.1, 2.79, 341.9, 2.15, 5.6, 6.8, 90, -1)
bed(TOWN, -9.9, 0.6, -21.3, 0.43, 2.8, 5.8, 86, 1)
bed(TOWN, -9.75, 9.2, 137.3, 2.15, 3.4, 8.3, 90, 1)
bed(TOWN, -9.75, 9.2, 141.2, 2.15, 3.4, 8.3, 90, 0) -- too close to the other one
bed(TOWN, -8.4, 13.79, 345, 0.67, 3.4, 6.6, 6, -1)
bed(TOWN, -6.3, 0.6, -28.6, 0.43, 2.8, 5.8, 8, -1)
bed(TOWN, 23.5, 14.4, -29.1, 2.15, 3.4, 6, 0, 1)
bed(TOWN, 43.15, 10.3, 82.3, 2.15, 5.2, 6.3, -90, -1)
bed(TOWN, 117.4, 12, -38.4, 0.5, 2.8, 6.2, 0, -1)
bed(TOWN, 208.5, -7.87, -27.55, 0.5, 2.7, 6.2, -90, 1)
bed(TOWN, 293.2, -1, -8.8, 2.15, 3.6, 6.6, 0, 1)
bed(TOWN, 293.4, -12, -8.5, 2.15, 3.8, 6.8, 0, 1)
bed(TOWN, 327.3, 21, -8.7, 2.15, 3.6, 6.8, 0, -1)
bed(TOWN, 328, -1, -8.8, 0.64, 3.6, 6.6, 2, -1)

-- Railway station
drifters(TOWN, "Railway station", 0.5, 16.5, 0.6, -30.5)
drifters(TOWN, "Railway station", 0.5, 30.5, 0.6, -54.5)
drifters(TOWN, "Railway station", 0.5, -29.5, 0.6, -52.5)
drifters(TOWN, "Railway station", 0.5, -3.5, 0.6, -26.5)
drifters(TOWN, "Railway station", 0.5, 48.5, 0.6, -30.5)
drifters(TOWN, "Railway station", 0.5, -56.5, -0.1, -39.5)
drifters(TOWN, "Railway station", 0.5, 20.5, -0.6, -100.5)
-- Goods yard
drifters(TOWN, "Goods yard", 0.6, 110.5, -0.1, 3.5)
drifters(TOWN, "Goods yard", 0.6, 128.5, -0.1, -12.5)
drifters(TOWN, "Goods yard", 0.6, 90.5, -0.1, 1.5)
drifters(TOWN, "Goods yard", 0.6, 97.5, 3, -28.5)
drifters(TOWN, "Goods yard", 0.6, 104.5, 3, -35.5)
drifters(TOWN, "Goods yard", 0.6, 105.5, 3, -46.5)
-- Station square
drifters(TOWN, "Station square", 0.4, -18.5, -0.2, 13.5)
drifters(TOWN, "Station square", 0.4, 60.5, -0.2, 27.5)
drifters(TOWN, "Station square", 0.4, 43.5, -0.2, 2.5)
drifters(TOWN, "Station square", 0.4, -2.5, -0.2, 15.5)
-- Miners' flats
drifters(FLATS, "Miners' flats", 0.5, 10.5, -0.2, 23.5)
drifters(FLATS, "Miners' flats", 0.5, 20.5, -0.3, -50.5)
drifters(FLATS, "Miners' flats", 0.5, 10.5, -1.6, -90.5)
drifters(FLATS, "Miners' flats", 0.5, 80.5, 0, 9.5)
drifters(FLATS, "Miners' flats", 0.5, 20.5, 3, -14.5)
drifters(FLATS, "Miners' flats", 0.5, 55.5, -1.2, -80.5)
-- Upper street
drifters(TOWN, "Upper street", 0.35, 16.5, -3.1, 129.5)
drifters(TOWN, "Upper street", 0.35, -39.5, -4, 159.5)
drifters(TOWN, "Upper street", 0.35, 60.5, -3.7, 150.5)
drifters(TOWN, "Upper street", 0.35, 16.5, -5.2, 199.5)
drifters(TOWN, "Upper street", 0.35, -14.5, -1.8, 118.5)
drifters(TOWN, "Upper street", 0.35, 45.5, -0.7, 84.5)
-- Old street
drifters(TOWN, "Old street", 0.3, 14.5, -8.2, 297.5)
drifters(TOWN, "Old street", 0.3, 12.5, -7.1, 259.5)
drifters(TOWN, "Old street", 0.3, 47.5, -7.4, 310.5)
drifters(TOWN, "Old street", 0.3, 8.5, -9.8, 346.5)
drifters(TOWN, "Old street", 0.3, 14.5, -7.9, 289.5)
-- The richest house of the town: somebody is always after it.
drifters(TOWN, "Number 9", 0.5, -42, -10.3, 348)
drifters(TOWN, "Number 9", 0.5, -24, -8.2, 360)
drifters(TOWN, "Number 9", 0.5, -24, 2.8, 348)
drifters(TOWN, "Number 9", 0.5, -24, 13.8, 360)
walk(TOWN, "Number 9", -48, -10.6, 372)
walk(TOWN, "Number 9", -60, -10.8, 348)
walk(TOWN, "Number 9", -24, -10.3, 384)
-- Allotments
drifters(TOWN, "Allotments", 0.3, 150.5, 0.3, -25.5)
drifters(TOWN, "Allotments", 0.3, 180.5, -1.7, -10.5)
drifters(TOWN, "Allotments", 0.3, 220.5, -13.1, -10.5)
party(TOWN, "Goods yard", 0.8, "foreman", 97.5, 3, -28.5)
party(TOWN, "Goods yard", 0.8, "foreman", 104.5, 3, -35.5)
party(TOWN, "Railway station", 0.8, "dispatcher", 16.5, 0.6, -30.5)
party(TOWN, "Railway station", 0.8, "dispatcher", -3.5, 0.6, -26.5)
party(FLATS, "Miners' flats", 0.8, "brandt", 20.5, -0.3, -50.5)
party(FLATS, "Miners' flats", 0.8, "brandt", 20.5, 3, -14.5)
party(TOWN, "Checkpoint road", 0.8, "ferryman", 172.5, -0.4, 29.5)
party(TOWN, "Checkpoint road", 0.8, "ferryman", 190.5, -4.3, 27.5)
party(TOWN, "Railway station", 0.5, "lookout", -56.5, 10.9, -50.5)
party(TOWN, "Railway station", 0.5, "lookout", -40.5, 12.4, -74.5)
party(TOWN, "Goods yard", 0.5, "lookout", 116.5, 12, -30.5)
walk(TOWN, "Checkpoint road", 160.5, 0, 29.5)
walk(TOWN, "Checkpoint road", 205.5, -9, 27.5)
walk(TOWN, "Checkpoint road", 180.5, -1.7, 29.5)
-- Thirteen places for four squads (Raid/Spawns), so nobody can guess where the
-- others are. Each is out of sight of all the others, behind something, and not
-- close to a way out that is free. Found with starts.py next to tools/raids.
begin(TOWN, "roadblock_yard", -78, -14.2, 438)
begin(TOWN, "south_end", 61.5, -10.4, 376.5)
begin(TOWN, "south_yards", -51, -8.3, 276)
begin(TOWN, "south_gap", 63, -8, 291)
begin(TOWN, "west", -73.5, -4.4, 163.5)
begin(TOWN, "middle_yard", 30, -5.5, 205.5)
begin(TOWN, "west_fence", -73.5, -1.6, 79.5)
begin(TOWN, "tracks", 39, -0.9, -106.5)
begin(TOWN, "sidings", 142.5, -3.2, -70.5)
begin(TOWN, "checkpoint_road", 151.5, 0, 51)
begin(TOWN, "flats_road", 247.5, -15, 42)
begin(TOWN, "gardens", 252, -16.8, -99)
begin(TOWN, "flats_back", 388.5, -16.8, -96)

local Marks = {}

Marks.list = list

-- Those of the parts the map has now, where they stand.
function Marks.now(): { Mark }
	local now: { Mark } = {}
	for _, one in list do
		if Here.has(one.part) then
			local new = table.clone(one)
			new.at = Here.at(one.part) * one.at
			if one.turn then
				new.way = Here.at(one.part).Rotation * CFrame.Angles(0, math.rad(one.turn), 0)
			end
			table.insert(now, new)
		end
	end
	return now
end

-- The new town is a fifth of the old one across: fewer come, and from less far.
function Marks.small(): boolean
	return not Here.has(Here.OLD)
end

-- What the part of the new town is called that somebody is in.
function Marks.where(at: Vector3): string?
	local best: string?, nearest = nil, 60
	for _, one in Marks.now() do
		local far = (one.at - at).Magnitude
		if one.tag == "EnemyPatrol" and far < nearest then
			best, nearest = one.attributes.Zone, far
		end
	end
	return best
end

return Marks
