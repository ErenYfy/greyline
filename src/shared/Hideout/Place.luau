--!strict
-- The hideout as a place: an old shelter under Halvard. A hall with three rooms
-- on each side and a shooting range at its east end, all plain data (see
-- Map/Sketch), so the game, the specs and the offline pictures show the same.
--
-- Studs: +X east, +Y up, +Z south, the hall's floor middle is the origin.
local Sketch = require("../Map/Sketch")

type Colour = Sketch.Colour

-- What a part of the hideout is made of. `lid` (the ceiling) and `near` (the
-- south wall) are left out when looking in from above. The lights of `fire` burn
-- without power, all others need it.
export type Part = {
	main: Sketch.Sketch,
	lid: Sketch.Sketch,
	near: Sketch.Sketch,
	fire: Sketch.Sketch,
}

export type Spot = {
	id: string,
	x: number, -- middle of the room
	turned: boolean, -- south of the hall
}

local Place = {}

Place.HIGH = 12
Place.WIDE = 12 -- half of a room's width
Place.DEEP = 22
Place.HALL = { x = 38, z = 9 } -- half of the hall's length and width
Place.DOOR = { wide = 6, high = 9.4 } -- half of an opening's width
Place.RANGE = { from = 39, to = 129, z = 6 }

local HIGH, WIDE, DEEP = Place.HIGH, Place.WIDE, Place.DEEP
local HALL, DOOR, RANGE = Place.HALL, Place.DOOR, Place.RANGE
local FRONT = HALL.z + 1 -- where a room begins

Place.spots = {
	{ id = "stash", x = -26, turned = false },
	{ id = "workbench", x = 0, turned = false },
	{ id = "generator", x = 26, turned = false },
	{ id = "medical", x = -26, turned = true },
	{ id = "water", x = 0, turned = true },
	{ id = "server", x = 26, turned = true },
} :: { Spot }

local PLAIN: Colour = { 255, 255, 255 }
local RAW: Colour = { 172, 170, 162 }
local FLOOR: Colour = { 150, 148, 141 }
local EDGE: Colour = { 118, 120, 116 }
local STEEL: Colour = { 92, 98, 98 }
local WARM: Colour, COOL: Colour = { 255, 214, 160 }, { 236, 242, 255 }
local FIRE: Colour = { 255, 160, 84 }

local function part(): Part
	return {
		main = Sketch.new(0, 0, 0),
		lid = Sketch.new(0, 0, 0),
		near = Sketch.new(0, 0, 0),
		fire = Sketch.new(0, 0, 0),
	}
end

function Place.spot(id: string): Spot
	for _, spot in Place.spots do
		if spot.id == id then
			return spot
		end
	end
	error(`no room {id}`)
end

-- A point of a room in the hideout: `x` from its middle, to the right for someone
-- who looks in from the hall, `deep` from the hall's wall.
function Place.at(spot: Spot, x: number, deep: number): (number, number)
	if spot.turned then
		return spot.x - x, FRONT + deep
	end
	return spot.x + x, -FRONT - deep
end

-- Which room a point is in, or nil in the hall.
function Place.inside(x: number, z: number): string?
	for _, spot in Place.spots do
		local deep = if spot.turned then z - FRONT else -FRONT - z
		if math.abs(x - spot.x) < WIDE and deep > -0.5 and deep < DEEP then
			return spot.id
		end
	end
	return nil
end

-- Writing a room ------------------------------------------------------------

-- Every room is written as if it lay north of the hall. Things face the hall
-- when their turn is 0.
type Room = { spot: Spot, part: Part }

local FACING: { [string]: { [boolean]: Sketch.Facing } } = {
	hall = { [false] = "south", [true] = "north" }, -- on the back wall
	back = { [false] = "north", [true] = "south" }, -- on the hall's wall
	right = { [false] = "east", [true] = "west" }, -- on the left wall
	left = { [false] = "west", [true] = "east" }, -- on the right wall
}

-- What belongs to the back wall of the southern rooms goes when that wall goes.
local function layer(room: Room, deep: number): Sketch.Sketch
	return if room.spot.turned and deep > DEEP - 0.3 then room.part.near else room.part.main
end

local function put(room: Room, id: string, x: number, deep: number, turn: number?, y: number?, scale: number?)
	local px, pz = Place.at(room.spot, x, deep)
	local way = (turn or 0) + (if room.spot.turned then 180 else 0)
	layer(room, deep):prop(id, px, y or 0, pz, way, scale)
end

-- From the ceiling, so it is gone when looking in from above.
local function hang(room: Room, id: string, x: number, deep: number, turn: number?)
	local px, pz = Place.at(room.spot, x, deep)
	room.part.lid:prop(id, px, HIGH, pz, (turn or 0) + (if room.spot.turned then 180 else 0))
