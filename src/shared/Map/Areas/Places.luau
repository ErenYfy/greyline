--!strict
-- The small places between the areas: somewhere to run to, a little to find, and
-- one piece of what happened in Halvard at each (the story in Progress/QuestList).
-- Where they lie is in Plan.places. Here everything is counted from a place's middle.
local Dice = require("../Dice")
local Plan = require("../Plan")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

type Build = (s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice, zone: string) -> ()

local EDGE = 16 -- studs of open ground round a pad that belong to the place
local GROUND = -0.2

local OLD: Sketch.Colour = { 142, 130, 114 }
local GREY: Sketch.Colour = { 176, 174, 168 }

-- Many props at once: id, x, z, turn.
local function all(y: Shell.Yard, list: { { any } })
	for _, p in list do
		y.put(p[1], p[2], p[3], p[4], p[5])
	end
end

-- Weeds and bushes round the edge of a pad, so it doesn't look cut out.
local function rim(y: Shell.Yard, r: Dice.Dice, w: number, d: number, count: number)
	for i = 1, count do
		local along, side = r.between(-1, 1), if i % 2 == 0 then 1 else -1
		local x = if i % 4 < 2 then along * w / 2 else side * (w / 2 - r.between(0, 3))
		local z = if i % 4 < 2 then side * (d / 2 - r.between(0, 3)) else along * d / 2
		y.put(if i % 9 == 0 then "shrub" else "weed", x, z, r.between(0, 360))
	end
end

