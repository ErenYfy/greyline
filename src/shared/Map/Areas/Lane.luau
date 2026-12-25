--!strict
-- Trial for the first polished piece: the lane by the apartment blocks and one
-- flat, dressed by hand as a roadblock people fled through.
local Sketch = require("../Sketch")

local Lane = {}

local ROAD = 0.12 -- height of the lane's surface
local WEST, EAST = -380, -340 -- faces of the houses either side

local function put(s: Sketch.Sketch, list: { { any } }, y: number)
	for _, p in list do
		s:prop(p[1], p[2], y + (p[6] or 0), p[3], p[4] or 0, p[5])
	end
end

local function street(s: Sketch.Sketch)
	-- Kerbs, and the mud and leaves that collect along them.
	for _, x in { -378, -345.8 } do
		s:box("concrete", { 150, 148, 142 }, { x, -0.4, 188 }, { x + 0.8, 0.62, 478 })
	end
	s:box("slabs", { 150, 148, 142 }, { -345, -0.4, 188 }, { -340, 0.6, 478 })
	local n = 0
	for z = 194, 470, 7 do
		n += 1
		local r = (math.sin(z * 12.9) * 43758.5) % 1
		s:overlay(if n % 3 == 0 then "dirt" else "leaves", -376 + r * 2, ROAD + 0.03, z, 8, 9, "up", r * 360)
		s:overlay(if n % 3 == 1 then "dirt" else "leaves", -348 - r * 2, ROAD + 0.035, z + 3, 7, 9, "up", r * 200)
		if n % 2 == 0 then
			s:overlay("dirt", -362 + (r - 0.5) * 16, ROAD + 0.025, z, 16, 14, "up", r * 360)
			s:prop("weed", -377.4, 0, z + r * 5, r * 700, 0.6 + r * 0.5)
			s:prop("weed", -341, 0.5, z + r * 4, r * 500, 0.5 + r * 0.4)
		end
	end
	-- Rain and soot down the walls.
	for _, houses in { { 201, 259 }, { 301, 359 }, { 411, 469 } } do
		for z = houses[1] + 4, houses[2] - 4, 8.5 do
			local r = (math.sin(z * 7.7) * 4375.5) % 1
			s:overlay("leak", WEST + 0.06, 45 - r * 5, z, 9, 12 + r * 7, "east")
			s:overlay("splash", WEST + 0.05, 3.2, z, 10, 6, "east")
			if r > 0.4 then
				s:overlay("leak", WEST + 0.07, 27 - r * 7, z + 3, 6, 13, "east")
			end
		end
	end
	for z = 214, 456, 8.5 do
		local r = (math.sin(z * 5.1) * 4375.5) % 1
		s:overlay("leak", EAST - 0.06, 45 - r * 5, z, 9, 12 + r * 7, "west")
		s:overlay("splash", EAST - 0.05, 3.2, z, 10, 6, "west")
		if r > 0.35 then
			s:overlay("leak", EAST - 0.07, 30 - r * 12, z + 2, 6, 12, "west")
		end
	end
	-- What tenants fixed to the walls.
	for i, z in { 243, 262, 281, 319, 338, 376 } do
		s:prop("ac_unit", EAST - 0.9, 14.2 + (i % 3) * 12, z + 7.6, -90)
	end
	for _, z in { 235.6, 292, 349, 406 } do
		for y = 0, 36, 14.4 do
			s:prop("downpipe", EAST - 0.45, y, z, -90)
		end
	end
	for _, z in { 262, 298, 302, 358 } do
		for y = 0, 36, 14.4 do
			s:prop("downpipe", WEST + 0.45, y, z, 90)
		end
	end
	for z = 206, 446, 60 do
		s:prop("power_pole", -343.6, 0, z, 0, 0.86)
		s:prop("wire_60", -343.6, 0, z + 30, 0, 0.98)
	end
	s:prop("wire_60", -361, 1, 262, 82, 0.72)
	s:prop("wire_60", -361, -2, 318, 97, 0.72)

	-- The roadblock.
	put(s, {
		{ "sandbags", -371, 272, 8 },
		{ "sandbags", -371.4, 270.4, 5, 0.94, 2.4 },
		{ "sandbags", -377, 277, 84, 0.8 },
		{ "sandbags", -350.4, 275, -6 },
		{ "sandbags", -350, 276.6, -9, 0.9, 2.2 },
		{ "barrier_arm", -360, 268, 8 },
		{ "wire_coil", -368, 259, 6 },
		{ "wire_coil", -353, 257, -12 },
		{ "hedgehog", -374, 250, 20 },
		{ "hedgehog", -365.6, 247, 71 },
		{ "hedgehog", -349.4, 246, 40 },
		{ "concrete_barrier", -372, 240, 74 },
		{ "concrete_barrier", -348.4, 236, 96 },
		{ "burning_drum", -365, 281, 0 },
		{ "tent_ridge", -374, 294, 4 },
		{ "search_light", -355.4, 281, 150 },
		{ "wood_crate", -346.6, 283, 14 },
		{ "wood_crate", -346.8, 283.2, 40, 0.85, 2.8 },
		{ "field_cot", -352, 290, 30 },
		{ "pallet", -358, 288, 20 },
		{ "fuel_cans", -368.4, 283, 30 },
		-- The cars that never got through.
		{ "police_car", -368.6, 224, 24 },
		{ "car_estate", -352, 219, -9 },
		{ "luggage", -359, 217, 40 },
		{ "luggage", -357.6, 233, 200 },
		{ "pram", -361.6, 228, 64 },
		{ "spilled_goods", -360.6, 222, 10 },
		{ "spilled_goods", -355.6, 238, 120 },
		{ "carton_pile", -347.4, 226, 80 },
		{ "tyre", -363.4, 236, 10 },
		{ "cone", -364, 212, 0 },
		{ "cone", -358.4, 243, 0 },
		{ "junk_heap", -375, 207, 60 },
		{ "junk_heap", -347, 249, 10 },
		{ "rubble", -376, 232, 0 },
		{ "rubble", -346.6, 212, 90 },
		{ "rubble", -376.6, 256, 200 },
		{ "dumpster", -375.4, 214, 88 },
		{ "tyre_stack", -376, 219.6, 0 },
		{ "plank_loose", -371, 233, 130 },
		{ "stone_heap", -372, 402, 0, 0.8 },
	}, ROAD)
	s:light(-365, 5.4, 281, 20, 0.9, { 255, 150, 70 })
	for i, z in { 222, 226, 230.4 } do
		s:prop(({ "poster_missing", "poster_curfew", "poster_notice" })[i], WEST + 0.09, 5.4 + i * 0.3, z, 90)
	end
	s:prop("paint_who", EAST - 0.09, 5.4, 270.5, -90)