end

local function slab(
	room: Room,
	surface: string,
	colour: Colour,
	from: { number }, -- x, y, deep
	to: { number },
	solid: boolean?
)
	local ax, az = Place.at(room.spot, from[1], from[3])
	local bx, bz = Place.at(room.spot, to[1], to[3])
	layer(room, from[3]):box(
		surface,
		colour,
		{ math.min(ax, bx), from[2], math.min(az, bz) },
		{ math.max(ax, bx), to[2], math.max(az, bz) },
		{ solid = solid == true }
	)
end

local function stain(
	room: Room,
	id: string,
	x: number,
	deep: number,
	wide: number,
	long: number,
	turn: number?
)
	local px, pz = Place.at(room.spot, x, deep)
	room.part.main:overlay(id, px, 0.1, pz, wide, long, "up", turn)
end

-- A picture on a wall: "hall" is the back wall, seen from the hall.
local function onWall(
	room: Room,
	id: string,
	wall: string,
	x: number,
	deep: number,
	y: number,
	w: number,
	h: number
)
	local px, pz = Place.at(room.spot, x, deep)
	layer(room, deep):overlay(id, px, y, pz, w, h, FACING[wall][room.spot.turned])
end

-- A lamp on the ceiling and its light.
local function lamp(
	room: Room,
	id: string,
	x: number,
	deep: number,
	bright: number,
	colour: Colour,
	turn: number?
)
	hang(room, id, x, deep, turn)
	local px, pz = Place.at(room.spot, x, deep)
	local low = if id == "cord_lamp" then 3.4 elseif id == "theatre_lamp" then 4.4 else 0.9
	room.part.main:light(px, HIGH - low, pz, 26, bright, colour, if id == "ceiling_light" then 150 else nil)
end

local function lantern(room: Room, x: number, deep: number, y: number)
	local px, pz = Place.at(room.spot, x, deep)
	room.part.fire:prop("lantern", px, y, pz, x * 40)
	room.part.fire:light(px, y + 1.6, pz, 15, 0.7, FIRE)
end

-- Paint or panels on all four walls, leaving the opening free.
local function lining(room: Room, surface: string, colour: Colour, low: number, high: number, thick: number)
	slab(room, surface, colour, { -WIDE, low, 0 }, { -WIDE + thick, high, DEEP })
	slab(room, surface, colour, { WIDE - thick, low, 0 }, { WIDE, high, DEEP })
	slab(room, surface, colour, { -WIDE + thick, low, DEEP - thick }, { WIDE - thick, high, DEEP })
	for side = -1, 1, 2 do
		local a, b = side * DOOR.wide, side * (WIDE - thick)
		slab(room, surface, colour, { math.min(a, b), low, 0 }, { math.max(a, b), high, thick })
	end
	if high > DOOR.high then
		local from = math.max(low, DOOR.high)
		slab(room, surface, colour, { -DOOR.wide, from, 0 }, { DOOR.wide, high, thick })
	end
end

local function floor(room: Room, surface: string, colour: Colour)
	slab(room, surface, colour, { -WIDE, -0.1, 0 }, { WIDE, 0.06, DEEP })
end

-- Two-tone walls with a line between them.
local function painted(room: Room, below: Colour, above: Colour, line: Colour)
	lining(room, "paint", below, 0, 4.4, 0.08)
	lining(room, "paint", line, 4.4, 4.6, 0.1)
	lining(room, "plaster", above, 4.6, HIGH, 0.08)
end

-- Nobody has touched it since the shelter closed.
local function abandoned(room: Room)
	local flip = if room.spot.x == 0 then -1 else 1
	put(room, "junk_heap", -5 * flip, 15, room.spot.x)
	put(room, "junk_heap", 6.5 * flip, 8, 130 + room.spot.x, 0, 0.8)
	put(room, "rubble", 1 * flip, 19, 40)
	put(room, "carton_pile", 8.5 * flip, 18.6, 200)
	put(room, "oil_drum", -9.6 * flip, 5, 20)
	stain(room, "dirt", 0, 10, 20, 18)
	stain(room, "dirt", 4 * flip, 4, 12, 9, 70)
	stain(room, "oil", -3 * flip, 6, 7, 6, 20)
	onWall(room, "leak", "hall", 3 * flip, DEEP - 0.03, 8, 8, 7.6)
	onWall(room, "leak", "right", -WIDE + 0.03, 12, 8.4, 9, 7)
	onWall(room, "crack0", "hall", -6 * flip, DEEP - 0.03, 6.4, 8, 8)
	hang(room, "ceiling_light_dead", 0, 9, 90)
