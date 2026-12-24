--!strict
-- The TARN station on the road east of town: a shop, a two-bay workshop, the
-- pumps under their canopy, and the yard behind. The first area of Halvard.
--
-- Written in the building's own space: the building runs from x -50 to 50 and
-- z -20.5 (yard) to 20.5 (forecourt), with the road further south.
local Ground = require("../Ground")
local Scatter = require("../Scatter")
local Sketch = require("../Sketch")

local ZONE = "Gas station"
local X, Z = 350, 345.5 -- where the building's middle sits on the map

local CREAM, TEAL, WHITE = { 226, 216, 190 }, { 40, 104, 96 }, { 236, 236, 230 }
local PLAIN, BRICK, GREY = { 255, 255, 255 }, { 176, 104, 80 }, { 176, 178, 178 }
local DARK, WOOD, SAGE = { 74, 78, 80 }, { 196, 168, 132 }, { 214, 218, 200 }

local YARD = -0.2 -- bare ground outside, as in Ground.LEVEL
local FLOOR = 0.5 -- indoor floor level
local TOP = 13 -- underside of the roof
local PARAPET = 15.6

local WARM, COOL = { 255, 236, 206 }, { 232, 240, 255 }

local function shell(s: Sketch.Sketch)
	local render: Sketch.Skin = { surface = "plaster", colour = CREAM, thick = 0.6 }
	local shop: Sketch.Skin = { surface = "plaster", colour = SAGE, thick = 0.4 }
	local bare: Sketch.Skin = { surface = "brick", colour = { 214, 208, 198 }, thick = 0.4 }
	local tiled: Sketch.Skin = { surface = "tiles", colour = WHITE, thick = 0.4 }

	-- Floors: concrete in the workshop, vinyl in the shop, tiles in the toilet.
	s:box("concrete", { 196, 196, 192 }, { -50, -0.6, -20.5 }, { -16, FLOOR, 20.5 })
	s:box("floor", PLAIN, { -16, -0.6, -6 }, { 50, FLOOR, 20.5 })
	s:box("concrete", { 184, 180, 170 }, { -16, -0.6, -20.5 }, { 14, FLOOR, -6 })
	s:box("floor", { 214, 196, 168 }, { 14, -0.6, -20.5 }, { 32, FLOOR, -6 })
	s:box("tiles", { 176, 188, 186 }, { 32, -0.6, -20.5 }, { 50, FLOOR, -6 })

	-- Workshop front: two bays.
	s:wall({
		along = "x",
		from = -50,
		to = -16,
		at = 19.5,
		low = FLOOR,
		high = PARAPET,
		skins = { bare, render },
		holes = {
			{ from = -47, to = -34, low = FLOOR, high = 11.5 },
			{ from = -32, to = -19, low = FLOOR, high = 11.5 },
		},
	})
	-- Shop front: windows over a brick base, and double doors.
	s:wall({
		along = "x",
		from = -16,
		to = 50,
		at = 19.5,
		low = FLOOR,
		high = PARAPET,
		skins = { shop, render },
		holes = {
			{ from = -13, to = 8, low = 2.8, high = 10 },
			{ from = 10, to = 17.4, low = FLOOR, high = 10 },
			{ from = 19.4, to = 47, low = 2.8, high = 10 },
		},
	})
	-- Back wall, facing the yard.
	s:wall({
		along = "x",
		from = -50,
		to = -16,
		at = -20.5,
		low = FLOOR,
		high = PARAPET,
		skins = { render, bare },
		holes = {
			{ from = -45, to = -38, low = 7, high = 10 },
			{ from = -31, to = -24, low = 7, high = 10 },
		},
	})
	s:wall({
		along = "x",
		from = -16,
		to = 32,
		at = -20.5,
		low = FLOOR,
		high = PARAPET,
		skins = { render, shop },
		holes = {
			{ from = -5, to = -0.6, low = FLOOR, high = 8.1 },
			{ from = 19, to = 26, low = 4, high = 9 },
		},
	})
	s:wall({
		along = "x",
		from = 32,
		to = 50,
		at = -20.5,
		low = FLOOR,
		high = PARAPET,
		skins = { render, tiled },
		holes = { { from = 43, to = 46, low = 7.4, high = 9.6 } },
	})
	-- West and east ends.
	s:wall({
		along = "z",
		from = -19.5,
		to = 19.5,
		at = -50,
		low = FLOOR,
		high = PARAPET,
		skins = { render, bare },
		holes = { { from = -11, to = -6.6, low = FLOOR, high = 8.1 } },
	})
	s:wall({
		along = "z",
		from = -19.5,
		to = -6,
		at = 49,
		low = FLOOR,
		high = PARAPET,
		skins = { tiled, render },
		holes = { { from = -14.4, to = -10, low = FLOOR, high = 8.1 } },
	})
	s:wall({
		along = "z",
		from = -6,
		to = 19.5,
		at = 49,
		low = FLOOR,
		high = PARAPET,
		skins = { shop, render },
		holes = { { from = 1, to = 15, low = 2.8, high = 10 } },
	})
	-- Inside walls.
	s:wall({
		along = "z",
		from = -19.5,
		to = 19.5,
		at = -16.4,
		low = FLOOR,
		high = TOP,
		skins = { bare, shop },
		holes = { { from = -13, to = -9, low = FLOOR, high = 8 } },
	})
	s:wall({
		along = "x",
		from = -16,
		to = 32,
		at = -6.4,
		low = FLOOR,
		high = TOP,
		skins = { shop, shop },
		holes = {
			{ from = 3, to = 7, low = FLOOR, high = 8 },
			{ from = 19, to = 23, low = FLOOR, high = 8 },
		},
	})
	s:wall({ along = "x", from = 32, to = 49, at = -6.4, low = FLOOR, high = TOP, skins = { tiled, shop } })
	s:wall({
		along = "z",
		from = -19.5,
		to = -6.4,
		at = 13.6,
		low = FLOOR,
		high = TOP,
		skins = { shop, shop },
	})
	s:wall({
		along = "z",
		from = -19.5,
		to = -6.4,
		at = 31.6,
		low = FLOOR,
		high = TOP,
		skins = { shop, tiled },
	})
	-- Toilet cubicle.
	s:wall({
		along = "z",
		from = -19.5,
		to = -12.6,
		at = 39,
		low = FLOOR + 0.5,
		high = 7.6,
		skins = { { surface = "paint", colour = SAGE, thick = 0.2 } },
	})

	-- Hung ceilings, then the roof and what stands on it.
	s:box("ceiling", PLAIN, { -15.6, 11.5, -6 }, { 49, 11.7, 19.5 })
	s:box("ceiling", PLAIN, { -15.6, 11.5, -19.5 }, { 13.6, 11.7, -6.4 })
	s:box("ceiling", PLAIN, { 14.4, 11.5, -19.5 }, { 31.6, 11.7, -6.4 })
	s:box("plaster", WHITE, { 32.4, 11.5, -19.5 }, { 49, 11.7, -6.4 })
	s:box("concrete", { 188, 186, 180 }, { -49.4, TOP, -19.9 }, { 49.4, TOP + 0.6, 19.9 })
	s:box("roofing", { 190, 190, 190 }, { -49.4, TOP + 0.6, -19.9 }, { 49.4, TOP + 0.8, 19.9 })
	for x = -42, -24, 9 do
		s:box("paint", DARK, { x - 0.3, TOP - 1, -19.5 }, { x + 0.3, TOP, 19.5 })
	end
	s:box("steel", GREY, { -50.2, PARAPET, 19.4 }, { 50.2, PARAPET + 0.2, 20.7 })
	s:box("steel", GREY, { -50.2, PARAPET, -20.7 }, { 50.2, PARAPET + 0.2, -19.4 })
	s:box("steel", GREY, { -50.2, PARAPET, -19.4 }, { -48.9, PARAPET + 0.2, 19.4 })
	s:box("steel", GREY, { 48.9, PARAPET, -19.4 }, { 50.2, PARAPET + 0.2, 19.4 })

	-- Corner posts cover the layers where two walls meet.
	for _, x in { -50.06, 49 } do
		for _, z in { -20.56, 19.5 } do
			s:box("plaster", CREAM, { x, 0, z }, { x + 1.06, PARAPET, z + 1.06 })
		end
	end

	-- Outside dress: brick base, and the teal band over the windows.
	for _, run in { { -50.3, -47 }, { -34, -32 }, { -19, 10 }, { 17.4, 50.3 } } do
		s:box("brick", BRICK, { run[1], 0, 20.5 }, { run[2], 2.6, 20.8 })
		s:box("concrete", GREY, { run[1], 2.6, 20.4 }, { run[2], 2.8, 21 })
	end
	for _, run in { { -50.3, -5 }, { -0.6, 50.3 } } do
		s:box("brick", BRICK, { run[1], 0, -20.8 }, { run[2], 2.6, -20.5 })
		s:box("concrete", GREY, { run[1], 2.6, -21 }, { run[2], 2.8, -20.4 })
	end
	for _, run in { { -20.5, -11 }, { -6.6, 20.5 } } do
		s:box("brick", BRICK, { -50.3, 0, run[1] }, { -50, 2.6, run[2] })
		s:box("concrete", GREY, { -50.5, 2.6, run[1] }, { -49.9, 2.8, run[2] })
	end
	for _, run in { { -20.5, -14.4 }, { -10, 20.5 } } do
		s:box("brick", BRICK, { 50, 0, run[1] }, { 50.3, 2.6, run[2] })
		s:box("concrete", GREY, { 49.9, 2.6, run[1] }, { 50.5, 2.8, run[2] })
	end
	s:box("ribbed", TEAL, { -50.6, 12, 20.5 }, { 50.6, 15.4, 21.1 })
	s:box("ribbed", TEAL, { 50, 12, -20.5 }, { 50.6, 15.4, 20.5 })
	s:box("ribbed", TEAL, { -50.6, 12, -20.5 }, { -50, 15.4, 20.5 })
	s:box("paint", { 214, 122, 50 }, { -50.7, 11.7, 20.5 }, { 50.7, 12, 21.2 })
