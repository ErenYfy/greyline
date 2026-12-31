--!strict
-- The four big rooms of the hideout before anybody has touched them. Each shows
-- what it once was, and so what it can be again: the bed of an engine with its
-- cables cut, a ward, a telephone exchange, a pump room. No two look alike.
-- Corners and Stations have what comes after.
local Draw = require("./Draw")
local Spots = require("./Spots")

type Room = Draw.Room
type Colour = Draw.Colour

local put, slab, stain, onWall = Draw.put, Draw.slab, Draw.stain, Draw.onWall
local HIGH, WIDE, DEEP = Spots.HIGH, Spots.WIDE, Spots.DEEP

local RUST: Colour = { 128, 92, 68 }
local IRON: Colour = { 74, 76, 74 }
local GREY: Colour = { 118, 128, 118 } -- of old switchgear
local BLACK: Colour = { 26, 26, 26 }
local OLD: Colour = { 150, 146, 134 } -- concrete that was poured for a machine
local BRICK: Colour = { 134, 100, 84 }
local SKY: Colour = { 150, 178, 214 }

local traces: { [string]: (room: Room) -> () } = {}

-- Day or moon falls in through a grate in the ceiling. It needs no generator.
local function shaft(room: Room, x: number, deep: number, wide: number, long: number)
	local px, pz = Spots.at(room.spot, x, deep)
	local lid, y = room.part.lid, room.spot.y + HIGH
	local w, l = wide / 2, long / 2
	lid:box("flame", SKY, { px - w, y - 0.04, pz - l }, { px + w, y - 0.01, pz + l }, { solid = false })
	for i = 0, 6 do
		local at = px - w + wide * i / 6
		lid:box(
			"rust",
			IRON,
			{ at - 0.07, y - 0.22, pz - l },
			{ at + 0.07, y - 0.05, pz + l },
			{ solid = false }
		)
	end
	for _, side in { -1, 1 } do
		lid:box(
			"rust",
			RUST,
			{ px - w - 0.2, y - 0.3, pz + side * l - 0.16 },
			{ px + w + 0.2, y, pz + side * l + 0.16 },
			{ solid = false }
		)
		lid:box(
			"rust",
			RUST,
			{ px + side * w - 0.16, y - 0.3, pz - l },
			{ px + side * w + 0.16, y, pz + l },
			{ solid = false }
		)
	end
	room.part.fire:light(px, y - 2.2, pz, 24, 1.1, SKY)
end

-- A run of pipe or cable from corner to corner, thick as `thick`. A pipe is two
-- boxes, one turned by half a corner, so it looks round.
local function run(room: Room, surface: string, colour: Colour, thick: number, points: { { number } })
	local t, y = thick / 2, room.spot.y
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		local ax, az = Spots.at(room.spot, a[1], a[3])
		local bx, bz = Spots.at(room.spot, b[1], b[3])
		local from = { math.min(ax, bx) - t, y + math.min(a[2], b[2]) - t, math.min(az, bz) - t }
		local to = { math.max(ax, bx) + t, y + math.max(a[2], b[2]) + t, math.max(az, bz) + t }
		local layer = Draw.layer(room, from[3])
		layer:box(surface, colour, from, to, { solid = false })
		if thick > 0.4 then
			local turn = if a[2] ~= b[2] then { 0, 45, 0 } elseif ax ~= bx then { 45, 0, 0 } else { 0, 0, 45 }
			layer:box(surface, colour, from, to, { solid = false, turn = turn })
		end
	end
end

-- A pillar from floor to ceiling. Its upper part goes when one looks in from above.
local function pillar(room: Room, surface: string, colour: Colour, x: number, deep: number, wide: number)
	local w = wide / 2
	slab(room, surface, colour, { x - w, 0, deep - w }, { x + w, 9, deep + w }, true)
	local ax, az = Spots.at(room.spot, x - w, deep - w)
	local bx, bz = Spots.at(room.spot, x + w, deep + w)
	room.part.lid:box(
		surface,
		colour,
		{ math.min(ax, bx), room.spot.y + 9, math.min(az, bz) },
		{ math.max(ax, bx), room.spot.y + HIGH, math.max(az, bz) }
	)
end