end

-- The rooms, level by level ---------------------------------------------------

local levels: { [string]: { (room: Room) -> () } } = {}

levels.stash = {
	function(room)
		lining(room, "paint", { 96, 104, 98 }, 0, 4, 0.06)
		put(room, "metal_shelf", -7.6, 20.7)
		put(room, "metal_shelf", -0.6, 20.7)
		put(room, "wood_crate", 8.6, 18.6, 12)
		put(room, "wood_crate", 9.4, 14, -8)
		put(room, "carton_pile", 6.2, 20.2, 185)
		put(room, "pallet", -8.6, 12, 4)
		put(room, "ammo_boxes", -8.6, 12, 80, 0.62)
		put(room, "kit_stand", -9.6, 5.4, 90)
		stain(room, "dirt", 0, 10, 18, 16)
		lamp(room, "cord_lamp", 0, 11, 1.5, WARM)
		lantern(room, 8.6, 18.4, 3)
	end,
	function(room)
		painted(room, { 74, 88, 84 }, { 206, 202, 188 }, { 46, 56, 54 })
		put(room, "store_rack", -6.6, 20.4)
		put(room, "metal_shelf", 2, 20.7)
		put(room, "metal_shelf", 8.6, 20.7)
		put(room, "wood_crate", 9.3, 13.6, -84)
		put(room, "ammo_boxes", 10, 9.4, 90)
		put(room, "rifle_rack", -10.9, 10, 90)
		put(room, "kit_stand", -9.8, 3.6, 60)
		put(room, "carton_pile", 9.6, 17.4, 100)
		stain(room, "dirt", 1, 9, 16, 14)
		lamp(room, "ceiling_light", -4, 11, 1.4, WARM, 90)
		lamp(room, "ceiling_light", 5, 11, 1.4, WARM, 90)
		lantern(room, 9.3, 13.6, 3)
	end,
	function(room)
		painted(room, { 74, 88, 84 }, { 214, 210, 196 }, { 206, 150, 52 })
		floor(room, "concrete", { 128, 132, 128 })
		put(room, "store_rack", -6.4, 20.4)
		put(room, "store_rack", 3, 20.4)
		put(room, "metal_shelf", 10.9, 14.6, -90)
		put(room, "metal_shelf", 10.9, 7.6, -90)
		put(room, "rifle_rack", -10.9, 13, 90)
		put(room, "kit_stand", -10, 7.6, 90)
		put(room, "kit_stand", -10, 4.2, 90)
		put(room, "wood_crate", 9.6, 19.4, 4)
		put(room, "ammo_boxes", 9.8, 2.8, 180)
		lamp(room, "ceiling_light", -5, 11, 1.6, WARM, 90)
		lamp(room, "ceiling_light", 5, 11, 1.6, WARM, 90)
		lantern(room, 9.6, 19.2, 3)
	end,
	function(room)
		painted(room, { 48, 60, 64 }, { 220, 216, 202 }, { 206, 150, 52 })
		floor(room, "slabs", { 150, 150, 144 })
		put(room, "store_rack", -6.6, 20.4)
		put(room, "store_rack", 2.6, 20.4)
		put(room, "store_rack", 10.6, 13, -90)
		put(room, "rifle_rack", -10.9, 14.4, 90)
		put(room, "rifle_rack", -10.9, 7, 90)
		put(room, "kit_stand", -8.9, 2.4, 160)
		put(room, "kit_stand", 9.7, 5.6, -90)
		put(room, "kit_stand", 9.7, 2.4, -90)
		put(room, "ammo_boxes", 9.6, 20.2, 0)
		put(room, "wood_crate", 0, 11.4, 90)
		put(room, "ammo_boxes", 0, 8, 0)
		lamp(room, "ceiling_light", -6, 12, 1.7, WARM, 90)
		lamp(room, "ceiling_light", 0, 12, 1.7, WARM, 90)
		lamp(room, "ceiling_light", 6, 12, 1.7, WARM, 90)
		lantern(room, 0, 11.4, 3)
	end,
}