end

-- A run of glazing along X at depth z, split into equal panes.
local function glazing(
	s: Sketch.Sketch,
	x0: number,
	x1: number,
	z: number,
	panes: number,
	broken: { [number]: string }
)
	local frame = { 186, 190, 192 }
	local wide = (x1 - x0) / panes
	s:box("steel", frame, { x0, 2.8, z - 0.2 }, { x1, 3.05, z + 0.2 })
	s:box("steel", frame, { x0, 9.75, z - 0.2 }, { x1, 10, z + 0.2 })
	for i = 0, panes do
		local x = math.clamp(x0 + i * wide, x0 + 0.13, x1 - 0.13)
		s:box("steel", frame, { x - 0.13, 3.05, z - 0.2 }, { x + 0.13, 9.75, z + 0.2 })
	end
	for i = 1, panes do
		local a, b = x0 + (i - 1) * wide + 0.13, x0 + i * wide - 0.13
		if broken[i] == "boards" then
			for k = 0, 4 do
				local y = 3 + k * 1.42
				s:box(
					"planks",
					WOOD,
					{ a - 0.5, y, z + 0.85 },
					{ b + 0.5, y + 1.25, z + 0.98 },
					{ turn = { 0, 0, ({ 1.4, -1, 0.6, -1.8, 1 })[k + 1] } }
				)
			end
		elseif broken[i] ~= "gone" then
			s:box("glass", { 186, 204, 202 }, { a, 3.05, z - 0.04 }, { b, 9.75, z + 0.04 }, { clear = 0.78 })
		end
	end