end

-- The living room at the lane's end of the middle block.
local function flat(s: Sketch.Sketch)
	local y = 1.9
	put(s, {
		{ "bookshelf", -412.6, 323.6, 180 },
		{ "torn_curtain", -415.4, 301.9, 0, 0.75, 8.6 },
		{ "radiator", -415.4, 301.5, 0, 1, 0.5 },
		{ "armchair", -422, 306, 60 },
		{ "stove", -408, 304, -40 },
		{ "bucket", -411, 307, 0 },
		{ "candles", -418.6, 311, 0 },
		{ "tin_can", -418, 312.6, 0 },
		{ "tin_can", -416.8, 311, 80 },
		{ "bedroll", -412.6, 312, 40 },
		{ "junk_heap", -422.4, 311, 30, 0.6 },
		{ "luggage", -409, 318, 190 },
		{ "spilled_goods", -416, 316, 70 },
		{ "plank_loose", -420, 313, 20, 0.7 },
		{ "carton_pile", -407, 311.6, 90 },
	}, y)
	for i, p in { { -418, 315 }, { -410, 309 }, { -414, 320 }, { -421, 305 } } do
		s:overlay("dirt", p[1], y + 0.05 + i * 0.01, p[2], 11, 10, "up", i * 77)
	end
	for i, x in { -421, -409, -414 } do
		s:overlay("leak", x, y + 8 - i, 323.3, 7, 7, "north")
	end
	s:light(-418.6, 4.4, 311, 15, 0.8, { 255, 165, 90 })
end

function Lane.dress(s: Sketch.Sketch)
	-- The old lane was cars in a row.
	for i = #s.pieces, 1, -1 do
		local p = s.pieces[i]
		local x, z = p.at[1], p.at[3]
		if p.kind == "prop" and p.at[2] < 1 and x > -378 and x < -345 and z > 190 and z < 400 then
			table.remove(s.pieces, i)
		end
	end
	-- No power in the flat, and an own choice of furniture.
	for i = #s.pieces, 1, -1 do
		local p = s.pieces[i]
		local x, y, z = p.at[1], p.at[2], p.at[3]
		if p.kind == "prop" and x > -425 and x < -405 and z > 301 and z < 325 and y > 1 and y < 14 then
			if p.id == "ceiling_light" then
				p.id = "ceiling_light_dead"
			elseif p.id == "desk" or p.id == "office_chair" then
				table.remove(s.pieces, i)
			end
		end
	end
	for i = #s.lights, 1, -1 do
		local at = s.lights[i].at
		if at[1] > -425 and at[1] < -405 and at[3] > 301 and at[3] < 325 and at[2] < 14 then
			table.remove(s.lights, i)
		end
	end
	s:prop("bus_wreck", -363, ROAD, 336, 24)
	street(s)
	flat(s)
end

return Lane
