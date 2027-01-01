--!strict
-- Words for writing a station of the hideout down. Every station is written as
-- if its back were to the north: `x` from its middle, to the right for someone
-- who looks in, `deep` from its front. Things face the front when their turn is 0.
local Sketch = require("../Map/Sketch")
local Spots = require("./Spots")

export type Colour = Sketch.Colour
type Spot = Spots.Spot

-- What a part of the hideout is made of. `lid` (ceilings) and `near` (the south
-- wall) are left out when looking in from above. The lights of `fire` burn
-- without power, all others need it.
export type Part = {
	main: Sketch.Sketch,
	lid: Sketch.Sketch,
	near: Sketch.Sketch,
	fire: Sketch.Sketch,
}

export type Room = { spot: Spot, part: Part, worn: { [number]: boolean }? } -- `worn`: gear stands with something on

local HIGH, WIDE, DEEP, HALL = Spots.HIGH, Spots.WIDE, Spots.DEEP, Spots.HALL
local FIN = 11 -- how deep the high part of a partition begins

local Draw = {}

Draw.RAW = { 172, 170, 162 } :: Colour
Draw.EDGE = { 118, 120, 116 } :: Colour
Draw.STEEL = { 92, 98, 98 } :: Colour
Draw.GOLD = { 196, 154, 74 } :: Colour
Draw.WARM = { 255, 214, 160 } :: Colour
Draw.COOL = { 236, 242, 255 } :: Colour
Draw.SOFT = { 255, 236, 208 } :: Colour
Draw.FIRE = { 255, 160, 84 } :: Colour

function Draw.part(): Part
	return {
		main = Sketch.new(0, 0, 0),
		lid = Sketch.new(0, 0, 0),
		near = Sketch.new(0, 0, 0),
		fire = Sketch.new(0, 0, 0),
	}
end

local WAYS: { [number]: Sketch.Facing } = { [0] = "south", [90] = "east", [180] = "north", [-90] = "west" }
local WALLS: { [string]: number } = { hall = 0, right = 90, left = -90 } -- the back wall, on the left and on the right one

-- What hangs on the south wall goes when that wall goes.
function Draw.layer(room: Room, z: number): Sketch.Sketch
	return if z > HALL.south - 0.3 then room.part.near else room.part.main
end

function Draw.put(room: Room, id: string, x: number, deep: number, turn: number?, y: number?, scale: number?)
	local spot = room.spot
	local px, pz = Spots.at(spot, x, deep)
	Draw.layer(room, pz):prop(id, px, spot.y + (y or 0), pz, (turn or 0) + spot.turn, scale)
end

-- From the ceiling, so it is gone when looking in from above.
function Draw.hang(room: Room, id: string, x: number, deep: number, turn: number?)
	local spot = room.spot
	local px, pz = Spots.at(spot, x, deep)
	room.part.lid:prop(id, px, spot.y + HIGH, pz, (turn or 0) + spot.turn)
end

function Draw.slab(
	room: Room,
	surface: string,
	colour: Colour,
	from: { number }, -- x, y, deep
	to: { number },
	solid: boolean?
): Sketch.Piece
	local y = room.spot.y
	local ax, az = Spots.at(room.spot, from[1], from[3])
	local bx, bz = Spots.at(room.spot, to[1], to[3])
	return Draw.layer(room, math.min(az, bz)):box(
		surface,
		colour,
		{ math.min(ax, bx), y + from[2], math.min(az, bz) },
		{ math.max(ax, bx), y + to[2], math.max(az, bz) },
		{ solid = solid == true }
	)
end