end

local function openings(s: Sketch.Sketch)
	glazing(s, -13, 8, 20, 4, { [2] = "boards", [3] = "gone" })
	glazing(s, 19.4, 47, 20, 5, { [4] = "boards" })
	-- East window, two panes.
	for _, z in { 1.13, 8, 14.87 } do
		s:box("steel", { 186, 190, 192 }, { 49.3, 2.8, z - 0.13 }, { 49.7, 10, z + 0.13 })
	end
	s:box("glass", { 186, 204, 202 }, { 49.46, 2.8, 1.26 }, { 49.54, 10, 7.87 }, { clear = 0.78 })
	s:box("glass", { 186, 204, 202 }, { 49.46, 2.8, 8.13 }, { 49.54, 10, 14.74 }, { clear = 0.78 })

	-- Shop doors: one held open, one shut. Light above.
	s:box("steel", { 186, 190, 192 }, { 10, 8.35, 19.8 }, { 17.4, 8.6, 20.2 })
	s:box("glass", { 186, 204, 202 }, { 10.1, 8.6, 19.96 }, { 17.3, 9.9, 20.04 }, { clear = 0.78 })
	s:door("glass_door", 10.1, FLOOR, 20, 0, { ajar = 78 })
	s:door("glass_door", 17.3, FLOOR, 20, 180)

	-- Workshop bays: the west one is rolled up, the other is shut.
	s:prop("roller_drum", -40.5, 12.1, 18.4)
	s:prop("roller_drum", -25.5, 12.1, 18.4)
	s:prop("roller_door", -25.5, FLOOR, 19.6)
	for _, x in { -47, -34, -32, -19 } do
		s:box("steel", GREY, { x - 0.2, FLOOR, 19 }, { x + 0.2, 12.4, 19.5 })
	end

	-- Doors: hinge first, then the way they lie when shut.
	s:door("steel_door", -5, FLOOR, -20.1, 0, { ajar = 100 }) -- stock room to yard
	s:door("steel_door", -49.7, FLOOR, -11, -90, { ajar = -92 }) -- workshop side door
	s:door("steel_door", 49.7, FLOOR, -14.4, -90, { ajar = 98 }) -- toilet
	s:door("inner_door", 3, FLOOR, -6, 0, { ajar = 84 })
	s:door("inner_door", 19, FLOOR, -6, 0, { key = "key_garage_locker" }) -- the office with the safe
	s:door("inner_door", -16, FLOOR, -13, -90, { ajar = 102 })

	-- Barred office window and the high workshop windows.
	s:box("glass", { 150, 168, 168 }, { 19, 4, -20.1 }, { 26, 9, -20 }, { clear = 0.7 })
	for x = 19.5, 25.5, 1 do
		s:box("rust", { 200, 200, 200 }, { x - 0.07, 3.8, -20.75 }, { x + 0.07, 9.2, -20.61 })
	end
	for _, y in { 4.6, 8.4 } do
		s:box("rust", { 200, 200, 200 }, { 18.8, y, -20.8 }, { 26.2, y + 0.16, -20.72 })
	end
	for _, x in { -45, -31 } do
		s:box("glass", { 168, 182, 178 }, { x, 7, -20.1 }, { x + 7, 10, -20 }, { clear = 0.6 })
		for k = 0, 2 do
			s:box("paint", DARK, { x + k * 3.4, 7, -20.2 }, { x + k * 3.4 + 0.2, 10, -19.9 })
		end
	end
	s:box("glass", { 214, 220, 220 }, { 43, 7.4, -20.1 }, { 46, 9.6, -20 }, { clear = 0.4 })