levels.generator = {
	function(room)
		lining(room, "paint", { 104, 98, 84 }, 0, 4, 0.06)
		put(room, "pallet", 0, 12.6, 3)
		put(room, "genset_small", 0, 12.6, 0, 0.62)
		put(room, "fuel_cans", -7.6, 19.6, 12)
		put(room, "oil_drum", 9.6, 19.4)
		put(room, "wood_crate", 9, 14.4, 20)
		stain(room, "oil", -1, 9, 8, 7)
		stain(room, "dirt", 0, 10, 18, 16)
		lamp(room, "cord_lamp", 0, 12, 1.5, WARM)
		lantern(room, 9, 14.4, 3)
	end,
	function(room)
		painted(room, { 86, 82, 66 }, { 204, 198, 180 }, { 206, 150, 52 })
		put(room, "genset_diesel", -2, 14.6)
		put(room, "fuel_drum_rack", 9.2, 18, -30)
		put(room, "switch_wall", -11, 7.4, 90)
		put(room, "fuel_cans", 9.4, 11, -80)
		put(room, "tool_board", 11.86, 5.4, -90, 6)
		put(room, "fire_extinguisher", -6, 21.8, 0, 3.4)
		stain(room, "oil", -2, 11, 9, 7)
		stain(room, "oil", 8.4, 16, 5, 5, 60)
		lamp(room, "ceiling_light", -4, 9.4, 1.4, WARM)
		lamp(room, "ceiling_light", 5, 9.4, 1.4, WARM)
		lantern(room, 9.6, 6, 0)
	end,
	function(room)
		painted(room, { 62, 68, 70 }, { 216, 214, 204 }, { 206, 150, 52 })
		floor(room, "concrete", { 122, 110, 92 })
		put(room, "genset_silent", -2.4, 14)
		put(room, "fuel_tank_wall", -4.6, 20.1)
		put(room, "switch_wall", -11, 5.6, 90)
		put(room, "switch_wall", 11, 16, -90)
		put(room, "tool_cabinet", 10.4, 9.6, -90)
		put(room, "fuel_cans", 9.4, 4.4, -80)
		put(room, "fire_extinguisher", 11.8, 7, -90, 3.4)
		put(room, "fire_extinguisher", 11.8, 11.9, -90, 3.4)
		for side = -1, 1, 2 do -- keep clear of the machine
			slab(
				room,
				"paint",
				{ 212, 164, 44 },
				{ side * 6.6 - 2.5, 0.06, 10.6 },
				{ side * 6.6 - 2.1, 0.09, 17.2 }
			)
		end
		slab(room, "paint", { 212, 164, 44 }, { -9.1, 0.06, 10.4 }, { 4.5, 0.09, 10.8 })
		lamp(room, "ceiling_light", -5, 8, 1.6, COOL)
		lamp(room, "ceiling_light", 4, 8, 1.6, COOL)
		lamp(room, "ceiling_light", 7.6, 17, 1.3, COOL)
		lantern(room, 9.6, 1.8, 0)
	end,
}

levels.workbench = {
	function(room)
		lining(room, "paint", { 98, 88, 72 }, 0, 4, 0.06)
		put(room, "bench_rough", -2, 18.4)
		put(room, "tool_board", -2, 21.86, 0, 6.2)
		put(room, "stool", -1, 14.8, 20)
		put(room, "wood_crate", 8.6, 18.4, 6)
		put(room, "carton_pile", 9, 13.4, 110)
		put(room, "tyre_stack", -9.8, 19.4)
		stain(room, "dirt", 0, 10, 18, 16)
		stain(room, "oil", -4, 14, 6, 5)
		lamp(room, "cord_lamp", -1, 16, 1.6, WARM)
		lantern(room, 8.6, 18.2, 3)
	end,
	function(room)
		painted(room, { 82, 74, 60 }, { 208, 200, 182 }, { 48, 42, 34 })
		put(room, "workbench", -4.4, 20)
		put(room, "tool_board", -4.4, 21.84, 0, 6.2)
		put(room, "tool_cabinet", 1.8, 20.6)
		put(room, "solder_desk", 8.2, 20.2)
		put(room, "pillar_drill", -10.4, 14, 90)
		put(room, "metal_shelf", 10.9, 12, -90)
		put(room, "wood_crate", -9.2, 7.6, 84)
		put(room, "stool", 8, 16.8)
		put(room, "stool", -3.4, 16.4)
		stain(room, "oil", -7, 13, 6, 6)
		lamp(room, "ceiling_light", -5, 15, 1.5, WARM)
		lamp(room, "ceiling_light", 5, 15, 1.5, WARM)
		lantern(room, -9.2, 7.6, 3)
	end,
	function(room)
		painted(room, { 44, 56, 64 }, { 216, 212, 200 }, { 206, 150, 52 })
		floor(room, "rubber", { 96, 98, 96 })
		put(room, "bench_steel", -3.4, 20.2)
		put(room, "solder_desk", 10.4, 14, -90)
		put(room, "metal_shelf", 7.8, 20.8)
		put(room, "pillar_drill", -10.4, 13.2, 90)
		put(room, "tool_cabinet", -10.6, 8.6, 90)
		put(room, "compressor", -10.4, 3.8, 90)
		put(room, "ammo_boxes", 9.6, 7.4, -90)
		put(room, "gas_cage", 10.2, 3, -90, 0, 0.8)
		put(room, "stool", -2, 16.4)
		put(room, "stool", 7, 14)
		lamp(room, "ceiling_light", -6, 15.4, 1.6, COOL)
		lamp(room, "ceiling_light", 1, 15.4, 1.6, COOL)
		lamp(room, "ceiling_light", 7, 9, 1.6, COOL, 90)
		lantern(room, 5.4, 20.6, 0)
	end,
}

