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
	ride: { Vector3 }?, -- the road of the bus that comes there (client/Ride)
	eye: Vector3?, -- from where it is seen leaving
	door: Vector3?, -- where one goes in, for the paper map, when the way out is further on
	walk: { Vector3 }?, -- the way out on foot, seen after you're out (client/WayOut)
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

-- One of a squad, looking where it is open; four with one name are a squad's start.
-- Worked out from the town itself: art/map/new/station/starts_look.py.
local function begin(part: string, group: string, x: number, y: number, z: number, turn: number)
	mark("PlayerSpawn", part, Vector3.new(x, y, z), { Group = group })
	list[#list].turn = turn
end

local function way(part: string, id: string, x: number, y: number, z: number, size: Vector3)
	mark("Extract", part, Vector3.new(x, y + size.Y / 2 - 2, z), { Id = id }, size)
end

way(TOWN, "west_line", -78, -0.9, -93, Vector3.new(10, 14, 16)) -- through the hole in the army's fence, beside the track
list[#list].walk = {
	Vector3.new(-79, -0.4, -95.5),
	Vector3.new(-87.5, -0.6, -95.4),
	Vector3.new(-92, -2.2, -91.5),
	Vector3.new(-97, -3.4, -88),
	Vector3.new(-106, -3.4, -87),
	Vector3.new(-140, -3.4, -87),
}
way(TOWN, "freight_gate", -79, 0, -43.5, Vector3.new(9, 14, 11)) -- the iron gate behind the coal yard
-- Through the gate, between the firs and down to the track.
list[#list].walk = {
	Vector3.new(-79, 0, -43.5),
	Vector3.new(-85, 0, -43.5),
	Vector3.new(-90, -0.2, -45.5),
	Vector3.new(-97, -0.2, -51),
	Vector3.new(-104, -1.8, -55),
	Vector3.new(-112, -2.6, -57),
	Vector3.new(-140, -2.2, -57.5),
}
way(TOWN, "roadblock", 15.5, -11.9, 421, Vector3.new(22, 14, 14)) -- where the soldiers shut Station Street
-- Around the lantern and on between the tents.
list[#list].walk = {
	Vector3.new(13, -11.8, 420),
	Vector3.new(5, -11.7, 419),
	Vector3.new(2.2, -11.7, 421.5),
	Vector3.new(1.5, -11.9, 425.8),
	Vector3.new(-5.2, -11.8, 426.4),
	Vector3.new(-5.2, -11.9, 430),
	Vector3.new(-4.6, -12, 433),
	Vector3.new(-5, -12.2, 440),
	Vector3.new(-5, -12.6, 455),
}
-- The far end of the smugglers' tunnel. Its hatch is in the shed behind Number 9,
-- the place in the south furthest from every start: 140 studs on foot, or more.
way(TOWN, "smugglers_tunnel", -85, -20.2, 334.3, Vector3.new(17, 8, 14))
list[#list].door = Vector3.new(-60, -10.4, 335)
-- Along the tunnel into the dark.
list[#list].walk = {
	Vector3.new(-77, -20.2, 330.2),
	Vector3.new(-82, -20.2, 332.4),
	Vector3.new(-90, -20.2, 336.6),
	Vector3.new(-93.5, -20.2, 338.1),
	Vector3.new(-135, -20.2, 354),
}
way(TOWN, "bus_stop", 357, -15, 14, Vector3.new(12, 14, 12)) -- in front of the miners' flats

-- Up the hill from the mist, in the lane beside the houses. Made with the map
-- (art/map/new/ride-bus/route-town.json); it stops with its door at the shelter.
local road = {
	{ 505, -24.12 },
	{ 475, -24.115 },
	{ 465, -23.915 },
	{ 455, -23.409 },
	{ 445, -22.428 },
	{ 435, -21.04 },
	{ 425, -19.459 },
	{ 415, -17.906 },
	{ 405, -16.59 },
	{ 398, -15.913 },
	{ 392, -15.531 },
	{ 385, -15.237 },
	{ 380, -15.136 },
	{ 376, -15.12 },
	{ 372, -15.12 },
}
local ride: { Vector3 } = {}
for _, p in road do
	table.insert(ride, Vector3.new(p[1], p[2], 24))
end
list[#list].ride = ride
-- Outside the army's gate, looking back up at it.
list[#list].eye = Vector3.new(440, -18.2, 36)

-- The wagon of the army train as it stands on the second track (server/Train). It
-- comes from the left.
way(TOWN, "army_train", -24, 1.1, -80, Vector3.new(32, 16, 8.4))

-- The town's main switch, on the wall of the relay room under the signal box, and
-- the electric lock of the wages room upstairs in the post office (server/Mains).
mark("MainsSwitch", TOWN, Vector3.new(-54.8, 4.7, -55.35), {})
mark("MainsDoor", TOWN, Vector3.new(-8.9, 9.2, 113.4), {})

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
walk(TOWN, "Number 9", -36.3, -11, 381) -- the hole in the yard fence, a quiet way to the back door
-- The army's old radio, beyond the tracks. Mostly nobody is there.
drifters(TOWN, "Listening post", 0.3, 103.5, -1, -107.8)
walk(TOWN, "Listening post", 91, -1.1, -94.5)
-- Allotments
drifters(TOWN, "Allotments", 0.3, 150.5, 0.3, -26.5)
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
begin(TOWN, "roadblock_yard", -78.0, -14.1, 438.0, 295)
begin(TOWN, "roadblock_yard", -79.5, -14.3, 441.3, 295)
begin(TOWN, "roadblock_yard", -79.5, -13.8, 434.7, 295)
begin(TOWN, "roadblock_yard", -75.9, -14.1, 440.9, 295)
begin(TOWN, "south_end", 61.5, -10.3, 376.5, 95)
begin(TOWN, "south_end", 61.5, -10.2, 372.9, 95)
begin(TOWN, "south_end", 62.2, -10.4, 380.0, 95)
begin(TOWN, "south_end", 58.8, -10.4, 378.9, 95)
begin(TOWN, "south_yards", -51.0, -8.2, 276.0, 20)
begin(TOWN, "south_yards", -46.5, -8.1, 277.5, 20)
begin(TOWN, "south_yards", -42.3, -7.8, 276.9, 20)
begin(TOWN, "south_yards", -45.3, -8.1, 281.4, 20)
begin(TOWN, "south_gap", 63.0, -8.1, 291.0, 15)
begin(TOWN, "south_gap", 63.7, -8.2, 294.5, 15)
begin(TOWN, "south_gap", 60.9, -7.4, 293.6, 15)
begin(TOWN, "south_gap", 64.5, -7.9, 287.7, 15)
begin(TOWN, "west", -73.5, -3.8, 163.5, 0)
begin(TOWN, "west", -77.1, -4.0, 163.9, 0)
begin(TOWN, "west", -75.0, -4.6, 166.8, 0)
begin(TOWN, "west", -73.8, -5.0, 171.9, 0)
begin(TOWN, "middle_yard", 30.0, -5.4, 205.5, 160)
begin(TOWN, "middle_yard", 26.9, -5.8, 203.7, 160)
begin(TOWN, "middle_yard", 30.0, -5.3, 201.9, 160)
begin(TOWN, "middle_yard", 26.1, -5.6, 200.2, 160)
begin(TOWN, "west_fence", -73.5, -0.7, 79.5, 305)
begin(TOWN, "west_fence", -77.1, -1.3, 79.1, 305)
begin(TOWN, "west_fence", -75.6, -1.6, 82.4, 305)
begin(TOWN, "west_fence", -72.0, -1.7, 82.8, 305)
begin(TOWN, "tracks", 39.0, -0.8, -106.5, 80)
begin(TOWN, "tracks", 39.0, -0.9, -102.9, 80)
begin(TOWN, "tracks", 39.7, -0.8, -110.0, 80)
begin(TOWN, "tracks", 43.5, -0.9, -110.5, 80)
begin(TOWN, "sidings", 142.5, -3.0, -70.5, 290)
begin(TOWN, "sidings", 138.9, -3.0, -70.9, 290)
begin(TOWN, "sidings", 140.4, -3.0, -67.6, 290)
begin(TOWN, "sidings", 141.0, -2.4, -73.8, 290)
begin(TOWN, "checkpoint_road", 151.5, 0.1, 51.0, 20)
begin(TOWN, "checkpoint_road", 157.5, 0.1, 52.8, 20)
begin(TOWN, "checkpoint_road", 153.6, 0.1, 53.9, 20)
begin(TOWN, "checkpoint_road", 154.9, 0.1, 49.9, 20)
begin(TOWN, "flats_road", 247.5, -15.0, 42.0, 270)
begin(TOWN, "flats_road", 243.9, -15.0, 41.6, 270)
begin(TOWN, "flats_road", 246.0, -15.4, 38.7, 270)
begin(TOWN, "flats_road", 250.2, -15.0, 39.6, 270)
begin(TOWN, "gardens", 252.0, -16.6, -99.0, 200)
begin(TOWN, "gardens", 248.6, -16.8, -97.9, 200)
begin(TOWN, "gardens", 249.3, -16.9, -101.4, 200)
begin(TOWN, "gardens", 252.0, -16.9, -104.4, 200)
begin(TOWN, "flats_back", 388.5, -16.7, -96.0, 165)
begin(TOWN, "flats_back", 385.1, -16.8, -97.1, 165)
begin(TOWN, "flats_back", 387.8, -16.8, -99.5, 165)
begin(TOWN, "flats_back", 383.6, -16.8, -100.4, 165)

-- Where the supply crate can land (Raid/Supply), and how the line on the screen
-- says it, with the names on the map (Map/Charts). Level ground under open sky, 6 studs to every side, and
-- not where squads start or get out.
local function drop(part: string, name: string, x: number, y: number, z: number)
	mark("SupplySpot", part, Vector3.new(x, y, z), { Name = name })
end

drop(TOWN, "on Station Square", 15, -0.38, 39)
drop(TOWN, "in front of the Goods Yard", 78, -0.1, 33)
drop(TOWN, "at the Coal Man's Hut", -42, 0, -16.5)
drop(TOWN, "at the Hut across the Line", 129, -1.31, -113)
drop(TOWN, "in the Allotments", 150, -0.05, -9)
drop(TOWN, "at the lower end of the Allotments", 235.5, -14.93, -40.5)
drop(TOWN, "on Upper Street", 16.5, -1.7, 84)
drop(TOWN, "behind the Post Office", -43.5, -2.99, 126)
drop(TOWN, "at the lower end of Upper Street", -16.5, -6.15, 237)
drop(TOWN, "above the Burnt House", 55.5, -6.91, 250.5)
drop(TOWN, "at the lower end of Station Street", 13.5, -10.57, 379)
drop(FLATS, "in front of the flats", 14.5, 0, 30)
drop(FLATS, "in the yard behind the flats", 49, -0.28, -37.5)

local Marks = {}

Marks.list = list

-- Those of the parts the map has now, where they stand.
function Marks.now(): { Mark }
	local now: { Mark } = {}
	for _, one in list do
		if Here.has(one.part) then
			local new = table.clone(one)
			new.at = Here.at(one.part) * one.at
			local function there(points: { Vector3 }?): { Vector3 }?
				local moved = {}
				for _, p in points or {} do
					table.insert(moved, Here.at(one.part) * p)
				end
				return if points then moved else nil
			end
			new.ride, new.walk = there(one.ride), there(one.walk)
			new.door = if one.door then Here.at(one.part) * one.door else nil
			new.eye = if one.eye then Here.at(one.part) * one.eye else nil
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