-- The engine is gone. Its bed is still there, and everything that led to it.
traces.generator = function(room: Room)
	Draw.lining(room, "brick", BRICK, 0, 5.2, 0.1)
	pillar(room, "brick", BRICK, -10.6, 20.6, 2.4)
	pillar(room, "brick", BRICK, 10.6, 20.6, 2.4)
	slab(room, "concrete", OLD, { -6, 0, 11.6 }, { 5, 1, 17.4 }, true)
	slab(room, "concrete", OLD, { -4.6, 1, 12.6 }, { 3.6, 1.35, 13.6 }, true)
	slab(room, "concrete", OLD, { -4.6, 1, 15.4 }, { 3.6, 1.35, 16.4 }, true)
	for _, x in { -4.2, -0.5, 3.2 } do -- the bolts that held it
		for _, deep in { 13.1, 15.9 } do
			slab(room, "rust", RUST, { x - 0.14, 1.35, deep - 0.14 }, { x + 0.14, 2, deep + 0.14 })
			slab(room, "rust", RUST, { x - 0.26, 1.35, deep - 0.26 }, { x + 0.26, 1.5, deep + 0.26 })
		end
	end
	-- Its exhaust went up here.
	run(room, "rust", RUST, 0.9, { { -2.4, 5.4, 21.4 }, { -2.4, 11.6, 21.4 } })
	run(room, "rust", RUST, 0.9, { { -2.4, 5.4, 21.4 }, { -2.4, 5.4, 19.6 } })
	slab(room, "rust", { 96, 66, 50 }, { -3.05, 4.75, 19.2 }, { -1.75, 6.05, 19.5 })
	onWall(room, "leak", "hall", -2.4, DEEP - 0.13, 8.4, 6, 7)
	-- An empty switch box, and cables somebody cut.
	slab(room, "paint", GREY, { 4, 3.4, 21.1 }, { 8, 8.4, 21.9 })
	slab(room, "rust", { 92, 78, 64 }, { 4.3, 3.7, 21 }, { 7.7, 8.1, 21.12 })
	slab(room, "paint", GREY, { 8, 3.4, 18.4 }, { 8.12, 8.4, 21.1 }) -- its door hangs open
	for i, x in { 4.8, 5.6, 6.4, 7.1 } do
		local low = 1.6 + (i * 7 % 5) * 0.28
		run(room, "rubber", BLACK, 0.2, { { x, 3.6, 20.9 }, { x, low, 20.9 }, { x, low, 20.3 } })
		run(room, "rubber", BLACK, 0.2, { { x, 8.4, 21.7 }, { x, 11.8, 21.7 } })
		slab(room, "steel", { 190, 118, 72 }, { x - 0.06, low - 0.06, 20 }, { x + 0.06, low + 0.06, 20.2 })
	end
	run(room, "rubber", BLACK, 0.24, { { 5, 0.12, 14 }, { 7.6, 0.12, 14 }, { 7.6, 0.12, 17.6 } })
	put(room, "drum_heap", -8.2, 5.6, 80, 0, 0.62)
	put(room, "fuel_cans", 9.6, 12.4, 60)
	put(room, "rubble", 8.6, 17, 40)
	put(room, "wood_crate", 9.2, 7.6, 12)
	Draw.lantern(room, 9.2, 7.6, 2.8)
	stain(room, "oil", -0.6, 9.4, 11, 7, 20)
	stain(room, "oil", -8, 10, 6, 6, 70)
	stain(room, "dirt", 2, 8, 20, 16)
	shaft(room, -6.6, 8, 4.4, 4.4)
end