end

local function indoors(s: Sketch.Sketch)
	-- Shop floor.
	s:prop("shelf_full", -8.4, FLOOR, 3.4)
	s:prop("shelf_looted", -2.2, FLOOR, 3.4)
	s:prop("shelf_looted", -8.4, FLOOR, 11.4, 180)
	s:prop("shelf_full", -2.2, FLOOR, 11.4, 180)
	s:prop("shelf_looted", 22.4, FLOOR, 11.6, 94)
	s:prop("drinks_fridge", -11.6, FLOOR, -4.6)
	s:prop("drinks_fridge", -4, FLOOR, -4.6)
	s:prop("wall_shelf", 12.6, FLOOR, -5.2)
	s:prop("coffee_corner", 28.4, FLOOR, -4.8)
	s:prop("magazine_rack", -15.3, FLOOR, 13.6, 90)
	s:prop("counter", 36, FLOOR, 6.4, -90)
	s:prop("wall_shelf", 41.4, FLOOR, -5.2)
	s:prop("shelf_full", 5, FLOOR, 7.6, 90)
	s:prop("shelf_full", 27.6, FLOOR, 11.6, 90)
	s:prop("spilled_goods", 1.4, FLOOR, 12.4, 30)
	s:prop("spilled_goods", 24.6, FLOOR, 6.4, 200)
	s:prop("basket", 19, FLOOR, 5.4, 35)
	s:prop("basket", -5.6, FLOOR, 7.6, 160)
	s:light(-4, 10.6, 12, 20, 1.4, COOL, 150)
	s:prop("wall_clock", 34.6, 8.6, -5.86)
	s:prop("poster_coffee", 24.9, 6, -5.96)
	s:prop("sign_exit", 13.7, 9.2, 19.3, 180)
	s:prop("fire_extinguisher", 17.2, 3.4, -5.9)
	s:prop("carton_pile", 45.6, FLOOR, 16.4, 30)
	s:prop("office_chair", 41, FLOOR, 5.4, 70)
	s:prop("ceiling_light", -8, 11.5, 0)
	s:prop("ceiling_light_dead", -6, 11.5, 12)
	s:prop("ceiling_light", 12, 11.5, 7)
	s:prop("ceiling_light", 30, 11.5, 2)
	s:prop("ceiling_light", 41, 11.5, 8, 90)
	s:light(-8, 10.6, 0, 22, 1.4, COOL, 150)
	s:light(12, 10.6, 7, 24, 1.4, COOL, 150)
	s:light(30, 10.6, 2, 22, 1.4, COOL, 150)
	s:light(41, 10.6, 8, 22, 1.4, COOL, 150)
	s:overlay("dirt", 13.6, FLOOR + 0.02, 14, 9, 9, "up")
	s:overlay("leaves", 13, FLOOR + 0.03, 16.6, 5, 5, "up", 40)
	s:overlay("dirt", 2, FLOOR + 0.02, 8, 12, 8, "up", 90)
	s:overlay("leak", 23.6, 9, 19.46, 4, 5, "north")

	-- Office: the safe is the reason to come.
	s:prop("desk", 23.4, FLOOR, -15.4)
	s:prop("office_chair", 24.4, FLOOR, -18, 160)
	s:prop("filing_cabinet", 15.4, FLOOR, -17.6, 90)
	s:prop("filing_cabinet", 15.4, FLOOR, -15.6, 90)
	s:prop("safe", 30.3, FLOOR, -11.6, -90)
	s:prop("poster_notice", 14.42, 6.2, -10, 90)
	s:prop("wall_clock", 31.54, 8.6, -14.6, -90)
	s:prop("poster_tyres", 31.58, 6.2, -17.4, -90)
	s:prop("carton_pile", 29.6, FLOOR, -17.6, 100)
	s:overlay("dirt", 22, FLOOR + 0.02, -12, 8, 6, "up", 30)
	s:prop("ceiling_light", 23, 11.5, -13)
	s:light(23, 10.6, -13, 20, 1.4, WARM, 150)

	-- Stock room.
	s:prop("metal_shelf", -11.6, FLOOR, -18.2)
	s:prop("metal_shelf", 5, FLOOR, -18.2)
	s:prop("metal_shelf", 12.4, FLOOR, -14.6, -90)
	s:prop("pallet", -11.4, FLOOR, -9, 6)
	s:prop("carton_pile", -11.4, FLOOR + 0.64, -9, 14)
	s:prop("wood_crate", 10.6, FLOOR, -8.4, 8)
	s:prop("ceiling_light_dead", -6, 11.5, -13, 90)
	s:prop("ceiling_light", 5, 11.5, -13, 90)
	s:light(5, 10.6, -13, 18, 1.4, COOL, 150)
	s:overlay("oil", -3, FLOOR + 0.02, -14, 5, 5, "up")

	-- Toilet, reached from outside.
	s:prop("toilet", 35.6, FLOOR, -18)
	s:prop("sink", 43.6, FLOOR, -18.7)
	s:prop("bin", 47.6, FLOOR, -8, 0, 0.7)
	s:prop("first_aid_box", 48.98, 5, -17, -90)
	s:prop("ceiling_light", 42, 11.5, -12)
	s:light(42, 10.6, -12, 14, 1.4, COOL, 150)
	s:overlay("dirt", 44, FLOOR + 0.02, -13, 8, 8, "up", 20)

	-- Workshop: a car on the lift, tools round the walls.
	s:prop("car_lift", -40.5, FLOOR, -2)
	s:prop("car_saloon", -40.5, FLOOR, -1.6)
	s:prop("workbench", -28.6, FLOOR, -17.9)
	s:prop("tool_board", -28.6, 5.9, -19.42)
	s:prop("tool_cabinet", -21.6, FLOOR, -18.2)
	s:prop("tyre_rack", -17.6, FLOOR, 5, -90)
	s:prop("tyre_stack", -19.6, FLOOR, 12.6)
	s:prop("tyre", -22, FLOOR, 14.2, 40)
	s:prop("oil_drum", -47.8, FLOOR, 14.4)
	s:prop("oil_drum", -47.7, FLOOR, 11.8, 50)
	s:prop("compressor", -46.2, FLOOR, -17, 0)
	s:prop("wood_crate", -26.6, FLOOR, 7.6, 24)
	s:prop("carton_pile", -36.5, FLOOR, -17.6)
	s:prop("poster_tyres", -16.42, 6.4, -4, -90)
	s:prop("fire_extinguisher", -49, 3.4, -2, 90)
	s:prop("ceiling_light", -40.5, TOP - 1, -12)
	s:prop("ceiling_light", -26, TOP - 1, 2)
	s:light(-26, TOP - 1.6, 2, 26, 1.4, WARM, 150)
	s:light(-34, TOP - 1.6, -13, 24, 1.4, WARM, 150)
	s:overlay("oil", -40, FLOOR + 0.02, 9.6, 9, 9, "up", 30)
	s:overlay("oil", -27, FLOOR + 0.02, -10, 6, 6, "up", 130)
	s:overlay("skid", -40.5, FLOOR + 0.03, 13, 6.4, 12, "up")
