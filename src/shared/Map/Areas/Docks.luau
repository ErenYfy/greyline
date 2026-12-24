--!strict
-- The quay on the canal's north bank: a fish hall, the boat shed with its cage,
-- four piers, and two barges moored across the water as the second way over.
local Bank = require("../Bank")
local Dice = require("../Dice")
local Hall = require("../Hall")
local Shell = require("../Shell")
local Sketch = require("../Sketch")
local Stories = require("../Stories")

local ZONE = "Docks"
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local SHEET: Sketch.Skin = { surface = "ribbed", colour = { 156, 88, 70 }, thick = 0.6 }
local BRICK: Sketch.Skin = { surface = "brick", colour = { 172, 128, 108 }, thick = 0.6 }
local BARE: Sketch.Skin = { surface = "concrete", colour = { 196, 196, 190 }, thick = 0.4 }
local TILES: Sketch.Colour = { 214, 220, 216 }
local WATER, PAVED = -9, 0.14

local FISH: Hall.Roof = { x = -530, z = 522, w = 230, d = 58, high = 20 }
local BOATS: Hall.Roof = { x = -460, z = 600, w = 240, d = 48, high = 24 }

type New = (Shell.Options) -> Shell.Shell

local function fishHall(new: New)
	local b = new({
		x = FISH.x,
		z = FISH.z,
		w = FISH.w,
		d = FISH.d,
		storeys = { 20 },
		skin = BRICK,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "north", holes(gate(40, 54), gate(150, 164), windows(2, 228, 9, 9, 10, 16)))
	b:outer(1, "south", holes(gate(76, 90), door(130), gate(186, 200), windows(2, 228, 9, 9, 10, 16)))
	b:outer(1, "west", holes(door(28, 7)))
	b:outer(1, "east", holes(door(16)))
	b:inner(1, "z", 70, 1, 57, { gate(22, 34, 10) }, 14)
	b:inner(1, "z", 170, 1, 57, { gate(30, 42, 10) }, 14)
	b:inner(1, "x", 26, 170.4, 229, { door(186), door(220) }, 14)
	b:paint(1, { 70.4, 1, 169.6, 57 }, TILES, 7, "tiles")
	b:paint(1, { 1, 1, 69.6, 57 }, { 96, 118, 116 }, 5)
	b:paint(1, { 170.4, 1, 229, 25.6 }, { 118, 132, 112 }, 4.6)
	for _, x in { 88, 112, 136 } do
		b:put(1, "sorting_table", x, 22, 0, if x == 112 then "kitchen" else nil)
		b:put(1, "sorting_table", x, 42, 0, if x == 88 then "tools" else nil)
	end
	b:put(1, "fish_boxes", 12, 12, 0, "kitchen")
	b:put(1, "fish_boxes", 28, 12, 0)
	b:put(1, "ice_chest", 60, 4, 0, "kitchen")
	b:put(1, "wood_crate", 14, 48, 20, "crate")
	b:put(1, "forklift", 50, 40, 20)
	b:put(1, "fish_boxes", 158, 50, 0)
	b:put(1, "desk", 200, 10, 0, "shelf")
	b:put(1, "filing_cabinet", 226, 6, -90, "shelf")
	b:put(1, "medical_crate", 178, 3, 0, "medbox")
	b:put(1, "metal_shelf", 180, 55, 180, "tools")
	b:put(1, "wood_crate", 218, 50, 0, "crate")
	-- The working side of it: ice, scales, water.
	b:put(1, "ice_machine", 82, 3.7, 0)
	b:put(1, "wash_trough", 102, 2.1, 0)
	b:put(1, "platform_scale", 128, 6, 0)
	b:put(1, "fish_box_pile", 140, 8, 20)
	b:put(1, "fish_box_pile", 76, 50, -70)
	b:put(1, "fish_box", 99, 24, 80)
	b:put(1, "fish_box", 124, 40, 12)
	b:put(1, "fish_box", 146, 26, -30)
	b:put(1, "net_rack", 40, 55, 180)
	b:put(1, "office_chair", 201, 14.4, 160)
	b:put(1, "locker_row", 211, 28, 0)
	for _, p in { { 34, 28 }, { 80, 32 }, { 124, 32 }, { 160, 32 }, { 200, 40 }, { 212, 18 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 210, 40, 0.35)
	Hall.trusses(b.s, FISH, "z", Hall.steps(13, 220, 23))
	Hall.skylights(b, FISH, 0, { { 36, 29 }, { 94, 29 }, { 140, 29 } })
	Hall.lamps(b.s, FISH, 15.4, 48, {
		{ 24, 20 },
		{ 52, 40, "dead" },
		{ 88, 14 },
		{ 88, 42 },
		{ 124, 14, "dead" },
		{ 124, 42 },
		{ 156, 28 },
		{ 186, 42 },
		{ 214, 44, "dead" },
		{ 186, 14 },
		{ 214, 14 },
	})
	Hall.outside(b.s, FISH)
	b:hang("north", "sign_fish_hall", 102, 19.3)
	b:hang("south", "sign_fish_hall", 112, 19.3)
	b:close()

	-- Everything here is flat on a wall or let into the floor.
	local s, y = b.s, b:level(1)
	local x0, z0 = FISH.x, FISH.z
	for x = 80, 158, 12 do
		s:prop("floor_gutter", x0 + x, y, z0 + 32)
	end
	for _, p in
		{
			{ "auction_board", 70.42, 7, 11, 90 },
			{ "apron_hooks", 69.58, 0, 45, -90 },
			{ "hose_reel", 169.58, 6, 14, -90 },
			{ "hose_reel", 70.42, 6, 48, 90 },
			{ "torn_curtain", 70, 10, 28, 90 },
			{ "torn_curtain", 170, 10, 36, 90 },
			{ "wall_clock", 206, 9, 1.1, 0 },
			{ "poster_notice", 192, 6, 1.1, 0 },
			{ "fire_extinguisher", 169.58, 4, 26, -90 },
			{ "fire_extinguisher", 1.1, 4, 36, 90 },
		} :: { { any } }
	do
		s:prop(p[1], x0 + p[2], y + p[3], z0 + p[4], p[5])
	end
	for x = 14, 62, 24 do
		s:prop("wall_pipes", x0 + x, y + 17.5, z0 + 1)
	end
	local r = Dice(61)
	Hall.strew(s, r, { "dirt", "splash", "oil" }, x0 + 72, z0 + 2, x0 + 168, z0 + 56, 16, y + 0.02)
	Hall.strew(s, r, { "dirt", "oil", "crack1" }, x0 + 2, z0 + 2, x0 + 68, z0 + 56, 9, y + 0.02)
end

local function boatShed(new: New)
	local b = new({
		x = BOATS.x,
		z = BOATS.z,
		w = BOATS.w,
		d = BOATS.d,
		storeys = { 24 },
		skin = SHEET,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		ceiling = false,
		bands = false,
		trim = { 196, 196, 188 },
	})
	b:outer(1, "south", holes(gate(28, 48, 16), gate(100, 120, 16), door(160), gate(196, 214, 14)))
	b:outer(1, "north", holes(door(70), gate(150, 164), windows(2, 238, 9, 9, 12, 18)))
	b:outer(1, "west", holes(door(24), Shell.window(5, 14, 15, 21), Shell.window(34, 43, 15, 21)))
	b:outer(1, "east", holes(door(38)))
	b:inner(1, "z", 136, 1, 47, { door(12), door(38) }, 14)
	-- The cage: wire you can see and shoot through, one locked gate.
	local y, x0, z0 = b:level(1), BOATS.x, BOATS.z
	for _, wall in
		{
			{ 176, 1, 176.4, 26, 0 },
			{ 176, 26, 200, 26.4, 0 },
			{ 200, 26, 204.4, 26.4, 8 },
			{ 204.4, 26, 239, 26.4, 0 },
		}
	do
		b.s:box(
			"steel",
			{ 140, 144, 146 },
			{ x0 + wall[1], y + wall[5], z0 + wall[2] },
			{ x0 + wall[3], y + 11, z0 + wall[4] },
			{ clear = 1 }
		)
	end
	for i = 0, 2 do
		b.s:prop("cage_panel", x0 + 176.2, y, z0 + 5.2 + i * 8.33, 90)
		b.s:prop("cage_panel", x0 + 180.3 + i * 7.77, y, z0 + 26.2)
	end
	for i = 0, 3 do
		b.s:prop("cage_panel_wide", x0 + 208.7 + i * 8.65, y, z0 + 26.2)
	end
	b.s:prop("cage_lintel", x0 + 202.2, y, z0 + 26.2)
	b.s:prop("cage_notice", x0 + 196, y + 5.6, z0 + 26.4)
	b:locked(1, "key_dock_cage", 202.2, 26)
	b:put(1, "gun_crate", 190, 3.4, 0, "gunbox")
	b:put(1, "gun_crate", 206, 3.4, 0, "gunbox")
	b:put(1, "safe", 236, 8, -90, "safe")
	b:put(1, "metal_shelf", 226, 3, 0, "shelf")
	b:put(1, "wood_crate", 180, 20, 0, "crate")
	b:put(1, "outboard_rack", 226, 21, 180)
	b:put(1, "boat_stand", 38, 22, 180)
	b:put(1, "boat_stand_open", 110, 22, 180)
	b:put(1, "workbench", 74, 45, 180, "tools")
	b:put(1, "tool_cabinet", 90, 45.6, 180, "tools")
	b:put(1, "metal_shelf", 60, 3, 0, "tools")
	b:put(1, "outboard_rack", 92, 4, 0)
	b:put(1, "barrel_pallet", 80, 14, 0)
	b:put(1, "wood_crate", 12, 6, 0, "crate")
	b:put(1, "locker_row", 144, 3.4, 0, "clothes")
	b:put(1, "boat_stand", 156, 30, 90)
	b:put(1, "anchor", 124, 44, 10)
	b:deck(1, 12, 1, 1, 22, 47)
	b:flight(1, 0, 12, 37.6, 44, 5, "west")
	b:rail(1, 12, 21.9, 1, 21.9, 41.4)
	for _, z in { 12, 34 } do -- the gallery stands on these
		b.s:box(
			"steel",
			{ 104, 110, 110 },
			{ x0 + 21, y, z0 + z - 0.4 },
			{ x0 + 21.8, y + 11.6, z0 + z + 0.4 }
		)
	end
	b:loot(1, "weapon", 8, 12.1, 24, 60)
	b:put(1, "workbench", 128, 3, 0, "tools")
	b:quest(1, "docks", 128, 4.5, 3)
	for _, p in { { 28, 34 }, { 74, 32 }, { 128, 30 }, { 146, 14 }, { 184, 36 }, { 224, 36 } } do
		b:patrol(1, p[1], p[2])
	end
	-- The Ferryman runs his trade from here; a marksman sits at the gallery's window.
	b:enemy(1, 58, 28, 1, "ferryman")
	b:enemy(1, 218, 37, 0.4)
	b.s:mark("EnemySpawn", x0 + 9, y + 12, z0 + 10, { Zone = ZONE, Danger = 0.5, Kind = "lookout" }, -90)
	Hall.trusses(b.s, BOATS, "z", Hall.steps(14, 230, 24))
	Hall.skylights(b, BOATS, 0, { { 50, 24 }, { 98, 24 }, { 194, 34 } })
	Hall.lamps(b.s, BOATS, 19, 60, {
		{ 32, 14 },
		{ 56, 36 },
		{ 92, 24 },
		{ 124, 34, "dead" },
		{ 156, 14 },
		{ 164, 40 },
		{ 190, 14 },
		{ 222, 12 },
		{ 216, 38, "dead" },
	})
	Hall.outside(b.s, BOATS)
	b:hang("south", "sign_boat_yard", 74, 21.8)
	b:close()

	local s = b.s
	for _, p in
		{
			{ "chain_hoist", 74, 19.4, 24, 0 },
			{ "oar_rack", 48, 6.4, 1, 0 },
			{ "oar_rack", 135.58, 6.4, 25, -90 },
			{ "tool_board", 74, 6.8, 46.8, 180 },
			{ "tool_board", 128, 6.8, 1.2, 0 },
			{ "paint_tins", 30, 0, 14, 40 },
			{ "paint_tins", 101, 0, 30, 200 },
			{ "rope_coils", 6, 0, 32, 0 },
			{ "rope_coils", 140, 0, 44, 90 },
			{ "buoys", 6, 0, 41, 20 },
			{ "life_ring", 60, 7.4, 46.9, 180 },
			{ "fire_extinguisher", 135.58, 4, 18, -90 },
			{ "carton_pile", 186, 0, 10, 40 },
			{ "wall_clock", 100, 10, 1.1, 0 },
		} :: { { any } }
	do
		s:prop(p[1], x0 + p[2], y + p[3], z0 + p[4], p[5])
	end
	local r = Dice(62)
	Hall.strew(s, r, { "dirt", "dirt", "oil", "crack1" }, x0 + 2, z0 + 2, x0 + 134, z0 + 46, 14, y + 0.02)
	Hall.strew(s, r, { "dirt", "oil" }, x0 + 138, z0 + 2, x0 + 238, z0 + 46, 9, y + 0.02)
end

local PIERS = { -440, -381, -320, -260 }

local function water(s: Sketch.Sketch, y: Shell.Yard)
	for _, x in PIERS do
		-- What you stand on; the planks and the piles round it are the model.
		s:box("planks", { 118, 106, 90 }, { x - 7.8, -0.9, 662 }, { x + 7.8, -0.08, 689.9 })
		for _, dx in { -7, 7 } do
			for _, z in { 668, 687 } do
				s:box(
					"bark",
					{ 120, 104, 86 },
					{ x + dx - 0.5, -18, z - 0.5 },
					{ x + dx + 0.5, 2.5, z + 0.5 }
				)
			end
		end
		s:prop("pier", x, 0, 676)
	end
	-- Two barges end to end reach the far bank. Low sides, no roof: a risky way over.
	s:box("rust", { 150, 132, 124 }, { -391.9, -13, 690.5 }, { -370.1, -0.02, 751.9 })
	for _, x in { -391.9, -370.6 } do
		s:box("rust", { 150, 132, 124 }, { x, 0, 694 }, { x + 0.5, 3, 748 })
	end
	s:prop("pontoon", -381, 0, 705.7)
	s:prop("pontoon", -381, 0, 736.6, 180)
	y.put("container_grey", -386, 712, 0, nil, 0.05)
	y.put("wood_crate", -374.4, 734, 0, "crate", 0.05)
	y.put("rope_coils", -384, 742, 30, nil, 0.05)
	s:box("planks", { 118, 106, 90 }, { -385.8, -0.8, 750.9 }, { -376.2, -0.1, 762 })
	s:prop("gangway", -381, 0.05, 756.4)
	-- The barge that sometimes leaves lies along the south bank.
	y.put("motor_barge", -333, 734.6, 180, nil, WATER)
	s:box("planks", { 118, 106, 90 }, { -318.8, -0.8, 745.6 }, { -309.2, -0.1, 757.4 })
	s:prop("gangway", -314, 0.05, 751.6)
	-- Two more boats, for cover on the water side.
	y.put("motor_boat", -424, 676.5, 180, nil, WATER)
	y.put("motor_boat", -300, 678, 4, nil, WATER)
	y.put("sunk_boat", -562, 669, 40, nil, WATER - 0.4)
	for _, l in { { -431, 659.5, 48 }, { -418, 659.5, -48 }, { -307, 659.5, 40 }, { -293, 659.5, -36 } } do
		s:prop("mooring_line", l[1], 0.2, l[2], l[3], 0.56)
	end
	-- Ladders out of the water.
	for _, x in { -500, -410, -290, -216 } do
		s:climb(x, -14, 663, 15)
		s:prop("quay_ladder", x, 0.14, 662)
	end
	for _, x in { -536, -480, -462, -398, -352, -334, -274, -240, -205 } do
		s:prop("quay_fender", x, 0.05, 662)
	end
	for _, x in { -530, -484, -431, -418, -362, -336, -307, -293, -240, -210 } do
		y.put("mooring_bollard", x, 659.5)
	end
	-- The quay's edge, in cut stone with a worn yellow line.
	s:box("concrete", { 204, 202, 194 }, { -550, 0.1, 660.9 }, { -200, 0.2, 662.15 })
	s:overlay("yellow", -375, 0.15, 657.4, 350, 0.6, "up")
	-- The far landing.
	y.row("jersey_barrier", -388, 790, -372, 790, 2)
	y.put("wood_crate", -326, 776, 15, "crate")
	y.put("garden_shed", -318, 794, 180, "tools")
	y.put("landing_board", -340, 764, 20)
	y.put("deep_water_sign", -396, 764, 180)
	y.put("rowboat", -362, 798, 70)
	y.put("fish_traps", -328, 766, 30)
	y.put("oil_drum", -310, 779)
	y.put("oil_drum", -312.4, 780, 40)
	y.put("street_lamp", -352, 796, 180)
	s:light(-352, 20, 793, 46, 1, { 255, 226, 186 })
end

local function clutter(s: Sketch.Sketch, y: Shell.Yard)
	y.put("dock_board", -282, 517, 180)
	for _, m in
		{ { -454, 655, 180 }, { -546, 652, 180 }, { -214, 604, 0 }, { -204, 657, 180 }, { -305, 584, 0 } }
	do
		y.put("flood_mast", m[1], m[2], m[3])
		s:light(m[1], 39, m[2], 60, 1, { 255, 236, 204 })
	end
	for _, p in
		{
			{ "lifebuoy_post", -372, 657, 0 },
			{ "lifebuoy_post", -250, 657, 0 },
			{ "lifebuoy_post", -506, 657, 0 },
			{ "fish_traps", -444, 654.5, 15 },
			{ "fish_traps", -276, 651.4, 80 },
			{ "fish_box_pile", -312, 651.6, 8 },
			{ "fish_box_pile", -488, 583.4, -10 },
			{ "fish_box", -411, 651, 30 },
			{ "fish_box", -363, 586, 75 },
			{ "buoys", -231, 650.6, 0 },
			{ "buoys", -546, 634, 60 },
			{ "anchor", -207, 640, 60 },
			{ "rowboat", -205.6, 611, 8 },
			{ "rowboat", -545, 658, 90 },
			{ "rope_coils", -524, 654, 20 },
			{ "rope_coils", -390, 656, 100 },
			{ "cable_reel", -466, 606, 20 },
			{ "cable_reel", -548, 619, 90 },
			{ "pallet", -470, 583, 6 },
			{ "pallet", -412, 583, 0 },
			{ "pallet", -222, 584, 30 },
			{ "oil_drum", -464, 616 },
			{ "oil_drum", -463.6, 618.6, 50 },
			{ "oil_drum", -296, 526, 0 },
			{ "tyre_stack", -548, 612 },
			{ "tyre_stack", -204, 552 },
			{ "tyre", -207, 554, 10 },
			{ "ac_unit", -505, 581.6, 0 },
			{ "ac_unit", -500, 519.6, 180 },
			{ "bin", -324, 583, 0 },
			{ "bin", -297.6, 545, 90 },
			{ "cone", -242, 566 },
			{ "cone", -236, 570, 40 },
			{ "carton_pile", -396, 583, 10 },
			{ "concrete_barrier", -250, 517, 6 },
			{ "concrete_barrier", -238, 516, -4 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4])
	end
	s:prop("pallet", -412, 0.78, 583, 14)
	s:prop("fish_box", -412, 1.4, 583, 80)
	for _, x in { -324, -436 } do -- what the boats leave on the piers
		s:prop("fish_box", x, 0.05, 681, 60)
	end
	s:prop("rope_coils", -264, 0.05, 672, 0)
	s:prop("fish_traps", -258, 0.05, 683, 20)
end

local function quay(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
	y.pave("concrete", -550, 581, -200, 599)
	y.pave("concrete", -550, 599, -461, 662)
	y.pave("concrete", -219, 599, -200, 662)
	y.pave("concrete", -461, 648.1, -219, 662)
	y.pave("asphalt", -299, 520, -200, 581)
	-- The quay stands on the bank and drops straight into the water.
	s:box("concrete", { 176, 174, 168 }, { -550, -18, 648 }, { -200, -0.6, 662 })
	water(s, y)
	-- Cranes, stacks and things on the quay.
	y.put("quay_crane", -480, 640, 0)
	for _, x in { -536, -508, -480.5 } do
		s:prop("crane_rail", x, 0.15, 640, 90)
	end
	y.put("container_red", -520, 619, 0)
	y.put("container", -536, 600, 0)
	y.put("container_grey", -536, 600, 0, nil, 8.78)
	y.put("fish_boxes", -500, 590, 0)
	y.put("container_green", -440, 588, 90)
	y.put("jersey_barrier", -400, 594, 0)
	y.put("fish_boxes", -350, 588, 0)
	y.put("dumpster", -290, 584, 0)
	y.put("container", -216, 566, 0)
	y.put("truck_box", -262, 548, 20)
	y.put("container_red", -214, 536, 0)
	y.put("car_estate", -288, 530, 160)
	y.put("barrel_pallet", -210, 624, 0)
	y.put("fish_boxes", -400, 652.6, 0)
	y.put("barrel_pallet", -350, 652, 0)
	y.put("fish_boxes", -300, 652, 90)
	y.put("net_rack", -330, 652.4, 0)
	y.put("wood_crate", -470, 654, 0, "crate")
	y.put("dumpster", -544, 540, 90)
	y.row("jersey_barrier", -480, 514, -340, 514, 4)
	y.patrol({
		{ -540, 580 },
		{ -480, 590 },
		{ -370, 590 },
		{ -310, 592 },
		{ -240, 556 },
		{ -210, 600 },
		{ -240, 653 },
		{ -340, 656 },
		{ -430, 653 },
		{ -500, 620 },
		{ -381, 680 },
		{ -350, 782 },
	})
	y.enemy(-500, 648, 0.4)
	y.enemy(-250, 591, 0.35)
	y.enemy(-240, 526, 0.35)
	clutter(s, y)
end

-- For looks: nothing here blocks a way.
local function gates(s: Sketch.Sketch)
	-- Sliding doors stand open beside the gates they belong to.
	for _, d in
		{
			{ "sheet_door", -351, 580, 0 },
			{ "sheet_door", -359, 522, 180 },
			{ "sheet_door_tall", -442, 648, 0 },
			{ "sheet_door_tall", -370, 648, 0 },
		} :: { { any } }
	do
		s:prop(d[1], d[2], 0.5, d[3], d[4])
	end
	for _, l in
		{
			{ -447, 14.4, 580, 0 },
			{ -337, 14.4, 580, 0 },
			{ -483, 14.4, 522, 180 },
			{ -373, 14.4, 522, 180 },
			{ -422, 18.6, 648, 0 },
			{ -350, 18.6, 648, 0 },
			{ -255, 16.4, 648, 0 },
			{ -303, 14.4, 600, 180 },
			{ -220, 10.4, 638, 90 },
			{ -460, 10.4, 624, -90 },
			{ -530, 10.4, 550, -90 },
			{ -300, 10.4, 538, 90 },
		}
	do
		s:prop("wall_lamp", l[1], l[2], l[3], l[4])
		local a = math.rad(l[4])
		s:light(l[1] + math.sin(a) * 1.4, l[2] - 0.8, l[3] + math.cos(a) * 1.4, 34, 0.8, { 255, 222, 176 })
	end
end

local function wear(s: Sketch.Sketch)
	local r = Dice(63)
	local dirt = { "crack0", "crack1", "dirt", "dirt", "oil", "splash" }
	Hall.strew(s, r, dirt, -548, 582, -302, 598, 20, PAVED)
	Hall.strew(s, r, dirt, -548, 600, -463, 656, 16, PAVED)
	Hall.strew(s, r, dirt, -458, 649, -221, 657, 16, PAVED)
	Hall.strew(s, r, { "crack0", "crack1", "oil", "leaves", "dirt" }, -298, 522, -202, 598, 18, PAVED)
	for x = -290, -230, 14 do
		s:overlay("line", x, PAVED + 0.04, 575, 0.5, 11, "up")
	end
	s:overlay("skid", -250, PAVED + 0.05, 560, 6.6, 34, "up", 30)
	-- Weeds along the walls, the yard's edges and the back of the hall.
	for _, w in
		{
			{ -528, 515, -304, 520, 44 },
			{ -548, 516, -534, 578, 16 },
			{ -198, 522, -190, 645, 16 },
			{ -302, 760, -296, 800, 8 },
			{ -390, 800, -310, 805, 12 },
		}
	do
		Hall.weeds(s, r, w[1], w[2], w[3], w[4], w[5])
	end
	Bank.grow(s, r, -1, -570, -553)
	Bank.grow(s, r, -1, -197, -180)
	Bank.grow(s, r, 1, -566, -400)
	Bank.grow(s, r, 1, -296, -182)
end

local Docks = {
	zone = ZONE,
	bounds = { x0 = -570, z0 = 495, x1 = -180, z1 = 820 },
	middle = { -375, 620 },
}

function Docks.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local new = Shell.of(s, ZONE)
	fishHall(new)
	boatShed(new)
	quay(s)
	gates(s)
	wear(s)
	Stories.hang(s, ZONE)
	return s
end

return Docks