levels.medical = {
	function(room)
		lining(room, "paint", { 104, 118, 108 }, 0, 4, 0.06)
		put(room, "field_cot", -6.6, 15.6)
		put(room, "drip_stand", -9.6, 19.4)
		put(room, "wood_crate", -1.6, 19, 4)
		put(room, "first_aid_box", 1.6, 21.9, 0, 6)
		put(room, "metal_shelf", 7, 20.7)
		put(room, "bin", 10.6, 14, -90, 0, 0.8)
		put(room, "stool", -1.8, 14)
		stain(room, "dirt", 0, 10, 18, 16)
		lamp(room, "cord_lamp", -3, 14, 1.6, WARM)
		lantern(room, -1.6, 19, 3)
	end,
	function(room)
		painted(room, { 92, 134, 124 }, { 218, 218, 208 }, { 60, 92, 84 })
		put(room, "hospital_bed", -7, 17)
		put(room, "drip_stand", -3.8, 19.6)
		put(room, "medicine_cabinet", 2, 20.8)
		put(room, "medicine_cabinet", 7.6, 20.8)
		put(room, "sink", 11.2, 14.6, -90)
		put(room, "med_trolley", -1.6, 13.4, 70)
		put(room, "screen_cloth", -10.4, 7.6, 74)
		put(room, "bin", 10.6, 10.8, -90, 0, 0.8)
		put(room, "first_aid_box", 11.88, 7.4, -90, 6)
		stain(room, "dirt", 2, 7, 14, 10)
		lamp(room, "ceiling_light", -5, 14, 1.6, COOL)
		lamp(room, "ceiling_light", 5, 14, 1.6, COOL)
		lantern(room, 9.8, 5, 0)
	end,
	function(room)
		floor(room, "tiles", { 196, 208, 204 })
		lining(room, "tiles", { 206, 222, 216 }, 0, 7, 0.1)
		lining(room, "paint", { 92, 134, 124 }, 7, 7.3, 0.12)
		lining(room, "plaster", { 228, 228, 220 }, 7.3, HIGH, 0.08)
		put(room, "hospital_bed", 0, 13)
		put(room, "med_trolley", 4.4, 14, 90)
		put(room, "drip_stand", -3.4, 16.4)
		put(room, "medicine_cabinet", -8.8, 20.8)
		put(room, "medicine_cabinet", -3, 20.8)
		put(room, "medicine_cabinet", 2.8, 20.8)
		put(room, "sink", 8.2, 21)
		put(room, "hospital_bed", 9.4, 8, 180)
		put(room, "screen_cloth", 7.8, 14.6, 0)
		put(room, "field_cot", -9.8, 11, 0)
		put(room, "first_aid_box", -11.88, 4, 90, 6)
		put(room, "bin", 10.8, 20.4, 0, 0, 0.8)
		lamp(room, "theatre_lamp", 0, 12.4, 1.8, COOL)
		lamp(room, "ceiling_light", -7, 15, 1.4, COOL)
		lamp(room, "ceiling_light", 7, 15, 1.4, COOL)
		lantern(room, -9.8, 3, 0)
	end,
}