end

local function outdoors(s: Sketch.Sketch)
	-- Raised path along the building, then the forecourt slabs.
	s:box("slabs", { 226, 224, 218 }, { -16, -0.6, 20.8 }, { 56, 0.42, 26.5 })
	s:box("concrete", GREY, { -16.6, -0.6, 26.5 }, { 56.6, 0.46, 27.1 })
	s:box("concrete", GREY, { 56, -0.6, 20.8 }, { 56.6, 0.46, 26.5 })
	s:box("concrete", GREY, { -16.6, -0.6, 20.8 }, { -16, 0.46, 26.5 })
	s:box("asphalt", { 236, 236, 236 }, { -62, -0.8, 27.1 }, { -30, 0.12, 88.4 })
	s:box("concrete", { 200, 198, 190 }, { -30, -0.8, 38 }, { 56, 0.12, 80 })
	s:box("asphalt", { 236, 236, 236 }, { -30, -0.8, 27.1 }, { 88, 0.12, 38 })
	s:box("asphalt", { 236, 236, 236 }, { -30, -0.8, 80 }, { 88, 0.12, 88.4 })
	s:box("asphalt", { 236, 236, 236 }, { 56, -0.8, 38 }, { 88, 0.12, 80 })
	s:box("asphalt", { 236, 236, 236 }, { -62, -0.8, 20.8 }, { -16.6, 0.12, 27.1 })
	-- Joints in the concrete under the canopy.
	for x = -8.5, 34.5, 21.5 do
		s:box("rubber", PLAIN, { x - 0.06, 0.1, 38 }, { x + 0.06, 0.135, 80 }, { solid = false })
	end
	s:box("rubber", PLAIN, { -30, 0.1, 58.9 }, { 56, 0.135, 59.1 }, { solid = false })

	-- Canopy: two islands, two rows of posts.
	for _, z in { 49.5, 69.5 } do
		s:box("concrete", { 222, 220, 212 }, { -25, 0, z - 2.2 }, { 37, 0.62, z + 2.2 })
		for _, x in { -19, 31 } do
			s:box("paint", WHITE, { x - 0.7, 0.6, z - 0.7 }, { x + 0.7, 17, z + 0.7 })
			s:box("paint", TEAL, { x - 0.78, 0.6, z - 0.78 }, { x + 0.78, 4, z + 0.78 })
		end
		s:prop("fuel_pump", -6, 0.62, z)
		s:prop("fuel_pump", 18, 0.62, z)
		s:prop("bin", 6, 0.62, z)
		for _, x in { -26.2, 38.2 } do
			s:prop("pump_bollard", x, 0.12, z)
		end
		s:overlay("oil", -6, 0.15, z + 6, 7, 7, "up", z)
		s:overlay("oil", 20, 0.15, z + 5.4, 5, 5, "up", 200)
		for _, x in { -12, 6, 24 } do
			s:prop("canopy_light", x, 17, z)
		end
		s:light(6, 16, z, 40, 0.8, COOL, 160)
	end
	s:box("ribbed", WHITE, { -37.4, 17, 40.6 }, { 49.4, 17.2, 78.4 })
	s:box("roofing", { 200, 200, 200 }, { -37.4, 18.6, 40.6 }, { 49.4, 18.8, 78.4 })
	for _, z in { 40, 78.4 } do
		s:box("ribbed", TEAL, { -38, 17.6, z }, { 50, 20.4, z + 0.6 })
		s:box("paint", CREAM, { -38.1, 16.8, z - 0.1 }, { 50.1, 17.6, z + 0.7 })
	end
	for _, x in { -38, 49.4 } do
		s:box("ribbed", TEAL, { x, 17.6, 40.6 }, { x + 0.6, 20.4, 78.4 })
		s:box("paint", CREAM, { x - 0.1, 16.8, 40.6 }, { x + 0.7, 17.6, 78.4 })
	end
	s:prop("sign_shop", 6, 19, 79.3)
	s:prop("sign_shop", 50.3, 19, 59.5, 90)
	s:prop("sign_shop", -38.3, 19, 59.5, -90)

	-- On and against the building.
	s:prop("sign_shop", 13.7, 13.7, 21.4)
	s:prop("sign_workshop", -33, 13.7, 21.3)
	s:prop("poster_notice", 9, 6.6, 20.54)
	s:prop("poster_coffee", 18.4, 6.6, 20.54)
	s:prop("poster_tyres", -17.6, 6.4, 20.54)
	s:prop("ice_chest", 23, 0.42, 22.8)
	s:prop("gas_cage", 43, 0.42, 22.6)
	s:prop("bin", 18.6, 0.42, 22)
	s:prop("air_unit", 54.4, 0.42, 24.6, 20)
	s:prop("downpipe", -48.6, YARD, 21.2)
	s:prop("downpipe", 49, YARD, -21.4, 180)
	s:prop("downpipe", -15, YARD, -21.4, 180)
	s:prop("wall_lamp", -2.8, 9.8, -20.6, 180)
	s:light(-2.8, 9, -22.4, 24, 1.1, WARM, 130)
	s:prop("wall_lamp", -33, 11, 20.9)
	s:light(-33, 10.4, 22.4, 24, 0.8, WARM, 130)
	s:prop("wall_lamp", 50.4, 9.6, -12.2, 90)
	s:prop("meter_box", 9.6, 5.2, -20.6, 180)
	s:prop("ac_unit", 29.4, YARD, -22.2, 180)
	s:prop("roof_ladder", 40, YARD, -21.6, 180)
	s:climb(40, 0, -21.6, 17)
	for _, vent in { { -30, 6 }, { 6, -14 }, { 41, -13 } } do
		s:prop("roof_vent", vent[1], TOP + 0.8, vent[2])
	end
	s:prop("ac_unit", 22, TOP + 0.8, 4, 0, 1.3)
	s:prop("ac_unit", -12, TOP + 0.8, 8, 90, 1.3)

	-- Dirt that weather leaves.
	for _, x in { -48, -33, -12, 18, 34, 47 } do
		s:overlay("splash", x, 4.3, 20.53, 9, 3, "south")
	end
	for _, x in { -40, -22, 12, 35 } do
		s:overlay("leak", x, 9.4, -20.53, 6, 9, "north")
	end
	for _, z in { -16, 2, 14 } do
		s:overlay("leak", -50.03, 8.6, z, 6, 6.4, "west")
	end
	s:overlay("crack0", -44, 0.15, 52, 22, 22, "up", 20)
	s:overlay("crack1", 66, 0.15, 60, 20, 20, "up", 70)
	s:overlay("crack0", 26, 0.15, 32.4, 11, 11, "up", 100)
	s:overlay("oil", -40, 0.16, 34, 10, 10, "up", 60)
	s:overlay("skid", -42, 0.17, 44, 6.6, 26, "up", 8)
	s:overlay("dirt", 74, 0.16, 36, 24, 18, "up", 10)
	s:overlay("dirt", -52, 0.16, 78, 20, 18, "up", 200)
	s:overlay("leaves", 60, 0.17, 30, 12, 12, "up", 80)
	s:overlay("leaves", -56, 0.17, 30, 12, 12, "up", 10)
	s:overlay("leaves", 42, 0.45, 25, 8, 4, "up")
	s:overlay("line", 74, 0.16, 31, 0.6, 14, "up")
	s:overlay("line", 82, 0.16, 31, 0.6, 14, "up")
	s:overlay("line", 66, 0.16, 31, 0.6, 14, "up")

	-- Cars, sign, bits and pieces on the forecourt.
	s:prop("car_estate", -7.4, 0.12, 61.4, 97)
	s:prop("price_sign", 76, YARD, 79, 90)
	s:prop("lamp_post", -58, YARD, 86.4, 180)
	s:prop("lamp_post", 85, YARD, 30, -90)
	s:prop("cone", 9.4, 0.12, 41.4)
	s:prop("cone", 47, 0.12, 74, 30)
	s:prop("tyre", -30.4, 0.12, 24.6)
	s:prop("tyre_stack", -17.8, 0.12, 23.4)

	-- The yard behind.
	s:prop("container", -30, YARD, -36, 90)
	s:prop("dumpster", 14, YARD, -26.4, 176)
	s:prop("pallet", 2, YARD, -31, 12)
	s:prop("pallet", 2, 0.43, -31, 20)
	s:prop("wood_crate", 8, YARD, -33, -10)
	s:prop("oil_drum", -46, YARD, -24, 0)
	s:prop("oil_drum", -48.4, YARD, -25, 70)
	s:fire(-41, YARD, -29.5)
	s:prop("log_pile", 62, YARD, -34, 84)
	s:prop("tyre_stack", 34, YARD, -25, 0)
	s:prop("tyre", 36.8, YARD, -26, 0)
	s:overlay("dirt", 4, YARD + 0.06, -26, 16, 12, "up")
	s:overlay("leaves", 24, YARD + 0.06, -24, 10, 6, "up")
	for x = -72, 88, 10 do
		if x ~= 28 then -- a panel is missing here: the quiet way in
			s:prop("mesh_fence", x, YARD, -52)
		end
	end
	for z = -47, 3, 10 do
		s:prop("mesh_fence", 92.8, YARD, z, 90)
		if z ~= -7 then
			s:prop("mesh_fence", -77, YARD, z, 90)
		end
	end