-- Beds stood here, on tiles.
traces.medical = function(room: Room)
	local cream: Colour = { 186, 192, 178 }
	Draw.lining(room, "tiles", cream, 0, 5.4, 0.1)
	Draw.lining(room, "paint", { 84, 112, 100 }, 5.4, 5.7, 0.13)
	-- Where they came off the wall.
	for _, hole in
		{
			{ -11, -8.6, 2.2, 4.6 },
			{ -8.6, -7.6, 3.2, 4 },
			{ 2.6, 5.6, 0, 1.6 },
			{ 5.6, 6.8, 0, 0.8 },
			{ 9, 10.2, 3, 5.3 },
		}
	do
		slab(
			room,
			"concrete",
			{ 126, 120, 110 },
			{ hole[1], hole[3], DEEP - 0.14 },
			{ hole[2], hole[4], DEEP - 0.09 }
		)
	end
	Draw.floor(room, "tiles", { 150, 156, 146 })
	for _, hole in
		{ { -3, 1.6, 8, 11.4 }, { 1.6, 3.4, 9, 10.6 }, { 6.8, 10, 3, 5.8 }, { -10.6, -8.6, 2, 4.4 } }
	do
		slab(room, "screed", { 118, 112, 102 }, { hole[1], 0.05, hole[3] }, { hole[2], 0.08, hole[4] })
	end
	put(room, "stretcher", -8, 16.6, 6, 0, 1.1)
	put(room, "drip_stand", -5.6, 19.6, 30)
	put(room, "torn_curtain", -5.6, 12.4, 0, 9.4)
	run(room, "steel", IRON, 0.14, { { -11.6, 9.5, 12.4 }, { 0.6, 9.5, 12.4 } })
	-- A cabinet somebody emptied.
	local white: Colour = { 196, 196, 184 }
	slab(room, "paint", white, { -1.8, 0, 20.4 }, { -1.65, 6.8, 21.8 }, true)
	slab(room, "paint", white, { 2.65, 0, 20.4 }, { 2.8, 6.8, 21.8 }, true)
	slab(room, "paint", { 160, 160, 148 }, { -1.65, 0, 21.6 }, { 2.65, 6.8, 21.8 })
	for i = 0, 4 do
		slab(room, "paint", white, { -1.65, 0.3 + i * 1.6, 20.5 }, { 2.65, 0.42 + i * 1.6, 21.6 })
	end
	slab(room, "paint", white, { 2.68, 0.3, 18.4 }, { 2.78, 6.7, 20.4 }) -- its door
	put(room, "sink", 11.1, 15.4, -90)
	put(room, "radiator", 6.6, 21.5)
	put(room, "junk_heap", 8.4, 19, 130, 0, 0.8)
	put(room, "bench", 10.6, 8.4, -90)
	put(room, "rubble", -1, 16.8, 100, 0, 0.7)
	put(room, "bucket", 9.6, 12.2, 0)
	put(room, "wood_crate", -9.6, 6, -10)
	Draw.lantern(room, -9.6, 6, 2.8)
	onWall(room, "leak", "hall", 7.4, DEEP - 0.13, 8.6, 9, 6.4)
	stain(room, "dirt", 2, 14, 16, 14, 40)
	stain(room, "dirt", -6, 8, 12, 12, 100)
	shaft(room, 5.4, 11, 5.6, 3.2)
end

-- An exchange: frames for the wires, a floor to hide them, and not a set left.
traces.server = function(room: Room)
	local green: Colour = { 92, 104, 96 }
	Draw.lining(room, "paint", green, 0, 4.2, 0.08)
	Draw.lining(room, "plaster", { 158, 152, 138 }, 4.2, HIGH, 0.06)
	-- The floor on its little feet, with plates missing.
	for i = 0, 5 do
		for j = 0, 4 do
			local x, deep = -8.4 + i * 2.9, 6 + j * 2.9
			if (i * 5 + j * 3) % 7 == 2 or (i > 3 and j < 2) then
				continue
			end
			local tone = 138 + (i * 7 + j * 11) % 5 * 5
			slab(
				room,
				"screed",
				{ tone, tone + 3, tone + 1 },
				{ x, 0.1, deep },
				{ x + 2.82, 0.32, deep + 2.82 }
			)
		end
	end
	-- Frames without anything in them.
	for n, x in { -10.4, -6.6, -2.8 } do
		local d0, d1 = 18.8, 21
		for _, side in { x - 1.6, x + 1.6 } do
			for _, deep in { d0, d1 } do
				slab(
					room,
					"paint",
					GREY,
					{ side - 0.12, 0, deep - 0.12 },
					{ side + 0.12, 8, deep + 0.12 },
					true
				)
			end
		end
		for level = 0, 4 do
			if (level + n) % 4 == 1 then
				continue
			end
			local y = 0.6 + level * 1.8
			slab(room, "paint", GREY, { x - 1.6, y, d0 }, { x + 1.6, y + 0.12, d1 })
		end
		for i = 0, 4 do -- the wires that went to them
			local at = x - 1.2 + i * 0.6
			local low = 8.4 - (i * 3 + n * 2) % 5 * 0.9
			local colour: Colour = if i % 3 == 0
				then { 126, 62, 50 }
				elseif i % 3 == 1 then BLACK
				else { 150, 134, 84 }
			run(room, "rubber", colour, 0.1, { { at, 11.4, 20 }, { at, low, 20 } })
		end
	end
	run(room, "steel", { 96, 98, 96 }, 0.5, { { -11.6, 11.4, 20 }, { 11.4, 11.4, 20 } })
	put(room, "archive_shelf", 5.2, 20.5, 0, 0, 0.86)
	put(room, "filing_cabinet", 10.6, 15.6, -84)
	put(room, "filing_cabinet", 10.8, 13.6, -96)
	put(room, "spilled_goods", 5.6, 15.4, 50)
	put(room, "office_chair", 1, 11.4, 70)
	put(room, "wood_crate", 9.6, 8.2, -86)
	Draw.lantern(room, 9.6, 8.2, 2.8)
	stain(room, "dirt", 0, 9, 18, 14)
	onWall(room, "crack0", "hall", 6, DEEP - 0.09, 9.6, 6, 4)
	shaft(room, 2.4, 14.6, 3, 6)