function Draw.stain(
	room: Room,
	id: string,
	x: number,
	deep: number,
	wide: number,
	long: number,
	turn: number?
)
	local px, pz = Spots.at(room.spot, x, deep)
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
function Draw.onWall(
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
	local px, pz = Spots.at(spot, x, deep)
	local way = (WALLS[wall] + spot.turn + 180) % 360 - 180
	Draw.layer(room, pz):overlay(id, px, spot.y + y, pz, w, h, WAYS[if way == -180 then 180 else way])
end

-- A lamp on the ceiling and its light.
function Draw.lamp(
	room: Room,
	id: string,
	x: number,
	deep: number,
	bright: number,
	colour: Colour,
	turn: number?
)
	Draw.hang(room, id, x, deep, turn)
	local px, pz = Spots.at(room.spot, x, deep)
	local low = if id == "cord_lamp" then 3.4 elseif id == "theatre_lamp" then 4.4 else 0.9
	local cone = if id == "ceiling_light" then 150 else nil
	room.part.main:light(px, room.spot.y + HIGH - low, pz, 26, bright, colour, cone)
end

function Draw.lantern(room: Room, x: number, deep: number, y: number)
	local px, pz = Spots.at(room.spot, x, deep)
	room.part.fire:prop("lantern", px, room.spot.y + y, pz, x * 40)
	room.part.fire:light(px, room.spot.y + y + 1.6, pz, 15, 0.7, Draw.FIRE)
end

-- Paint or panels on the back wall and the sides, as high as those go.
function Draw.lining(room: Room, surface: string, colour: Colour, low: number, high: number, thick: number)
	Draw.slab(room, surface, colour, { -WIDE, low, DEEP - thick }, { WIDE, high, DEEP })
	for way, side in { [-1] = room.spot.left or false, [1] = room.spot.right or false } :: any do
		local face = if side then WIDE - 0.4 else WIDE
		local a, b = way * face, way * (face - thick)
		local x0, x1 = math.min(a, b), math.max(a, b)
		local tall = if side then math.min(high, side.back - 0.2) else high
		if tall > low then
			Draw.slab(room, surface, colour, { x0, low, FIN }, { x1, tall, DEEP - thick })
		end
		local short = if side then math.min(high, side.front - 0.2) else high
		if short > low then
			Draw.slab(room, surface, colour, { x0, low, if side then 2 else 0 }, { x1, short, FIN })
		end
	end
end

function Draw.floor(room: Room, surface: string, colour: Colour)
	Draw.slab(room, surface, colour, { -WIDE + 0.4, -0.1, 0 }, { WIDE - 0.4, 0.06, DEEP })
end

-- Two-tone walls with a line between them.
function Draw.painted(room: Room, below: Colour, above: Colour, line: Colour)
	Draw.lining(room, "paint", below, 0, 4.4, 0.08)
	Draw.lining(room, "paint", line, 4.4, 4.6, 0.1)
	Draw.lining(room, "plaster", above, 4.6, HIGH, 0.08)
end

local CHALK: Colour = { 214, 212, 200 }

-- Somebody has drawn on the floor where the thing is to stand.
function Draw.plan(room: Room, x: number, deep: number, wide: number, long: number)
	local x0, x1, d0, d1 = x - wide / 2, x + wide / 2, deep - long / 2, deep + long / 2
	local thin = 0.14
	for _, line in
		{
			{ x0, d0, x1, d0 + thin },
			{ x0, d1 - thin, x1, d1 },
			{ x0, d0, x0 + thin, d1 },
			{ x1 - thin, d0, x1, d1 },
			-- And a cross in its middle.
			{ x - 0.8, deep - thin / 2, x + 0.8, deep + thin / 2 },
			{ x - thin / 2, deep - 0.8, x + thin / 2, deep + 0.8 },
		}
	do
		Draw.slab(room, "paint", CHALK, { line[1], 0.02, line[2] }, { line[3], 0.05, line[4] })
	end
end

-- Nobody has touched it since the shelter closed. What fell down lies along the
-- walls, so the free floor and the plan on it say what is missing here.
function Draw.abandoned(room: Room)
	local flip = if room.spot.id == "workbench" or room.spot.id == "water" then -1 else 1
	local seed = room.spot.x
	Draw.put(room, "junk_heap", -7.4 * flip, 18, seed, 0, 1.25)
	Draw.put(room, "oil_drum", -9.8 * flip, 13.4, 20)
	Draw.put(room, "wood_crate", 6.6 * flip, 19.6, 8)
	Draw.lantern(room, 6.4 * flip, 19.4, 2.8)
	Draw.plan(room, 0, 15, 9, 5)
	Draw.stain(room, "dirt", 0, 11, 20, 18)
	Draw.stain(room, "oil", -3 * flip, 8, 7, 6, 20)
	Draw.onWall(room, "leak", "hall", 3 * flip, DEEP - 0.03, 8, 8, 7.6)
	Draw.onWall(room, "crack0", "hall", -6 * flip, DEEP - 0.03, 6.4, 8, 8)
	if room.spot.left == nil then
		Draw.onWall(room, "leak", "right", -WIDE + 0.03, 12, 8.4, 9, 7)
	end
	Draw.hang(room, "ceiling_light_dead", 0, 9, 90)
end

return Draw