end

local function road(s: Sketch.Sketch)
	-- The road south of the station, 33 wide, running east and west.
	for x = -190, 120, 60 do
		local to = math.min(x + 60, 153)
		s:box("asphalt", { 214, 214, 216 }, { x, -0.8, 88.4 }, { to, 0.1, 120.6 })
	end
	for x = -184, 140, 18 do
		s:overlay("line", x, 0.13, 104.5, 9, 0.5, "up")
	end
	for x = -180, 140, 30 do
		s:overlay("line", x, 0.13, 119, 30, 0.45, "up")
		if x < -64 or x > 88 then
			s:overlay("line", x, 0.13, 90, 30, 0.45, "up")
		end
	end
	s:overlay("crack0", -30, 0.14, 108, 26, 24, "up", 10)
	s:overlay("crack1", 30, 0.14, 98, 18, 18, "up")
	s:overlay("crack0", 100, 0.14, 104, 26, 26, "up", 95)
	s:overlay("crack1", -120, 0.14, 110, 18, 18, "up", 45)
	s:overlay("skid", 20, 0.15, 112, 6.6, 40, "up", 82)
	s:overlay("dirt", -100, 0.15, 118, 40, 8, "up")
	s:overlay("dirt", 60, 0.15, 119, 50, 8, "up")

	for x = -84, 48, 12 do
		s:prop("guard_rail", x, YARD, 123.2, 180)
	end
	for x = -180, 120, 60 do
		s:prop("power_pole", x, -0.6, 134, 90)
		if x < 120 then
			s:prop("wire_60", x + 30, -0.6, 134, 90)
		end
	end
	s:prop("town_sign", -140, YARD, 84, 90)
	s:prop("speed_sign", 110, YARD, 85.6, 90)

	-- What is left of the quarantine line's checkpoint.
	s:prop("concrete_barrier", 118, 0.1, 95, 72)
	s:prop("concrete_barrier", 122, 0.1, 108, 100)
	s:prop("concrete_barrier", 114, 0.1, 116, 60)
	s:prop("cone", 111, 0.1, 101)
	s:prop("cone", 108, 0.1, 107, 20)
	s:prop("rock", -110, -0.4, 80, 40, 1.3)
	s:prop("rock", 98, -0.2, -20, 120, 1.7)