levels.water = {
	function(room)
		lining(room, "paint", { 84, 100, 112 }, 0, 4, 0.06)
		put(room, "pallet", -8.8, 12, 60)
		put(room, "water_drums", -8.6, 12.2, 60, 0.62)
		put(room, "bottle_crates", 5.6, 19.2, 4)
		put(room, "oil_drum", 9.8, 19)
		put(room, "wood_crate", 9, 13, 80)
		stain(room, "oil", -5, 12, 7, 6, 40)
		stain(room, "dirt", 0, 10, 18, 16)
		lamp(room, "cord_lamp", -1, 15, 1.6, WARM)
		lantern(room, 9, 13, 3)
	end,
	function(room)
		painted(room, { 66, 96, 116 }, { 208, 210, 204 }, { 42, 62, 76 })
		put(room, "filter_columns", -10.9, 10, 90)
		put(room, "water_drums", -8, 18.6, 30)
		put(room, "bottle_crates", 9.8, 12.6, -86)
		put(room, "bottle_crates", 9.8, 8.8, -94)
		put(room, "metal_shelf", 2, 20.8)
		put(room, "sink", 8, 21)
		stain(room, "oil", -6, 11, 7, 5, 10)
		onWall(room, "leak", "hall", 9, DEEP - 0.12, 8, 5, 7)
		lamp(room, "ceiling_light", -4, 14, 1.5, COOL)
		lamp(room, "ceiling_light", 5, 14, 1.5, COOL)
		lantern(room, 9.4, 4.6, 0)
	end,
	function(room)
		floor(room, "tiles", { 150, 168, 176 })
		lining(room, "tiles", { 176, 200, 210 }, 0, 6, 0.1)
		lining(room, "paint", { 42, 62, 76 }, 6, 6.3, 0.12)
		lining(room, "plaster", { 218, 220, 214 }, 6.3, HIGH, 0.08)
		put(room, "filter_plant", -9.6, 12, 90)
		put(room, "filter_columns", 0, 20.9)
		put(room, "bottle_crates", 9.8, 12.8, -86)
		put(room, "bottle_crates", 9.8, 9, -94)
		put(room, "bottle_crates", 9.8, 5.2, -88)
		put(room, "water_drums", 9.6, 18.4, 10)
		lamp(room, "ceiling_light", -5, 13, 1.7, COOL)
		lamp(room, "ceiling_light", 4, 13, 1.7, COOL)
		lamp(room, "ceiling_light", 0, 6, 1.3, COOL)
		lantern(room, -9.6, 3, 0)
	end,
}

levels.server = {
	function(room)
		lining(room, "paint", { 78, 84, 92 }, 0, 4, 0.06)
		put(room, "rack_open", -9.6, 8, 90)
		put(room, "desk", 5.6, 18.6, 180)
		put(room, "office_chair", 5.2, 15.4, 200)
		put(room, "carton_pile", -4.4, 19.8, 20)
		put(room, "wood_crate", -9, 13.6, 86)
		stain(room, "dirt", 0, 10, 18, 16)
		lamp(room, "cord_lamp", 0, 15, 1.5, WARM)
		lantern(room, -9, 13.6, 3)
	end,
	function(room)
		painted(room, { 58, 66, 78 }, { 196, 198, 198 }, { 36, 42, 50 })
		floor(room, "floor", { 120, 126, 132 })
		put(room, "rack_pair", -10.3, 8.4, 90)
		put(room, "rack_open", -10.4, 13.4, 90)
		put(room, "signal_desk", 7.4, 19.8)
		put(room, "office_chair", 7.2, 16.6, 185)
		put(room, "air_unit", -11.2, 17.4, 90)
		put(room, "metal_shelf", -3, 20.8)
		put(room, "metal_shelf", 10.9, 9.6, -90)
		lamp(room, "ceiling_light", -4, 13, 1.3, COOL)
		lamp(room, "ceiling_light", 5, 13, 1.3, COOL)
		lantern(room, 9.8, 4, 0)
	end,
	function(room)
		lining(room, "ribbed", { 74, 82, 92 }, 0, HIGH, 0.1)
		lining(room, "paint", { 206, 150, 52 }, 8.6, 8.8, 0.14)
		floor(room, "steel", { 112, 118, 124 })
		put(room, "rack_row", -10.2, 11, 90)
		put(room, "rack_pair", -2, 20.2)
		put(room, "signal_desk", 9.6, 10.6, -90)
		put(room, "office_chair", 6.4, 10.4, -84)
		put(room, "air_unit", 7.6, 21.1)
		put(room, "air_unit", 10, 21.1)
		put(room, "fire_extinguisher", 11.86, 17.4, -90, 3.4)
		lamp(room, "ceiling_light", -4, 14, 1.2, COOL)
		lamp(room, "ceiling_light", 4, 14, 1.2, COOL)
		lamp(room, "ceiling_light", 0, 6, 1.1, COOL)
		lantern(room, -9.8, 3, 0)
	end,
}

Place.levels = levels

-- One room at a level, 0 for one nobody has cleared.
function Place.room(id: string, level: number): Part
	local room = { spot = Place.spot(id), part = part() }
	local dress = if level > 0 then levels[id][level] else abandoned
	assert(dress, `{id} has no level {level}`)(room)
	return room.part
end

-- What stands in the opening while the next level is being built.
function Place.site(id: string): Part
	local room = { spot = Place.spot(id), part = part() }
	put(room, "pallet", -8.4, 2.4, 5)
	put(room, "carton_pile", -8.4, 2.4, 20, 0.62)
	put(room, "cone", -4.8, 1.2, 10)
	put(room, "cone", 4.8, 1.2, 50)
	put(room, "wood_crate", 8.6, 2.4, 6)
	return room.part