local function dirt(s: Sketch.Sketch, r: Dice.Dice, kinds: { string }, w: number, d: number, count: number)
	for i = 1, count do
		local size = r.between(7, 13)
		s:overlay(
			kinds[(i - 1) % #kinds + 1],
			r.between(-w / 2 + 6, w / 2 - 6),
			GROUND + 0.08 + i * 0.01,
			r.between(-d / 2 + 6, d / 2 - 6),
			size,
			size,
			"up",
			r.between(0, 360)
		)
	end
end

-- Off the logging road into the trees, on the way to the sawmill.
local function wreck(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("truck_box", 4, 2, 38)
	y.put("police_car", -16, -12, 74)
	y.put("rock", 16, 13, 20)
	y.put("log_pile", 18, -10, 60)
	y.put("wood_crate", -6, 12, 25, "crate")
	y.put("carton_pile", -10, 14, 80, "shelf")
	y.put("medical_crate", 15, 2, 100, "medbox")
	all(y, {
		{ "spilled_goods", 1, 14, 10 },
		{ "tyre", -16, 3, 0 },
		{ "luggage", -2, -14, 150 },
		{ "cone", -20, -4, 0 },
	})
	s:overlay("skid", -14, GROUND + 0.2, -4, 6.6, 30, "up", 60)
	s:overlay("oil", 6, GROUND + 0.22, -6, 9, 9, "up")
	dirt(s, r, { "dirt", "leaves" }, 48, 40, 6)
	rim(y, r, 48, 40, 22)
end

-- The club's high seat, over two ways into the forest.
local function stand(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	s:prop("hunting_stand", 0, GROUND, 0)
	s:box("planks", OLD, { -3.3, GROUND + 12.1, -2.9 }, { 3.3, GROUND + 12.28, 2.9 })
	s:climb(0, GROUND, -5.6, 12.8)
	y.loot("weapon", 2.2, 12.6, 1.6, 40)
	y.put("log_pile", -11, 7, 80)
	y.put("rock", 12, -4, 0)
	y.put("rock", 9, 11, 140)
	y.put("board_club", 8, -12, 160)
	y.put("wood_crate", -7, -10, 12, "crate")
	all(y, { { "log_seat", 2, 12, 8 }, { "campfire", -2, 8, 30 } })
	dirt(s, r, { "leaves", "dirt" }, 36, 36, 6)
	rim(y, r, 36, 36, 20)
end

local function hunters(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("tent_ridge", -15, -8, 24)
	y.put("tent_ridge", 1, -14, -8)
	y.put("tarp_shelter", 16, -5, -75)
	y.put("workbench", 17, -5, -80, "tools")
	y.put("medical_crate", 12, 2, 20, "medbox")
	y.put("log_pile", -26, 6, 4)
	y.put("wood_crate", 8, -13, 15, "crate")
	y.put("rock", 21, 15, 50)
	y.put("car_estate", 4, 16, 98)
	y.loot("clothes", -11, 0.4, -1.4, 0)
	all(y, {
		{ "campfire", 0, 1, 0 },
		{ "log_seat", -5, 4, 60 },
		{ "log_seat", 4, 6, -40 },
		{ "bedroll", 16, 3, 0 },
		{ "fish_rack", -21, -1, 80 },
	})
	y.patrol({
		{ -9, 12 },
		{ -20, 16 },
		{ 9, -4 },
		{ -8, -6 },
		{ 20, 9 },
		{ -24, -18 },
		{ 22, -18 },
		{ -8, 20 },
	})
	y.enemy(-14, 12, 0.3)
	s:light(0, 2, 1, 16, 0.6, { 255, 170, 90 })
	dirt(s, r, { "leaves", "dirt" }, 52, 44, 8)
	rim(y, r, 52, 44, 24)
end

-- People from the blocks hid here for a week. They told the way on the wall.
local function barn(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice, zone: string)
	local b = Shell.of(s, zone)({
		x = -22,
		z = -16,
		w = 44,
		d = 28,
		storeys = { 13 },
		base = 0.3,
		skin = { surface = "planks", colour = { 128, 62, 50 }, thick = 0.6 },
		lining = { surface = "planks", colour = { 156, 140, 120 }, thick = 0.4 },
		glass = "steel",
		broken = 0.7,
		inside = "inner_door",
		trim = { 206, 200, 186 },
		ceiling = false,
		lit = 0,
		gable = { rise = 9, surface = "roofing", colour = { 122, 118, 112 }, plain = true },
	})
	b:outer(1, "south", { Shell.gate(15, 29, 11), Shell.window(4, 10) })
	b:outer(1, "north", { Shell.gate(26, 36, 10), Shell.window(8, 14) })
	b:outer(1, "west", { Shell.door(9) })
	b:outer(1, "east", { Shell.window(11, 17) })
	b:put(1, "metal_shelf", 41.8, 21, -90, "shelf")
	b:put(1, "workbench", 6, 2.6, 0, "tools")
	b:put(1, "wood_crate", 4, 24, 20, "crate")
	b:put(1, "log_pile", 39, 7, 0)
	b:put(1, "barrel_pallet", 13.5, 24.4, 10)
	b:loot(1, "clothes", 20, 0.3, 5, 0)
	b:light(1, 22, 14, 30)
	b:close()
	for _, p in
		{
			{ "bedroll", 17, 5, 0 },
			{ "bedroll", 23, 5.4, 12 },
			{ "luggage", 12, 7, 40 },
			{ "pram", 28.5, 23.5, 200 },
		} :: { { any } }
	do
		s:prop(p[1], -22 + p[2], 0.3, -16 + p[3], p[4])
	end
	b:hang("east", "paint_here", 5.6, 6.4, 0.06)
	b:hang("south", "poster_curfew", 13, 5.4, 0.06)
	y.put("hand_cart", 13, 17, 60)
	y.put("oil_drum", -24.6, 6, 0)
	y.put("log_pile", 26, 4, 0)
	y.put("wood_crate", -26, -10, 5, "crate")
	all(y, { { "field_fence_down", -14, 21, 4 }, { "field_fence", 8, 22, 0 }, { "scarecrow", -27, 18, 20 } })
	dirt(s, r, { "dirt", "leaves" }, 60, 14, 4)
	rim(y, r, 64, 52, 26)
end

-- The train of 3:50 stopped here. Nobody was let on.
local function halt(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	s:box("slabs", GREY, { -27, -0.8, -14.5 }, { 27, 2.6, -5 })
	s:box("concrete", { 214, 206, 170 }, { -27, 2.6, -14.4 }, { 27, 2.63, -13.6 }, { solid = false })
	y.steps(-32, -9.5, 7, 2, "east")
	y.steps(32, -9.5, 7, 2, "west")
	y.steps(0, 0, 9, 2, "north")
	y.put("board_halt", -15, -15.6, 180)
	y.put("bus_stop", 14, -8.2, 180, nil, 2.6)
	y.put("bench", -4, -6.6, 180, nil, 2.6)
	y.put("garden_shed", -20, 6, 180, "tools")
	y.put("board_special", 15, 3, 10)
	y.put("concrete_barrier", 2, 8, 8)
	y.put("concrete_barrier", 22, 9, -12)
	y.put("carton_pile", 25, -7, 200, "shelf", 2.6)
	y.loot("clothes", -9, 3.1, -9, 0)
	for _, p in
		{
			{ "luggage", -9, -10, 200 },
			{ "luggage", 6, -9, 170 },
			{ "luggage", 21, -11, 250 },
			{ "pram", -23, -8, 150 },
		}
	do
		y.put(p[1] :: string, p[2] :: number, p[3] :: number, p[4] :: number, nil, 2.6)
	end
	all(y, { { "luggage", 7, 4, 30 }, { "phone_box", -30, 7, 180 }, { "hedgehog", 28, 1, 20 } })
	s:prop("paint_train", -8, 1.25, -4.96, 0, 0.24)
	s:prop("poster_missing", -16.6, 4.4, 1.9, 180)
	s:light(14, 10, -9, 22, 0.7, { 255, 226, 180 })
	s:overlay("crack0", -12, 2.66, -10, 8, 8, "up", 40)
	s:overlay("leaves", 8, 2.66, -9, 8, 8, "up", 10)
	dirt(s, r, { "dirt", "leaves", "crack1" }, 60, 26, 6)
	rim(y, r, 68, 34, 20)
end

-- Somebody who left before the others, and never went back for the pot.
local function camp(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("tent_ridge", 11, -10, 40)
	y.put("tarp_shelter", -10, -8, 15)
	y.put("wood_crate", -11, -9, 20, "crate")
	y.put("barrel_pallet", -16, -4, 0)
	y.put("log_pile", 16, 6, 85)
	y.put("car_saloon", -4, 14, 70)
	y.put("rock", -19, 12, 0)
	y.loot("kitchen", 2.6, 0.3, 2, 0)
	y.loot("clothes", 8, 0.4, -4, 0)
	all(y, {
		{ "campfire", 1, -1, 60 },
		{ "log_seat", 6, 2, 80 },
		{ "bedroll", -7, -9, 10 },
		{ "fish_rack", 20, -4, 100 },
		{ "luggage", -13, 13, 20 },
	})
	dirt(s, r, { "leaves", "dirt" }, 48, 44, 8)
	rim(y, r, 48, 44, 22)
end

-- What the works didn't want to pay for, and the board that says whose land it is.
local function drums(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("drum_heap", -9, -8, 10)
	y.put("drum_heap", 9, 3, 200)
	y.put("barrel_pallet", 1, -14, 20)
	y.put("barrel_pallet", 16, -9, 0)
	y.put("truck_tanker", -13, 9, 78)
	y.put("wood_crate", 18, 12, 30, "crate")
	y.put("tool_cabinet", -20, -10, 90, "tools")
	y.put("board_dump", 2, 19, 0)
	y.put("board_sold", 21, 2, 60)
	all(y, { { "oil_drum", 7, 13, 0 }, { "oil_drum", 1, -7, 0 }, { "field_fence_down", -12, 20, 0 } })
	s:overlay("oil", 8, GROUND + 0.3, -3, 13, 13, "up")
	s:overlay("oil", -6, GROUND + 0.31, -3, 12, 12, "up", 70)
	dirt(s, r, { "oil", "dirt" }, 48, 44, 7)
	rim(y, r, 48, 44, 10)
end

local function farm(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice, zone: string)
	local b = Shell.of(s, zone)({
		x = -34,
		z = -26,
		w = 32,
		d = 24,
		storeys = { 11 },
		base = 0.5,
		skin = { surface = "plaster", colour = { 214, 204, 180 }, thick = 0.7 },
		lining = { surface = "plaster", colour = { 204, 200, 186 }, thick = 0.4 },
		glass = "house",
		broken = 0.5,
		floor = "planks",
		front = "house_door",
		inside = "inner_door",
		lit = 0.3,
		gable = { rise = 8, surface = "rooftile" },
	})
	b:outer(1, "south", { Shell.door(12), Shell.window(20, 28) })
	b:outer(1, "north", { Shell.door(24), Shell.window(5, 13) })
	b:outer(1, "west", { Shell.window(8, 14) })
	b:outer(1, "east", { Shell.window(9, 15) })
	b:inner(1, "z", 17, 1.1, 22.9, { Shell.door(12) })
	b:put(1, "kitchen_counter", 25, 21, 180, "kitchen")
	b:put(1, "kitchen_range", 28.6, 6.6, -90)
	b:put(1, "bed", 4.2, 6, 0)
	b:put(1, "wardrobe", 10.8, 2.4, 0, "clothes")
	b:put(1, "wall_shelf", 2, 18, 90)
	b:loot(1, "medical", 6, 0.4, 17, 0)
	b:patrol(1, 21, 13)
	b:patrol(1, 12, 15)
	b:light(1, 24, 12, 20)
	b:close()
	b:hang("east", "paint_who", 12, 9.6, 0.06)
	y.steps(-22, 0.4, 7, 1, "north")
	y.steps(-10, -28.4, 7, 1, "south")
	y.put("garden_shed", 26, -20, -20, "tools")
	y.put("truck_box", 24, 14, 200)
	y.put("log_stack", 2, 20, 90)
	y.put("wood_crate", 5, -20, 10, "crate")
	y.put("fuel_tank", 14, -23, 0)
	y.put("hand_cart", -12, 12, 110)
	y.put("oil_drum", -30, 2, 0)
	y.put("log_pile", -30, 14, 5)
	all(y, {
		{ "beehive", -35, 23, 0 },
		{ "beehive", -30.6, 24.6, 14 },
		{ "beehive", -26, 23, -8 },
		{ "scarecrow", 33, 1, 250 },
		{ "field_fence", -16, 28.6, 0 },
		{ "field_fence_down", 3, 28.6, 0 },
		{ "field_fence", 22, 28.6, 0 },
		{ "tyre_stack", 34, 26, 0 },
	})
	y.patrol({ { 6, 2 }, { 14, -8 }, { -20, 22 }, { 14, 26 }, { 34, -10 }, { 0, -8 }, { -36, 8 }, { 12, 8 } })
	y.enemy(8, 4, 0.35)
	dirt(s, r, { "dirt", "leaves", "oil" }, 76, 40, 9)
	rim(y, r, 76, 60, 34)
end

-- They stood here for a night because the gate at the south was shut.
local function queue(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("car_estate", -21, -2, 60)
	y.put("car_saloon", -7, 8, 57)
	y.put("car_estate", 9, 13, 64)
	y.put("bus_wreck", 4, -8, 58)
	y.put("medical_crate", -18, 9, 30, "medbox")
	y.put("carton_pile", 21, 14, 60, "shelf")
	y.put("board_road", -26, 11, 240)
	y.loot("clothes", 1, 0.4, 14, 0)
	all(y, {
		{ "luggage", -20, 13, 0 },
		{ "luggage", 2, 13, 100 },
		{ "pram", -15, 13.4, 60 },
		{ "luggage", 17, 2, 200 },
		{ "campfire", -8, 15.4, 0 },
	})
	dirt(s, r, { "dirt", "leaves", "oil" }, 40, 20, 5)
	rim(y, r, 60, 34, 8)
end

-- The papers said thirty-one.
local function graves(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	local kinds = { "grave_a", "grave_b", "grave_c", "grave_a", "grave_c", "grave_b", "grave_c" }
	local n = 0
	for row = 0, 4 do
		for i = 0, 8 do
			local x, z = -30 + i * 5.6, -24 + row * 10
			n += 1
			if row == 4 and i > 5 or row == 2 and (i == 4 or i == 5) then
				continue
			end
			y.put(
				kinds[n % #kinds + 1],
				x + r.between(-0.4, 0.4),
				z + r.between(-0.5, 0.5),
				180 + r.between(-5, 5)
			)
		end
	end
	y.put("grave_open", 5, 16, 180)
	y.put("grave_open", 12, 16, 176)
	y.put("wreath", -7.4, -1, 0, nil, GROUND)
	y.put("brick_wall", -20, -31, 0)
	y.put("rock", -36, 4, 0)
	y.put("rock", -37, 27, 80)
	y.put("army_tent", 28, -20, -90)
	y.put("hand_cart", 27, 0, 200)
	y.put("wood_crate", 30, -20, -90, "crate")
	y.put("concrete_barrier", 23, 12, 70)
	y.put("log_pile", 32, 18, 0)
	y.put("board_burial", 6, 29, 6)
	y.loot("tools", 18, 0.4, 19, 0)
	all(y, { { "stretcher", 22, -9, 60 }, { "stretcher", 27, -8, 84 }, { "field_fence", -24, 31, 0 } })
	s:prop("note_tally", 6.6, 5.2, 29.34, 186)
	dirt(s, r, { "dirt" }, 70, 60, 8)
	rim(y, r, 76, 64, 30)
end

-- Where the boat went from, the night before.
local function fishers(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("garden_shed", -13, -10, 20, "tools")
	y.put("rowboat", 10, 8, 70)
	y.put("fish_traps", 17, -4, 20)
	y.put("net_rack", 2, -14, 0)
	y.put("fish_box_pile", -18, 5, 80)
	y.put("wood_crate", -3, -4, 30, "crate")
	y.put("log_pile", 20, -13, 40)
	y.put("rock", -21, 14, 0)
	all(y, {
		{ "fish_rack", -6, 12, 15 },
		{ "campfire", 5, -3, 20 },
		{ "log_seat", 9, -6, -40 },
		{ "signal_lamp", 19, 15, 0 },
		{ "buoys", -14, 15, 0 },
		{ "rope_coils", 14, 14, 0 },
	})
	s:prop("note_boat", -11.55, 5, -5.95, 20)
	s:light(20.3, 5.7, 15, 14, 0.8, { 255, 80, 60 })
	dirt(s, r, { "dirt", "leaves" }, 52, 40, 6)
	rim(y, r, 52, 40, 24)
end

-- The army said people would be taken out from here. They were counted, and that was all.
local function reception(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	for i, x in { -30, -10, 10 } do
		y.put("army_tent", x, -18, 0)
		for _, side in { -4.4, 0.4, 5 } do
			if (i + side) % 3 ~= 0 then
				y.put("hospital_bed", x + side, -19, 180)
			end
		end
	end
	y.loot("medical", -28, 0.4, -9, 0)
	y.loot("medical", 14, 0.4, -9, 0)
	y.put("medical_crate", -20, -13, 0, "medbox")
	y.put("medical_crate", 20, -20, -90, "medbox")
	y.put("generator", 33, -20, 90)
	y.put("field_toilet", 37, -4, -90)
	y.put("field_toilet", 37, 2, -90)
	y.put("canteen_table", 6, 8, 90)
	y.put("wood_crate", 14, 4, 15, "crate")
	y.put("bus_wreck", -19, 11, 84)
	y.put("concrete_barrier", 22, 16, 10)
	y.put("concrete_barrier", 32, 16, -6)
	y.put("concrete_barrier", -2, 22, 0)
	y.put("board_camp", 12, 25, 0)
	y.put("search_light", 28, 8, 200)
	for _, x in { -36, -25.6, -15.2 } do
		y.put("mesh_fence", x, 26, 0)
	end
	for _, z in { -24, -13.6, 7.2, 17.6 } do
		y.put("mesh_fence", -41.2, z, 90)
	end
	all(y, {
		{ "luggage", -4, -4, 20 },
		{ "luggage", -13, 2, 110 },
		{ "luggage", 26, 22, 70 },
		{ "stretcher", -20, -4, 95 },
		{ "stretcher", 24, -8, 10 },
		{ "wire_coil", -34, 28, 0 },
		{ "pram", 9, 16, 220 },
		{ "field_fence_down", 32, 27, 0 },
	})
	s:prop("poster_missing", 35.06, 4.6, 2, -90, 0.9)
	s:light(-10, 7, -18, 22, 0.8, { 255, 226, 180 })
	y.patrol({
		{ -20, 2 },
		{ 0, 0 },
		{ 14, 14 },
		{ 28, -2 },
		{ -10, 20 },
		{ -38, 0 },
		{ 24, 26 },
		{ 26, -12 },
	})
	y.enemy(4, -2, 0.4)
	dirt(s, r, { "dirt", "leaves" }, 80, 50, 12)
	rim(y, r, 84, 60, 26)
end

local function cache(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("boat_stand", -9, -4, 20)
	y.put("tarp_shelter", 9, -8, 5)
	y.put("wood_crate", 7, -9, 10, "crate")
	y.put("wood_crate", 11.4, -8.6, -14, "crate")
	y.put("fish_box_pile", 14, 3, 40)
	y.put("oil_drum", 4, 4, 0)
	y.put("log_pile", -14, 13, 70)
	y.put("rock", 17, 14, 30)
	y.loot("weapon", 9, 0.4, -4.6, 20)
	all(y, { { "bedroll", 5, 12, 80 }, { "rope_coils", -1, 9, 0 }, { "signal_lamp", 1, -17, 60 } })
	dirt(s, r, { "leaves", "dirt" }, 44, 40, 6)
	rim(y, r, 44, 40, 26)
end

local function line(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("army_tent", -20, 4, 180)
	y.put("gun_crate", -20, 7, 180, "gunbox")
	y.put("medical_crate", -14, 12, 160, "medbox")
	y.put("sandbags", -12, -15, 0)
	y.put("sandbags", 6, -16, 0)
	y.put("sandbags", 23, -13, -20)
	y.put("concrete_barrier", 14, 2, 90)
	y.put("concrete_barrier", 0, 6, 0)
	y.put("search_light", 15, -14, 180)
	y.put("search_light", -26, -15, 160)
	y.put("car_estate", 26, 12, 30)
	y.put("wood_crate", 6, 14, 0, "crate")
	y.put("generator", -30, 16, 0)
	y.put("board_line", -2, -21, 180)
	y.loot("weapon", 6, 0.4, -12, 0)
	all(y, {
		{ "hedgehog", -20, -22, 0 },
		{ "hedgehog", 14, -22, 50 },
		{ "wire_coil", 28, -21, 0 },
		{ "wire_coil", -33, -21, 0 },
		{ "fire_drum", 4, 0, 0 },
		{ "bench", 7, 5.2, 0 },
	})
	y.patrol({ { -4, -8 }, { 20, -4 }, { -10, 2 }, { 20, 16 }, { -6, 18 }, { 32, 2 }, { -32, 6 }, { 10, 20 } })
	y.enemy(-4, -3, 0.45)
	dirt(s, r, { "dirt", "leaves" }, 72, 48, 9)
	rim(y, r, 72, 48, 24)
end

-- Old Brandt's siren. Somebody had been at the wire.
local function siren(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("siren_mast", 0, -2, 0)
	y.put("garden_shed", 10, -6, -90, "tools")
	y.put("concrete_barrier", -7, 7, 12)
	y.put("rock", -12, -8, 0)
	y.put("bench", 6, 7, 0)
	y.put("tool_cabinet", -5, -7, 0, "tools")
	y.put("wreath", -3, 3.4, 0)
	s:prop("note_log", 5.98, 4.8, -4, -90)
	s:prop("poster_drill", 5.98, 4.9, -7.6, -90)
	rim(y, r, 36, 28, 18)
end

local function gardens(s: Sketch.Sketch, y: Shell.Yard, r: Dice.Dice)
	y.put("garden_shed", -25, -18, 12, "tools")
	y.put("garden_shed", 2, -20, -4, "shelf")
	y.put("garden_shed", 26, -14, -90, "tools")
	for _, p in { { -24, 0 }, { -8, -3 }, { 9, -4 }, { -24, 13 }, { -7, 11 }, { 24, 13 } } do
		y.put("garden_bed", p[1], p[2], r.between(-3, 3))
	end
	y.put("fuel_tank", 12, 14, 90)
	y.put("wood_crate", -13, -19, 10, "crate")
	y.put("log_pile", 14, -20, 80)
	y.put("oil_drum", 31, -5, 0)
	y.put("concrete_barrier", 0, 4, 90)
	y.put("board_plots", 1, 22, 0)
	y.put("board_soil", -15.4, 7, 0)
	y.loot("kitchen", 12, 0.4, 3, 0)
	all(y, {
		{ "beehive", 22, 0, 0 },
		{ "beehive", 26, 1, 8 },
		{ "scarecrow", -16, 1, 30 },
		{ "field_fence", -24, 25, 0 },
		{ "field_fence_down", 20, 25, 0 },
		{ "bench", -3, -12, 0 },
	})
	s:prop("note_soup", 2.8, 5, -15.9, -4)
	dirt(s, r, { "dirt" }, 60, 44, 6)
	rim(y, r, 68, 52, 30)
end

-- In a fixed order, so the map comes out the same every time.
local LIST: { { any } } = {
	{ "wreck", "Logging road wreck", wreck },
	{ "stand", "Hunting stand", stand },
	{ "hunters", "Hunters' camp", hunters },
	{ "barn", "Red barn", barn },
	{ "halt", "North halt", halt },
	{ "camp", "Forest camp", camp },
	{ "drums", "Dumped drums", drums },
	{ "farm", "Field farm", farm },
	{ "queue", "Cars on the south road", queue },
	{ "graves", "Burial ground", graves },
	{ "fishers", "Fishing hut", fishers },
	{ "reception", "Evacuation point", reception },
	{ "cache", "Smugglers' cache", cache },
	{ "line", "South line", line },
	{ "siren", "Siren", siren },
	{ "gardens", "Elm Court gardens", gardens },
}

local Places = {}

for i, entry in LIST do
	local spot = Plan.places[entry[1]]
	local zone, build = entry[2] :: string, entry[3] :: Build
	local w, d = spot.w / 2 + EDGE, spot.d / 2 + EDGE
	table.insert(Places, {
		zone = zone,
		bounds = { x0 = spot.x - w, z0 = spot.z - d, x1 = spot.x + w, z1 = spot.z + d },
		middle = { spot.x, spot.z },
		build = function(): Sketch.Sketch
			local s = Sketch.new(spot.x, spot.y or 0, spot.z)
			build(s, Shell.yard(s, zone), Dice(300 + i), zone)
			return s
		end,
	})
end

return Places