end

-- Wet ever since the pumps stopped.
traces.water = function(room: Room)
	Draw.lining(room, "tiles", { 122, 142, 146 }, 0, 6.4, 0.1)
	Draw.lining(room, "paint", { 60, 76, 80 }, 6.4, 6.7, 0.13)
	-- A basin with a rim, and black water in it.
	local x0, x1, d0, d1 = -8.6, 2.6, 11.4, 18.8
	local rim: Colour = { 134, 136, 128 }
	slab(room, "concrete", rim, { x0, 0, d0 }, { x1, 1.5, d0 + 0.7 }, true)
	slab(room, "concrete", rim, { x0, 0, d1 - 0.7 }, { x1, 1.5, d1 }, true)
	slab(room, "concrete", rim, { x0, 0, d0 + 0.7 }, { x0 + 0.7, 1.5, d1 - 0.7 }, true)
	slab(room, "concrete", rim, { x1 - 0.7, 0, d0 + 0.7 }, { x1, 1.5, d1 - 0.7 }, true)
	slab(room, "glaze", { 18, 26, 26 }, { x0 + 0.7, 0.4, d0 + 0.7 }, { x1 - 0.7, 0.9, d1 - 0.7 }, true)
	-- Pipes that end in the air.
	run(room, "rust", RUST, 0.7, { { -11.4, 8.4, 21.2 }, { 11.4, 8.4, 21.2 } })
	run(room, "paint", { 74, 104, 112 }, 0.5, { { -11.4, 9.4, 21.4 }, { 11.4, 9.4, 21.4 } })
	for _, x in { -6.4, -0.6 } do
		run(room, "rust", RUST, 0.6, { { x, 8.4, 21.2 }, { x, 3.6, 21.2 } })
		run(room, "rust", RUST, 0.6, { { x, 3.6, 21.2 }, { x, 3.6, 18 } })
		slab(room, "rust", { 100, 68, 50 }, { x - 0.5, 3.1, 17.6 }, { x + 0.5, 4.1, 17.9 })
		slab(room, "rust", { 116, 44, 38 }, { x - 0.7, 5.7, 20.6 }, { x + 0.7, 5.9, 21 })
	end
	run(room, "rust", RUST, 0.6, { { 6.4, 8.4, 21.2 }, { 6.4, 5.2, 21.2 } })
	-- Where the pumps stood.
	for _, x in { 5.4, 9.4 } do
		slab(room, "concrete", rim, { x - 1.4, 0, 15.6 }, { x + 1.4, 0.7, 19.2 }, true)
		for _, deep in { 16.2, 18.6 } do
			slab(room, "rust", RUST, { x - 1, 0.7, deep - 0.12 }, { x - 0.76, 1.2, deep + 0.12 })
			slab(room, "rust", RUST, { x + 0.76, 0.7, deep - 0.12 }, { x + 1, 1.2, deep + 0.12 })
		end
	end
	put(room, "floor_gutter", 0, 8.4)
	put(room, "hose_reel", 11.7, 10.6, -90, 5.4)
	put(room, "bucket", 3.8, 10.4)
	put(room, "junk_heap", -9.4, 5.4, 60, 0, 0.7)
	put(room, "wood_crate", 9.6, 5.6, 80)
	Draw.lantern(room, 9.6, 5.6, 2.8)
	-- What seeped out of it.
	slab(room, "glaze", { 34, 42, 42 }, { -5.4, 0.02, 8.9 }, { 1.4, 0.05, 11.4 })
	slab(room, "glaze", { 34, 42, 42 }, { 1.4, 0.02, 9.4 }, { 3, 0.05, 11 })
	stain(room, "splash", -2, 9.6, 12, 7, 10)
	stain(room, "dirt", 0, 6, 18, 12)
	onWall(room, "leak", "hall", -3, DEEP - 0.13, 4.6, 8, 8)
	onWall(room, "leak", "hall", 7, DEEP - 0.13, 3.6, 6, 7)
	shaft(room, -3, 15, 5, 3.4)
end

return traces