end

-- The shelter itself -------------------------------------------------------------

local function walls(p: Part)
	local s = p.main
	-- Ground cut open all round, as high as the walls.
	local soil: Colour = { 92, 84, 72 }
	for _, run in
		{
			{ -96, -90, 150, -33 },
			{ -96, -33, -39, 33 },
			{ 39, -33, 150, -RANGE.z - 1 },
			{ 39, RANGE.z + 1, 150, 33 },
			{ RANGE.to + 1, -RANGE.z - 1, 150, RANGE.z + 1 },
		}
	do
		s:box("soil", soil, { run[1], -2, run[2] }, { run[3], HIGH, run[4] })
	end
	p.near:box("soil", soil, { -96, -2, 33 }, { 150, HIGH, 90 })
	s:box("soil", { 30, 28, 25 }, { -96, -4, 33 }, { 150, -2, 90 })
	-- Floors.
	s:box("concrete", FLOOR, { -38, -1, -32 }, { 38, 0, 32 })
	s:box("concrete", FLOOR, { 38, -1, -RANGE.z }, { RANGE.to, 0, RANGE.z })
	local skin: Sketch.Skin = { surface = "concrete", colour = RAW, thick = 1 }
	-- Outside walls.
	s:wall({ along = "x", from = -39, to = 39, at = -33, low = 0, high = HIGH, skins = { skin } })
	p.near:wall({ along = "x", from = -39, to = 39, at = 32, low = 0, high = HIGH, skins = { skin } })
	s:wall({ along = "z", from = -32, to = 32, at = -39, low = 0, high = HIGH, skins = { skin } })
	s:wall({
		along = "z",
		from = -32,
		to = 32,
		at = 38,
		low = 0,
		high = HIGH,
		skins = { skin },
		holes = { { from = -RANGE.z + 1, to = RANGE.z - 1, low = 0, high = DOOR.high } },
	})
	for _, z in { -RANGE.z - 1, RANGE.z } do
		s:wall({ along = "x", from = 39, to = RANGE.to, at = z, low = 0, high = HIGH, skins = { skin } })
	end
	s:wall({
		along = "z",
		from = -RANGE.z - 1,
		to = RANGE.z + 1,
		at = RANGE.to,
		low = 0,
		high = HIGH,
		skins = { skin },
	})
	-- Between the hall and the rooms, and between the rooms.
	local holes = {}
	for _, x in { -26, 0, 26 } do
		table.insert(holes, { from = x - DOOR.wide, to = x + DOOR.wide, low = 0, high = DOOR.high })
	end
	for _, z in { -FRONT, HALL.z } do
		s:wall({
			along = "x",
			from = -38,
			to = 38,
			at = z,
			low = 0,
			high = HIGH,
			skins = { skin },
			holes = holes,
		})
	end
	for _, x in { -14, 12 } do
		s:box("concrete", RAW, { x, 0, -32 }, { x + 2, HIGH, -FRONT })
		s:box("concrete", RAW, { x, 0, FRONT }, { x + 2, HIGH, 32 })
	end
end

-- Steel round an opening in the hall's long walls, with the room's sign.
local function portal(s: Sketch.Sketch, spot: Spot)
	local side = if spot.turned then 1 else -1
	local a, b = side * (HALL.z - 0.25), side * (FRONT + 0.25)
	local z0, z1 = math.min(a, b), math.max(a, b)
	local x0, x1 = spot.x - DOOR.wide, spot.x + DOOR.wide
	s:box("paint", STEEL, { x0 - 0.1, 0, z0 }, { x0 + 0.5, DOOR.high, z1 })
	s:box("paint", STEEL, { x1 - 0.5, 0, z0 }, { x1 + 0.1, DOOR.high, z1 })
	s:box("paint", STEEL, { x0 + 0.5, DOOR.high - 0.5, z0 }, { x1 - 0.5, DOOR.high, z1 })
	s:prop(`sign_{spot.id}`, spot.x, 10.6, side * (HALL.z - 0.02), if spot.turned then 180 else 0)
end