end

local function wild(s: Sketch.Sketch)
	-- Forest north and south, thinning out to grass by the road.
	local plants = Scatter.trees(X - 190, Z - 170, X + 153, Z + 255, function(x: number, z: number): number
		local clump = math.noise(x / 40, z / 40, 6.6)
		if z > Z + 121 then
			return math.clamp((z - Z - 138) / 60, 0, 1) * 0.75 + clump * 0.5
		end
		return math.clamp((Z + 30 - z) / 70, 0, 1) * 0.7 + clump * 0.55
	end)
	for _, plant in plants do
		local y = Ground.height(plant.x, plant.z)
		s:prop(plant.id, plant.x - X, y, plant.z - Z, plant.turn, plant.scale)
	end
	-- Weeds that found a crack.
	for _, w in
		{
			{ -47, 28 },
			{ -49.6, 29.4 },
			{ 57.6, 23 },
			{ 58, 26 },
			{ -61, 44 },
			{ -61.4, 60 },
			{ 87.4, 52 },
			{ 87, 70 },
			{ -20, 27.6 },
			{ 31, 27.8 },
			{ -29.6, 58.6 },
			{ 55.7, 45 },
			{ -34.4, 21.6 },
			{ 0, -21.8 },
		}
	do
		s:prop("weed", w[1], 0.05, w[2], w[1] * 40, 1.1)
	end
