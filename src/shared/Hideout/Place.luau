--!strict
-- The hideout as a place: an old shelter under Halvard. One big hall, open from
-- end to end, with the stations round it on floors of different heights, and a
-- shooting range behind its east wall. All plain data (see Map/Sketch), so the
-- game, the specs and the offline pictures show the same.
--
-- Studs: +X east, +Y up, +Z south, the hall's floor middle is the origin. The
-- way in is in the west; along the north wall are medical and workbench on a
-- platform, the server deck above them and the generator down on the floor. The
-- stash is in the south west, the water pit in the south east, and the middle
-- is where you live.
local Sketch = require("../Map/Sketch")

type Colour = Sketch.Colour

-- What a part of the hideout is made of. `lid` (ceilings) and `near` (the south
-- wall) are left out when looking in from above. The lights of `fire` burn
-- without power, all others need it.
export type Part = {
	main: Sketch.Sketch,
	lid: Sketch.Sketch,
	near: Sketch.Sketch,
	fire: Sketch.Sketch,
}

-- How high a low partition is at the back of a station and at its front.
type Side = { back: number, front: number }

export type Spot = {
	id: string,
	x: number, -- middle of its open front
	z: number,
	turn: number, -- 0 with its back to the north, 90 west, -90 east
	y: number, -- its floor
	left: Side?, -- nil where the shelter's own wall is
	right: Side?,
}

-- A piece of floor. With `to` it is a stair along `axis`, from `y` to `to`.
export type Floor = {
	x: { number },
	z: { number },
	y: number,
	to: number?,
	axis: ("x" | "z")?,
}

local Place = {}

Place.HIGH = 12 -- of a station
Place.TOP = 20 -- of the hall
Place.WIDE = 12 -- half of a station's width
Place.DEEP = 22
Place.HALL = { x = 48, north = -36, south = 30 } -- `x` is half of its length
Place.RANGE = { from = 49, to = 139, z = 6 }

local HIGH, TOP, WIDE, DEEP = Place.HIGH, Place.TOP, Place.WIDE, Place.DEEP
local HALL, RANGE = Place.HALL, Place.RANGE
local CUT = 17 -- walls end here when looking in from above
local FIN = 11 -- how deep the high part of a partition begins
local UP, DECK, PIT = 2.4, 4.8, -2.4

Place.spots = {
	{
		id = "medical",
		x = -36,
		z = -14,
		turn = 0,
		y = UP,
		right = { back = 8, front = 3.2 },
	},
	{
		id = "workbench",
		x = -12,
		z = -14,
		turn = 0,
		y = UP,
		left = { back = 8, front = 3.2 },
		right = { back = 9.4, front = 5.6 },
	},
	{
		id = "server",
		x = 12,
		z = -14,
		turn = 0,
		y = DECK,
		left = { back = 7, front = 3.2 },
		right = { back = 7, front = 3.2 },
	},
	{
		id = "generator",
		x = 36,
		z = -14,
		turn = 0,
		y = 0,
		left = { back = 11.8, front = 8 },
	},
	{ id = "stash", x = -26, z = 18, turn = 90, y = 0, right = { back = 8, front = 3.2 } },
	{ id = "water", x = 26, z = 18, turn = -90, y = PIT, left = { back = 9.4, front = 5.6 } },
} :: { Spot }

-- Later ones lie on top of earlier ones.
Place.floors = {
	{ x = { -48, 48 }, z = { -36, 30 }, y = 0 },
	{ x = { 48, RANGE.to }, z = { -RANGE.z, RANGE.z }, y = 0 },
	{ x = { -48, 0 }, z = { -36, -8 }, y = UP },
	{ x = { 0, 24 }, z = { -36, -8 }, y = DECK },
	{ x = { 26, 48 }, z = { 6, 30 }, y = PIT },
	{ x = { -28, -18 }, z = { -8, -3.6 }, y = UP, to = 0, axis = "z" },
	{ x = { -4.4, 0 }, z = { -12.8, -8 }, y = UP, to = DECK, axis = "x" },
	{ x = { 26, 30.4 }, z = { 14.5, 21.5 }, y = 0, to = PIT, axis = "x" },
} :: { Floor }