local function hall(p: Part, power: number)
	local s, z = p.main, HALL.z
	-- Paint along the walls and a worn yellow line to the way out.
	local segments = { { -38, -32.1 }, { -19.9, -6.1 }, { 6.1, 19.9 }, { 32.1, 38 } }
	for _, run in segments do
		for side = -1, 1, 2 do
			local a, b = side * z, side * (z - 0.08)
			s:box(
				"paint",
				{ 78, 92, 86 },
				{ run[1], 0, math.min(a, b) },
				{ run[2], 4.4, math.max(a, b) },
				{ solid = false }
			)
			s:box(
				"paint",
				{ 48, 58, 54 },
				{ run[1], 4.4, math.min(a, b) },
				{ run[2], 4.6, math.max(a, b) },
				{ solid = false }
			)
		end
	end
	for x = -34, 34, 8.5 do
		s:overlay("yellow", x, 0.03, 0, 8, 0.4, "up")
	end
	-- The way up is shut: people come and go from the lobby.
	s:prop("blast_door", -37.6, 0, 0, 90)
	s:prop("sign_way_out", -37.98, 11, 0, 90)
	s:prop("sign_range", 37.98, 10.6, 0, -90)
	-- North side: plans, then beds. South side: a corner to sit, then the stove.
	s:prop("plan_table", -13, 0, -z + 2.2)
	s:prop("wall_map", -13, 7, -z + 0.02)
	s:prop("stool", -15, 0, -z + 5.4, 30)
	s:prop("bunk_beds", 13, 0, -z + 1.9)
	s:prop("poster_shelter", 8, 7.2, -z + 0.1)
	s:prop("rug", -13, 0.02, z - 4.4, 3)
	s:prop("sofa", -13, 0, z - 2, 180)
	s:prop("poster_boil", -18.4, 6.6, z - 0.1, 180)
	s:prop("poster_coffee", -7.6, 6.6, z - 0.1, 180)
	s:prop("metal_shelf", 17, 0, z - 1.1, 180)
	s:prop("log_pile", 8.2, 0, z - 1.6, 90, 0.5)
	p.fire:prop("stove", 12, 0, z - 2, 180)
	p.fire:light(12, 3, z - 4, 20, 1, FIRE)
	p.fire:prop("lantern", -16.4, 3.32, -z + 2.6, 20)
	p.fire:light(-16.4, 5, -z + 3, 16, 0.8, FIRE)
	s:prop("wood_crate", -35.4, 0, 6.4, 90)
	s:prop("kit_stand", -35.4, 0, -6.6, 90)
	s:overlay("dirt", -28, 0.02, 1, 16, 14, "up")
	s:overlay("dirt", 6, 0.02, 1, 18, 13, "up", 80)
	-- Overhead: pipes to one side, cables to the other, lamps between.
	for x = -32, 34, 12 do
		p.lid:prop("ceiling_pipes", x, HIGH - 0.6, -6.6)
		p.lid:prop("cable_tray", x, HIGH - 0.6, 6.8)
	end
	for _, x in { -26, -13, 0, 13, 26 } do
		if power < 2 then
			p.lid:prop("cord_lamp", x, HIGH - 0.6, 0)
			s:light(x, HIGH - 4, 0, 24, 1.1, WARM)
		else
			p.lid:prop("ceiling_light", x, HIGH - 0.7, 0)
			s:light(x, HIGH - 1.6, 0, 26, 1.3, WARM, 160)
		end
	end
end

local function range(p: Part)
	local s = p.main
	s:prop("range_bench", 46, 0, -2.6, -90)
	s:prop("range_bench", 46, 0, 3.2, -90)
	for _, target in { { 68, -3 }, { 88, 2.6 }, { 112, -1 } } do
		s:prop("target_man", target[1], 0, target[2], -90)
	end
	s:prop("bullet_trap", RANGE.to - 2.4, 0, 0, -90, 0.74)
	s:prop("ammo_boxes", 41.6, 0, -4.4)
	s:box("paint", { 212, 164, 44 }, { 48.4, 0, -RANGE.z }, { 48.8, 0.03, RANGE.z }, { solid = false })
	for x = 58, 118, 20 do
		p.lid:prop("ceiling_light", x, HIGH, 0, 90)
		s:light(x, HIGH - 1, 0, 24, 1.2, COOL, 150)
	end
	p.lid:prop("ceiling_light", 44, HIGH, 0, 90)
	s:light(44, HIGH - 1, 0, 20, 1.2, WARM, 150)
end

-- Everything that isn't a room. Better lamps come with a better generator.
function Place.shell(power: number): Part
	local p = part()
	walls(p)
	for _, spot in Place.spots do
		portal(p.main, spot)
	end
	hall(p, power)
	range(p)
	p.lid:box("concrete", RAW, { -39, HIGH, -33 }, { RANGE.to + 1, HIGH + 1, 33 })
	for x = -32.5, 32.5, 13 do
		p.lid:box("concrete", EDGE, { x - 0.7, HIGH - 0.9, -HALL.z }, { x + 0.7, HIGH, HALL.z })
	end
	p.lid:box("plaster", PLAIN, { -38, HIGH - 0.02, -HALL.z }, { 38, HIGH, HALL.z }, { solid = false })
	return p
end

return Place