end

local function marks(s: Sketch.Sketch)
	local function loot(kind: string, x: number, y: number, z: number, turn: number?)
		s:mark("LootPoint", x, y, z, { Zone = ZONE, Kind = kind }, turn)
	end
	loot("safe", 28.9, FLOOR + 1.6, -11.6, -90)
	loot("shelf", 22, FLOOR + 3.1, -15.2, 20)
	loot("shelf", 25.6, FLOOR + 3.1, -15.4, -30)
	loot("weapon", 38, FLOOR + 3.62, 10.4, 80)
	loot("medical", 36.2, FLOOR + 3.62, 2.6, 0)
	loot("kitchen", 30.4, FLOOR + 3.4, -4.8, 0)
	loot("kitchen", -7, FLOOR + 1.8, 4.4, 0)
	loot("kitchen", -1, FLOOR + 3, 4.4, 0)
	loot("shelf", -8, FLOOR + 1.8, 12.4, 0)
	loot("shelf", 21.4, FLOOR + 1.8, 12, 90)
	loot("shelf", 4.4, FLOOR + 2.4, -17.8, 0)
	loot("crate", 10.5, FLOOR + 1.4, -6.9, 8)
	loot("medbox", 48.2, 5, -17, -90)
	loot("tools", -30.8, FLOOR + 3.5, -17.6, 40)
	loot("tools", -26, FLOOR + 3.5, -18, 0)
	loot("tools", -21.6, FLOOR + 4.1, -18, 0)
	loot("crate", -26, FLOOR + 1.4, 9.1, 24)
	loot("shelf", -38.6, FLOOR + 0.1, 9.4, 0)
	loot("gunbox", -19.6, 3, -36, 90)
	loot("crate", 7.7, 1.4, -31.4, -10)
	loot("weapon", 22, TOP + 0.9, -4, 120)
	loot("clothes", 48, 0.2, 40, 0)

	for _, p in
		{
			{ 13.7, 24 },
			{ 13.7, 13 },
			{ 1.6, 7.4 },
			{ 28, 6 },
			{ 2, -11 },
			{ -2.8, -25 },
			{ -33, 1 },
			{ -40.5, 30 },
			{ 6, 59.5 },
			{ 60, 34 },
			{ 66, -18 },
			{ 22, -42 },
			{ -58, -20 },
			{ -70, 104 },
			{ 66, 104 },
		}
	do
		local indoor = p[1] > -50 and p[1] < 50 and p[2] > -20 and p[2] < 20
		s:mark("EnemyPatrol", p[1], if indoor then FLOOR else 0.12, p[2], { Zone = ZONE })
	end
	-- Where a quest asks for something to be left.
	s:mark("QuestSpot", 38, FLOOR + 3.62, 8.6, { Id = "gas_shop" })
	s:mark("QuestSpot", -29.8, FLOOR + 3.52, -17.4, { Id = "gas_garage" })
	s:mark("EnemySpawn", 66, 0.12, 14, { Zone = ZONE, Danger = 0.3 })
	s:mark("EnemySpawn", -64, 0.1, -36, { Zone = ZONE, Danger = 0.35 })
	s:mark("EnemySpawn", -10, 0.12, 100, { Zone = ZONE, Danger = 0.25 })
end

local GasStation = {
	zone = ZONE,
	-- The part of the map this area fills, for previews and checks.
	bounds = { x0 = X - 190, z0 = Z - 170, x1 = X + 153, z1 = Z + 255 },
	middle = { X, Z },
}

function GasStation.build(): Sketch.Sketch
	local s = Sketch.new(X, 0, Z)
	shell(s)
	openings(s)
	indoors(s)
	outdoors(s)
	road(s)
	wild(s)
	marks(s)
	return s
end

return GasStation