local RAW: Colour = { 172, 170, 162 }
local EDGE: Colour = { 118, 120, 116 }
local STEEL: Colour = { 92, 98, 98 }
local GOLD: Colour = { 196, 154, 74 }
local WARM: Colour, COOL: Colour = { 255, 214, 160 }, { 236, 242, 255 }
local SOFT: Colour = { 255, 236, 208 }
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

-- A point of a station in the hideout: `x` from its middle, to the right for
-- someone who looks in from the front, `deep` from its front.
function Place.at(spot: Spot, x: number, deep: number): (number, number)
	if spot.turn == 90 then
		return spot.x - deep, spot.z - x
	elseif spot.turn == -90 then
		return spot.x + deep, spot.z + x
	end
	return spot.x + x, spot.z - deep
end

-- Which station a point is in, or nil. `front` studs before it count too.
function Place.inside(x: number, z: number, front: number?): string?
	for _, spot in Place.spots do
		local dx, dz = x - spot.x, z - spot.z
		local side, deep = dx, -dz
		if spot.turn == 90 then
			side, deep = -dz, -dx
		elseif spot.turn == -90 then
			side, deep = dz, dx
		end
		if math.abs(side) < WIDE and deep > -(front or 0) and deep < DEEP then
			return spot.id
		end
	end
	return nil
end

-- How high the floor is.
function Place.floor(x: number, z: number): number
	for i = #Place.floors, 1, -1 do
		local floor = Place.floors[i]
		if x >= floor.x[1] and x <= floor.x[2] and z >= floor.z[1] and z <= floor.z[2] then
			if floor.to and floor.axis then
				local from, to = floor.x, x
				if floor.axis == "z" then
					from, to = floor.z, z
				end
				return floor.y + (floor.to - floor.y) * (to - from[1]) / (from[2] - from[1])
			end
			return floor.y
		end
	end
	return 0
end

-- How far the whole shelter has come, from the levels of all stations: 0 as it
-- was found, 1 cleaned up and lit, 2 finished.
function Place.stage(levels: { [string]: number }): number
	local sum = 0
	for _, spot in Place.spots do
		sum += (levels[spot.id] or 0) - (if spot.id == "stash" then 1 else 0)
	end
	return if sum >= 12 then 2 elseif sum >= 4 then 1 else 0
end

-- Writing a station ---------------------------------------------------------

-- Every station is written as if its back were to the north. Things face its
-- front when their turn is 0.
type Room = { spot: Spot, part: Part }

local WAYS: { [number]: Sketch.Facing } = { [0] = "south", [90] = "east", [180] = "north", [-90] = "west" }
local WALLS: { [string]: number } = { hall = 0, right = 90, left = -90 } -- the back wall, on the left and on the right one

-- What hangs on the south wall goes when that wall goes.
local function layer(room: Room, z: number): Sketch.Sketch
	return if z > HALL.south - 0.3 then room.part.near else room.part.main
end

local function put(room: Room, id: string, x: number, deep: number, turn: number?, y: number?, scale: number?)
	local spot = room.spot
	local px, pz = Place.at(spot, x, deep)
	layer(room, pz):prop(id, px, spot.y + (y or 0), pz, (turn or 0) + spot.turn, scale)
end

-- From the ceiling, so it is gone when looking in from above.
local function hang(room: Room, id: string, x: number, deep: number, turn: number?)
	local spot = room.spot
	local px, pz = Place.at(spot, x, deep)
	room.part.lid:prop(id, px, spot.y + HIGH, pz, (turn or 0) + spot.turn)
end

local function slab(
	room: Room,
	surface: string,
	colour: Colour,
	from: { number }, -- x, y, deep
	to: { number },
	solid: boolean?
)
	local y = room.spot.y
	local ax, az = Place.at(room.spot, from[1], from[3])
	local bx, bz = Place.at(room.spot, to[1], to[3])
	layer(room, math.min(az, bz)):box(
		surface,
		colour,
		{ math.min(ax, bx), y + from[2], math.min(az, bz) },
		{ math.max(ax, bx), y + to[2], math.max(az, bz) },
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
	room.part.main:overlay(
		id,
		px,
		room.spot.y + 0.1,
		pz,
		wide,
		long,
		"up",
		(turn or 0) + math.abs(room.spot.turn)
	)
end

-- A picture on a wall: "hall" is the back wall, "right" faces right.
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
	local spot = room.spot
	local px, pz = Place.at(spot, x, deep)
	local way = (WALLS[wall] + spot.turn + 180) % 360 - 180
	layer(room, pz):overlay(id, px, spot.y + y, pz, w, h, WAYS[if way == -180 then 180 else way])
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
	local cone = if id == "ceiling_light" then 150 else nil
	room.part.main:light(px, room.spot.y + HIGH - low, pz, 26, bright, colour, cone)
end

local function lantern(room: Room, x: number, deep: number, y: number)
	local px, pz = Place.at(room.spot, x, deep)
	room.part.fire:prop("lantern", px, room.spot.y + y, pz, x * 40)
	room.part.fire:light(px, room.spot.y + y + 1.6, pz, 15, 0.7, FIRE)
end

-- Paint or panels on the back wall and the sides, as high as those go.
local function lining(room: Room, surface: string, colour: Colour, low: number, high: number, thick: number)
	slab(room, surface, colour, { -WIDE, low, DEEP - thick }, { WIDE, high, DEEP })
	for way, side in { [-1] = room.spot.left or false, [1] = room.spot.right or false } :: any do
		local face = if side then WIDE - 0.4 else WIDE
		local a, b = way * face, way * (face - thick)
		local x0, x1 = math.min(a, b), math.max(a, b)
		local tall = if side then math.min(high, side.back - 0.2) else high
		if tall > low then
			slab(room, surface, colour, { x0, low, FIN }, { x1, tall, DEEP - thick })
		end
		local short = if side then math.min(high, side.front - 0.2) else high
		if short > low then
			slab(room, surface, colour, { x0, low, if side then 2 else 0 }, { x1, short, FIN })
		end
	end
end

local function floor(room: Room, surface: string, colour: Colour)
	slab(room, surface, colour, { -WIDE + 0.4, -0.1, 0 }, { WIDE - 0.4, 0.06, DEEP })
end

-- Two-tone walls with a line between them.
local function painted(room: Room, below: Colour, above: Colour, line: Colour)
	lining(room, "paint", below, 0, 4.4, 0.08)
	lining(room, "paint", line, 4.4, 4.6, 0.1)
	lining(room, "plaster", above, 4.6, HIGH, 0.08)
end

-- Nobody has touched it since the shelter closed.
local function abandoned(room: Room)
	local flip = if room.spot.id == "workbench" or room.spot.id == "water" then -1 else 1
	local seed = room.spot.x
	put(room, "junk_heap", -5 * flip, 15, seed)
	put(room, "junk_heap", 6.5 * flip, 9, 130 + seed, 0, 0.8)
	put(room, "rubble", 1 * flip, 19, 40)
	put(room, "carton_pile", 8.5 * flip, 18.6, 200)
	put(room, "oil_drum", -9.4 * flip, 6, 20)
	stain(room, "dirt", 0, 11, 20, 18)
	stain(room, "dirt", 4 * flip, 6, 12, 9, 70)
	stain(room, "oil", -3 * flip, 8, 7, 6, 20)
	onWall(room, "leak", "hall", 3 * flip, DEEP - 0.03, 8, 8, 7.6)
	onWall(room, "crack0", "hall", -6 * flip, DEEP - 0.03, 6.4, 8, 8)
	if room.spot.left == nil then
		onWall(room, "leak", "right", -WIDE + 0.03, 12, 8.4, 9, 7)
	end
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
		put(room, "first_aid_box", -2.6, 21.88, 0, 6)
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

-- One station at a level, 0 for one nobody has cleared.
function Place.room(id: string, level: number): Part
	local room = { spot = Place.spot(id), part = part() }
	local dress = if level > 0 then levels[id][level] else abandoned
	assert(dress, `{id} has no level {level}`)(room)
	return room.part
end

-- What stands before a station while its next level is being built.
function Place.site(id: string): Part
	local room = { spot = Place.spot(id), part = part() }
	put(room, "pallet", -8.4, 2.6, 5)
	put(room, "carton_pile", -8.4, 2.6, 20, 0.62)
	put(room, "cone", -5, 1.2, 10)
	put(room, "cone", 5, 1.2, 50)
	put(room, "wood_crate", 8.4, 2.6, 6)
	return room.part
end

-- The shelter itself -------------------------------------------------------------

-- What the shared space looks like at each stage.
local FLOORS: { [number]: Colour } = { [0] = { 128, 124, 114 }, { 146, 144, 136 }, { 176, 174, 166 } }
local WALLS_RAW: { [number]: Colour } = { [0] = { 138, 134, 124 }, { 172, 170, 162 }, { 206, 208, 202 } }

local function shape(p: Part, stage: number)
	local s = p.main
	local ground, raw = FLOORS[stage], WALLS_RAW[stage]
	-- Ground cut open all round, as high as the walls.
	local soil: Colour = { 92, 84, 72 }
	for _, run in
		{
			{ -110, -100, 170, HALL.north - 1 },
			{ -110, HALL.north - 1, -HALL.x - 1, HALL.south + 1 },
			{ HALL.x + 1, HALL.north - 1, 170, -RANGE.z - 1 },
			{ HALL.x + 1, RANGE.z + 1, 170, HALL.south + 1 },
			{ RANGE.to + 1, -RANGE.z - 1, 170, RANGE.z + 1 },
		}
	do
		s:box("soil", soil, { run[1], -4, run[2] }, { run[3], CUT, run[4] })
	end
	s:box("soil", { 30, 28, 25 }, { -110, -8, HALL.south + 1 }, { 170, -5, 110 })
	p.near:box("soil", soil, { -110, -5, HALL.south + 1 }, { 170, CUT, 100 })
	-- Floors. The platform and the deck are solid down to the ground.
	s:box("concrete", ground, { -48, -4, -8 }, { 48, 0, 6 })
	s:box("concrete", ground, { 24, -4, -36 }, { 48, 0, -8 })
	s:box("concrete", ground, { -48, -4, 6 }, { 26, 0, 30 })
	s:box("concrete", ground, { 26, -4, 6 }, { 48, PIT, 30 })
	s:box("concrete", raw, { -48, -4, -36 }, { 0, UP, -8 })
	s:box("concrete", raw, { 0, -4, -36 }, { 24, DECK, -8 })
	s:box("concrete", FLOORS[1], { 48, -1, -RANGE.z }, { RANGE.to, 0, RANGE.z })
	-- Stairs: walking follows Place.floors, so the steps themselves stop nobody.
	for _, stair in Place.floors do
		local to, axis = stair.to, stair.axis
		if to == nil or axis == nil then
			continue
		end
		local steps = 4
		local across = if axis == "x" then stair.x else stair.z
		local run = (across[2] - across[1]) / steps
		local low = math.min(stair.y, to)
		for i = 1, steps - 1 do
			local k = if to > stair.y then i else i - 1
			local a, b = across[1] + k * run, across[1] + (k + 1) * run
			local y = low + math.abs(to - stair.y) * (if to > stair.y then i else steps - i) / steps
			local from, till = { a, low - 0.5, stair.z[1] }, { b, y, stair.z[2] }
			if axis == "z" then
				from, till = { stair.x[1], low - 0.5, a }, { stair.x[2], y, b }
			end
			s:box("concrete", raw, from, till, { solid = false })
		end
	end
	-- Outside walls, the upper end only when standing inside.
	local skin: Sketch.Skin = { surface = "concrete", colour = raw, thick = 1 }
	for _, half in { { s, -4, CUT }, { p.lid, CUT, TOP } } :: { any } do
		local sketch, low, high = half[1], half[2], half[3]
		local front = if low < 0 then p.near else p.lid
		local wide, north, south = HALL.x, HALL.north, HALL.south
		sketch:wall({
			along = "x",
			from = -wide - 1,
			to = wide + 1,
			at = north - 1,
			low = low,
			high = high,
			skins = { skin },
		})
		front:wall({
			along = "x",
			from = -wide - 1,
			to = wide + 1,
			at = south,
			low = low,
			high = high,
			skins = { skin },
		})
		sketch:wall({
			along = "z",
			from = north,
			to = south,
			at = -wide - 1,
			low = low,
			high = high,
			skins = { skin },
		})
		sketch:wall({
			along = "z",
			from = north,
			to = south,
			at = wide,
			low = low,
			high = high,
			skins = { skin },
			holes = if low < 0 then { { from = -5, to = 5, low = 0, high = 9.4 } } else nil,
		})
	end
	-- Low partitions between the stations, higher at the back.
	local function fin(along: string, at: number, from: number, till: number, low: number, high: number)
		if along == "z" then
			s:box("concrete", raw, { at - 0.4, low, from }, { at + 0.4, high, till })
			s:box(
				"paint",
				if stage > 1 then GOLD else EDGE,
				{ at - 0.5, high, from },
				{ at + 0.5, high + 0.15, till },
				{ solid = false }
			)
		else
			s:box("concrete", raw, { from, low, at - 0.4 }, { till, high, at + 0.4 })
			s:box(
				"paint",
				if stage > 1 then GOLD else EDGE,
				{ from, high, at - 0.5 },
				{ till, high + 0.15, at + 0.5 },
				{ solid = false }
			)
		end
	end
	for _, each in
		{ { -24, UP, UP + 8, UP + 3.2 }, { 0, UP, DECK + 7, DECK + 3.2 }, { 24, 0, DECK + 7, DECK + 3.2 } }
	do
		fin("z", each[1], -36, -25, each[2], each[3])
		fin("z", each[1], -25, -16, each[2], each[4])
	end
	fin("x", 6, -48, -37, 0, 8)
	fin("x", 6, -37, -28, 0, 3.2)
	fin("x", 6, 37, 48, PIT, 7)
	fin("x", 6, 28, 37, PIT, 3.2)
	-- Pillars, cut off when looking in from above.
	for _, at in
		{
			{ -24, -14, UP },
			{ 0, -14, UP },
			{ 24, -14, 0 },
			{ -26, 6, 0 },
			{ 26, 6, PIT },
			{ -11, 9, 0 },
			{ 13, 9, 0 },
		}
	do
		local x, z = at[1], at[2]
		s:box("concrete", raw, { x - 0.9, at[3], z - 0.9 }, { x + 0.9, 9, z + 0.9 })
		p.lid:box("concrete", raw, { x - 0.9, 9, z - 0.9 }, { x + 0.9, TOP, z + 0.9 })
		if stage > 0 then
			local low = math.max(at[3], if x == 0 then DECK elseif x == 26 then 0 else at[3])
			s:box(
				"paint",
				if stage > 1 then GOLD else { 96, 104, 92 },
				{ x - 1, low, z - 1 },
				{ x + 1, low + 3, z + 1 },
				{ solid = false }
			)
		end
	end
end

-- A steel rail along the edge of a higher floor.
local function rail(
	s: Sketch.Sketch,
	stage: number,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	y: number
)
	local surface = if stage == 0 then "rust" else "paint"
	local colour: Colour = if stage == 0 then { 120, 84, 60 } elseif stage == 1 then STEEL else GOLD
	local long = math.max(x1 - x0, z1 - z0)
	local alongX = x1 - x0 > z1 - z0
	for _, high in { 1.7, 3.2 } do
		s:box(
			surface,
			colour,
			{ x0 - 0.1, y + high - 0.2, z0 - 0.1 },
			{ x1 + 0.1, y + high, z1 + 0.1 },
			{ solid = high > 3 }
		)
	end
	local posts = math.max(1, math.ceil(long / 5))
	for i = 0, posts do
		local x = x0 + (if alongX then (x1 - x0) * i / posts else 0)
		local z = z0 + (if alongX then 0 else (z1 - z0) * i / posts)
		s:box(surface, colour, { x - 0.12, y, z - 0.12 }, { x + 0.12, y + 3.2, z + 0.12 })
	end
end

local function rails(s: Sketch.Sketch, stage: number)
	rail(s, stage, -47.8, -8.3, -28.2, -8.3, UP)
	rail(s, stage, -17.8, -8.3, -0.2, -8.3, UP)
	rail(s, stage, 0.2, -8.3, 23.7, -8.3, DECK)
	rail(s, stage, 23.7, -15.6, 23.7, -8.3, DECK)
	rail(s, stage, 25.7, 7.4, 25.7, 14.3, 0)
	rail(s, stage, 25.7, 21.7, 25.7, 29.8, 0)
end

-- Ceilings: low over the stations, high over the middle, and what hangs there.
local function above(p: Part, stage: number)
	local s, raw = p.lid, WALLS_RAW[stage]
	s:box("concrete", raw, { -49, TOP, -37 }, { 49, TOP + 1, 31 })
	s:box("concrete", RAW, { 49, HIGH, -RANGE.z - 1 }, { RANGE.to + 1, HIGH + 1, RANGE.z + 1 })
	for _, spot in Place.spots do
		local ax, az = Place.at(spot, -WIDE, 0)
		local bx, bz = Place.at(spot, WIDE, DEEP)
		local low = spot.y + HIGH
		local x0, x1 = math.min(ax, bx), math.max(ax, bx)
		local z0, z1 = math.min(az, bz), math.max(az, bz)
		s:box("concrete", raw, { x0, low, z0 }, { x1, TOP, z1 })
		-- Its name over the front.
		local x, z = Place.at(spot, 0, -0.05)
		s:prop(`sign_{spot.id}`, x, low + (if spot.y == DECK then 0.4 else 1.3), z, spot.turn, 1.6)
		if stage > 1 then
			local gx, gz = Place.at(spot, -WIDE, 0)
			local hx, hz = Place.at(spot, WIDE, -0.12)
			s:box(
				"paint",
				GOLD,
				{ math.min(gx, hx), low, math.min(gz, hz) },
				{ math.max(gx, hx), low + 0.3, math.max(gz, hz) },
				{ solid = false }
			)
		end
	end
	for x = -39, 39, 13 do
		s:box("concrete", EDGE, { x - 0.8, TOP - 1.4, -14 }, { x + 0.8, TOP, 30 })
	end
	for x = -42, 42, 12 do
		s:prop("ceiling_pipes", x, TOP - 1.4, -10)
		s:prop("cable_tray", x, TOP - 1.4, 3)
	end
	for x = -32, 34, 12 do
		s:prop("vent_duct", x, TOP - 1.4, 21)
	end
end

-- Paint on the shared walls, `high` studs up from the floor.
local function coat(p: Part, surface: string, colour: Colour, low: number, high: number, thick: number)
	local s = p.main
	local look: { solid: boolean?, clear: number?, turn: { number }? } = { solid = false }
	for _, x in { -48, 48 - thick } do
		for _, run in if x < 0 then { { -8, 5.6 } } else { { -14, -5 } } do
			s:box(surface, colour, { x, low, run[1] }, { x + thick, high, run[2] }, look)
		end
	end
	p.near:box(surface, colour, { -26, low, 30 - thick }, { 26, high, 30 }, look)
	-- The front of the platform and of the deck.
	if low < UP then
		s:box(surface, colour, { -48, low, -8 }, { -28, math.min(high, UP), -8 + thick }, look)
		s:box(surface, colour, { -18, low, -8 }, { 0, math.min(high, UP), -8 + thick }, look)
	end
	if low < DECK then
		s:box(surface, colour, { 0, low, -8 }, { 24, math.min(high, DECK), -8 + thick }, look)
		s:box(surface, colour, { 24, low, -14 }, { 24 + thick, math.min(high, DECK), -8 }, look)
	end
end

-- Dirt that sweeping takes away.
local function filth(p: Part)
	local s = p.main
	for i, at in
		{ { -36, 2 }, { -16, 6 }, { 6, 4 }, { 30, 1 }, { -14, 20 }, { 4, 21 }, { 17, 13 }, { 36, -9 } }
	do
		s:overlay("dirt", at[1], 0.03, at[2], 20, 17, "up", i * 47)
	end
	s:overlay("oil", 8, 0.04, 14, 11, 9, "up", 30)
	s:overlay("oil", -20, 0.04, 12, 8, 7, "up", 110)
	s:overlay("dirt", -14, UP + 0.03, -11, 18, 5, "up")
	for _, x in { -40, -8, 14 } do
		s:overlay("leak", x, if x > 0 then 2.4 else 1.2, -7.96, 7, if x > 0 then 4.6 else 2.2, "south")
	end
	s:overlay("leak", -47.96, 13, 0, 9, 7, "east")
	s:overlay("leak", 47.96, 13, -8, 6, 8, "west")
end

local function living(p: Part, stage: number)
	local s, fire = p.main, p.fire
	s:prop("blast_door", -47.6, 0, 0, 90)
	p.lid:prop("sign_way_out", -47.95, 11.4, 0, 90)
	p.lid:prop("sign_range", 47.95, 10.6, 0, -90)
	-- One lamp by the door has its own battery.
	fire:prop("wall_lamp", -47.9, 9.4, 5, 90)
	fire:light(-45, 9, 5, 34, 0.7, { 196, 214, 236 })
	if stage == 0 then
		filth(p)
		-- A camp between what others left behind.
		s:prop("field_cot", -14, 0, 17, 68)
		s:prop("wood_crate", -8.4, 0, 16, 14)
		fire:prop("lantern", -8.4, 2.82, 16, 20)
		fire:light(-8.4, 4.6, 16, 22, 1, FIRE)
		s:prop("carton_pile", -18, 0, 22, 24)
		s:prop("junk_heap", 6, 0, 4, 30)
		s:prop("junk_heap", 17, 0, 22, 160, 1.1)
		s:prop("rubble", 1, 0, 25, 80)
		s:prop("rubble", 36, 0, -3, 200)
		s:prop("rubble", -33, 0, 2, 20)
		s:prop("oil_drum", 20.6, 0, 3, 40)
		s:prop("oil_drum", 22.4, 0, 5, 90)
		s:prop("tyre_stack", 4, 0, 27.8, 0)
		s:prop("plank_loose", -4, 0, 0, 70)
		s:prop("cable_reel", 30, 0, -10.6, 30, 0.7)
		for _, at in { { -14, 6 }, { 12, 17 } } do
			p.lid:prop("ceiling_light_dead", at[1], TOP - 1.4, at[2], 90)
		end
		return
	end
	-- Lived in: the stove, somewhere to sit, plans, beds.
	fire:prop("stove", 2, 0, 9, 180)
	fire:light(2, 3.4, 12, 24, 1.1, FIRE)
	s:prop("log_pile", 5.4, 0, 7, 20, 0.5)
	s:prop("rug", 0, 0.02, 15.4, 3, 1.5)
	s:prop("sofa", 0, 0, 21, 180)
	s:prop("plan_table", 14, 0, -6)
	fire:prop("lantern", 10.8, 3.32, -5.6, 20)
	fire:light(11, 5.4, -4.6, 15, 0.7, FIRE)
	s:prop("wall_map", 21, 2.5, -7.94, 0, 0.64)
	s:prop("stool", 13, 0, -2.6, 30)
	s:prop("kit_stand", -45.6, 0, -5.4, 90)
	s:prop("bunk_beds", -18.6, 0, 27.8, 180)
	s:prop("wood_crate", -12.4, 0, 28.2, 4)
	s:prop("metal_shelf", 20, 0, 28.8, 180)
	p.near:prop("poster_shelter", -10, 7, 29.9, 180)
	if stage == 1 then
		s:prop("ammo_boxes", 34, 0, 4, 180)
		s:prop("oil_drum", 22, 0, 26.6, 40)
		s:prop("carton_pile", 13, 0, 28.6, 190)
		s:prop("pallet", 4.4, 0, -5.4, 4)
		s:prop("wood_crate", 4.4, 0.62, -5.4, 14)
		s:overlay("dirt", -30, 0.03, 0, 18, 14, "up", 20)
		s:overlay("dirt", 14, 0.03, 4, 18, 13, "up", 80)
		for _, at in { { -34, 0 }, { -13, 4 }, { 13, 4 }, { 34, 0 }, { -13, 20 }, { 13, 20 } } do
			p.lid:prop("cord_lamp", at[1], TOP - 1.4, at[2])
			s:light(at[1], TOP - 5, at[2], 30, 0.75, WARM)
		end
		return
	end
	s:prop("bunk_beds", -9, 0, 27.8, 180)
	s:prop("sofa", -7.8, 0, 15, 90)
	s:prop("wood_crate", 0, 0.05, 15.4, 0, 0.62)
	s:prop("coffee_corner", 4, 0, 28.6, 180)
	s:prop("kitchen_counter", 13.4, 0, 28.4, 180)
	s:prop("canteen_table", 13.6, 0, 19.6, 4)
	s:prop("coat_rack", -42, 0, 4.7, 180)
	s:prop("locker_row", 5, 0, -6.6)
	s:prop("gun_crate", 42, 0, 4.4, 180)
	s:prop("ammo_boxes", 36, 0, 4.3, 180)
	s:prop("wall_clock", -11, 7, 10)
	p.near:prop("poster_coffee", 1, 7, 29.9, 180)
	for _, x in { -36, -13, 13, 36 } do
		for _, z in { 0, 20 } do
			if math.abs(x) < 30 or z < 10 then
				p.lid:prop("bay_lamp", x, TOP - 1.4, z)
				s:light(x, TOP - 4, z, 36, 2.2, SOFT, 150)
			end
		end
	end
	p.lid:prop("bay_lamp", 0, TOP - 1.4, 11)
	s:light(0, TOP - 4, 11, 36, 2, SOFT, 150)
end

local function range(p: Part)
	local s, x0 = p.main, RANGE.from
	local skin: Sketch.Skin = { surface = "concrete", colour = RAW, thick = 1 }
	for _, z in { -RANGE.z - 1, RANGE.z } do
		s:wall({ along = "x", from = x0, to = RANGE.to, at = z, low = 0, high = HIGH, skins = { skin } })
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
	s:prop("range_bench", x0 + 7, 0, -2.6, -90)
	s:prop("range_bench", x0 + 7, 0, 3.2, -90)
	for _, target in { { 29, -3 }, { 49, 2.6 }, { 73, -1 } } do
		s:prop("target_man", x0 + target[1], 0, target[2], -90)
	end
	s:prop("bullet_trap", RANGE.to - 2.4, 0, 0, -90, 0.74)
	s:prop("ammo_boxes", x0 + 2.6, 0, -4.4)
	s:box(
		"paint",
		{ 212, 164, 44 },
		{ x0 + 9.4, 0, -RANGE.z },
		{ x0 + 9.8, 0.03, RANGE.z },
		{ solid = false }
	)
	for x = x0 + 19, RANGE.to - 11, 20 do
		p.lid:prop("ceiling_light", x, HIGH, 0, 90)
		s:light(x, HIGH - 1, 0, 24, 1.2, COOL, 150)
	end
	p.lid:prop("ceiling_light", x0 + 5, HIGH, 0, 90)
	s:light(x0 + 5, HIGH - 1, 0, 20, 1.2, WARM, 150)
end

-- Everything that isn't a station. It gets better with all of them together,
-- see Place.stage.
function Place.shell(stage: number): Part
	local p = part()
	shape(p, stage)
	rails(p.main, stage)
	above(p, stage)
	if stage == 1 then
		coat(p, "paint", { 78, 92, 86 }, 0, 4.4, 0.06)
		coat(p, "paint", { 48, 58, 54 }, 4.4, 4.6, 0.08)
	elseif stage == 2 then
		coat(p, "paint", { 52, 66, 66 }, 0, 4.4, 0.06)
		coat(p, "paint", GOLD, 4.4, 4.6, 0.08)
		coat(p, "plaster", { 214, 210, 196 }, 4.6, 16, 0.06)
		-- A coated floor with ways marked on it.
		p.main:box("paint", { 88, 98, 94 }, { -26, -0.1, -3.1 }, { 26, 0.03, 30 }, { solid = false })
		for _, line in
			{
				{ -46, -3.4, 47, -3.1 },
				{ -46, 3.4, -26, 3.7 },
				{ 26, 3.4, 47, 3.7 },
			}
		do
			p.main:box("paint", GOLD, { line[1], 0, line[2] }, { line[3], 0.05, line[4] }, { solid = false })
		end
	end
	living(p, stage)
	range(p)
	return p
end

return Place
