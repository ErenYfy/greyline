--!strict
-- Five warehouses either side of the rail line, a container row along the road
-- and the tunnel in the east that is always a way out.
local Dice = require("../Dice")
local Hall = require("../Hall")
local Shell = require("../Shell")
local Sketch = require("../Sketch")
local Stories = require("../Stories")

local ZONE = "Rail yard"
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local SHEET: Sketch.Skin = { surface = "ribbed", colour = { 150, 160, 166 }, thick = 0.6 }
local BRICK: Sketch.Skin = { surface = "brick", colour = { 168, 118, 98 }, thick = 0.6 }
local BARE: Sketch.Skin = { surface = "concrete", colour = { 196, 196, 190 }, thick = 0.4 }

local DEPOT: Hall.Roof = { x = 450, z = -440, w = 200, d = 120, base = 2.8, high = 26 }
local COLD: Hall.Roof = { x = 700, z = -440, w = 200, d = 120, high = 22 }
local HALL: Hall.Roof = { x = 450, z = -200, w = 170, d = 190, high = 30 }
local ENGINES: Hall.Roof = { x = 660, z = -200, w = 240, d = 100, high = 26 }
local SORTING: Hall.Roof = { x = 660, z = -70, w = 240, d = 90, high = 22 }

type New = (Shell.Options) -> Shell.Shell

-- Goods depot: floor at wagon height, dock along the rails.
local function depot(new: New, yard: Shell.Yard)
	local b = new({
		x = 450,
		z = -440,
		w = 200,
		d = 120,
		storeys = { 26 },
		base = 2.8,
		skin = BRICK,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "south", holes(gate(24, 38), gate(92, 106), gate(162, 176), windows(2, 198, 8, 9, 15, 21)))
	b:outer(1, "north", holes(door(60), gate(130, 144), windows(2, 198, 8, 9, 15, 21)))
	b:outer(1, "west", holes(door(90), windows(4, 116, 4, 9, 15, 21)))
	b:outer(1, "east", holes(gate(50, 64), windows(4, 116, 4, 9, 15, 21)))
	-- Dispatch office in the north-east corner, its desk room needs the depot key.
	b:inner(1, "z", 150, 1, 44, { door(34) }, 12)
	b:inner(1, "x", 44, 149.6, 199, { door(168) }, 12)
	b:inner(1, "z", 176, 1, 43.6, { door(12) }, 12)
	b:locked(1, "key_depot_desk", 176, 12)
	b:deck(1, 12.4, 149.6, 1, 199, 44.4)
	b:flight(1, 0, 12, 146.8, 60, 5, "north")
	b:deck(1, 12, 143, 34, 149.6, 44.4)
	b:put(1, "desk", 162, 10, 0, "shelf")
	b:quest(1, "depot", 162, 3.6, 10)
	b:put(1, "filing_cabinet", 152, 20, 90, "shelf")
	b:put(1, "desk", 188, 14, 0, "weapon")
	b:put(1, "safe", 197, 30, -90, "safe")
	b:put(1, "gun_crate", 188, 41, 180, "gunbox")
	for _, x in { 24, 48, 72, 96 } do
		b:put(1, "pallet_rack", x, 30, 90)
	end
	for _, x in { 58, 122, 142 } do
		b:put(1, "pallet_rack", x, 86, 90)
	end
	b:put(1, "forklift", 32, 74, 40)
	b:put(1, "barrel_pallet", 14, 52, 0)
	b:put(1, "barrel_pallet", 80, 74, 0)
	b:put(1, "wood_crate", 98, 74, 12, "crate")
	b:put(1, "wood_crate", 122, 50, -20, "crate")
	b:put(1, "wood_crate", 184, 76, 0, "crate")
	b:put(1, "barrel_pallet", 170, 100, 0)
	b:put(1, "metal_shelf", 80, 3, 0, "tools")
	b:put(1, "metal_shelf", 110, 3, 0, "shelf")
	b:loot(1, "weapon", 170, 12.5, 20, 30)
	for _, p in { { 36, 50 }, { 84, 50 }, { 110, 86 }, { 168, 60 }, { 162, 30 }, { 36, 104 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 84, 100, 0.45)
	Hall.trusses(b.s, DEPOT, "z", Hall.steps(20, 180, 20))
	Hall.skylights(b, DEPOT, 0, { { 60, 30 }, { 140, 30 }, { 60, 90 }, { 140, 90 } })
	Hall.lamps(b.s, DEPOT, 21, 60, {
		{ 30, 40 },
		{ 30, 96 },
		{ 80, 40, "dead" },
		{ 80, 90 },
		{ 120, 40 },
		{ 130, 100 },
		{ 172, 60, "dead" },
		{ 172, 104 },
	})
	for _, x in { 163, 188 } do -- lamps of the two offices, under the hall's roof
		b.s:light(DEPOT.x + x, 14, DEPOT.z + 22, 22, 1.4, { 236, 238, 236 })
	end
	Hall.outside(b.s, DEPOT)
	b:close()
	-- The dock, with steps at both ends and in the middle.
	b.s:box("concrete", { 190, 188, 182 }, { 450, -0.8, -320 }, { 650, 2.8, -308 })
	yard.steps(446.1, -314, 10, 3, "east")
	yard.steps(653.9, -314, 10, 3, "west")
	yard.steps(550, -304.1, 8, 3, "north")
	yard.steps(446.1, -350, 7, 3, "east")
	yard.steps(510, -443.9, 7, 3, "south")
	yard.steps(587, -443.9, 14, 3, "south")
	yard.steps(653.9, -383, 14, 3, "west")
	yard.put("wood_crate", 500, -312, 5, "crate", 2.8)
	yard.put("barrel_pallet", 590, -312, 0, nil, 2.8)
end

-- Cold store: rows of rooms, close quarters.
local function coldStore(new: New)
	local b = new({
		x = 700,
		z = -440,
		w = 200,
		d = 120,
		storeys = { 22 },
		skin = SHEET,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "south", holes(gate(30, 44), gate(150, 164), door(98)))
	b:outer(1, "north", holes(gate(92, 106), door(20)))
	b:outer(1, "west", holes(gate(52, 66)))
	b:outer(1, "east", holes(door(60, 7), door(100)))
	b:inner(1, "x", 44, 1, 199, { gate(20, 32, 10), gate(92, 106, 10), gate(160, 172, 10) }, 16)
	b:inner(1, "x", 76, 1, 199, { gate(30, 44, 10), gate(90, 104, 10), gate(150, 164, 10) }, 16)
	b:inner(1, "z", 66, 1, 43.6, { door(24) }, 16)
	b:inner(1, "z", 134, 1, 43.6, { door(24) }, 16)
	b:inner(1, "z", 66, 76.4, 119, { door(98) }, 16)
	b:inner(1, "z", 134, 76.4, 119, { door(98) }, 16)
	for _, x in { 16, 48 } do
		b:put(1, "meat_rack", x, 24, 0)
	end
	b:put(1, "pallet_rack", 78, 16, 90)
	b:put(1, "pallet_rack", 122, 16, 90)
	b:put(1, "wood_crate", 114, 38, 0, "crate")
	b:put(1, "meat_rack", 152, 18, 0)
	b:put(1, "wood_crate", 190, 10, 40, "crate")
	b:put(1, "gun_crate", 194, 24, -90, "gunbox")
	b:put(1, "barrel_pallet", 60, 54, 0)
	b:put(1, "barrel_pallet", 126, 67, 0)
	b:put(1, "forklift", 182, 66, -70)
	b:put(1, "pallet_rack", 14, 98, 90)
	b:put(1, "metal_shelf", 56, 117, 180, "kitchen")
	b:put(1, "pallet_rack", 84, 104, 0)
	b:put(1, "wood_crate", 122, 86, 20, "crate")
	b:put(1, "metal_shelf", 180, 117, 180, "kitchen")
	b:put(1, "pallet_rack", 184, 92, 0)
	b:put(1, "medical_crate", 72, 6, 0, "medbox")
	for _, p in
		{
			{ 20, 60 },
			{ 98, 60 },
			{ 166, 60 },
			{ 36, 34 },
			{ 100, 24 },
			{ 166, 34 },
			{ 40, 98 },
			{ 112, 104 },
		}
	do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 98, 60, 0.45)
	Hall.trusses(b.s, COLD, "z", Hall.steps(20, 180, 20))
	Hall.lamps(b.s, COLD, 16.4, 46, {
		{ 34, 22 },
		{ 100, 22, "dead" },
		{ 166, 22 },
		{ 34, 60 },
		{ 100, 60 },
		{ 166, 60, "dead" },
		{ 34, 98, "dead" },
		{ 100, 98 },
		{ 166, 98 },
	})
	Hall.outside(b.s, COLD)
	b:close()
end

-- The big hall by the crossing: crates stacked into lanes, an upper walkway.
local function hall(new: New)
	local b = new({
		x = 450,
		z = -200,
		w = 170,
		d = 190,
		storeys = { 30 },
		skin = SHEET,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "north", holes(gate(20, 34), gate(130, 144), windows(2, 168, 7, 9, 18, 24)))
	b:outer(1, "south", holes(gate(76, 92), door(20), windows(2, 168, 7, 9, 18, 24)))
	b:outer(1, "west", holes(gate(90, 104), door(20), windows(4, 186, 7, 9, 18, 24)))
	b:outer(1, "east", holes(door(150), gate(54, 68), windows(4, 186, 7, 9, 18, 24)))
	b:deck(1, 14, 1, 1, 13, 189)
	b:deck(1, 14, 13, 90, 156, 98)
	b:deck(1, 14, 156, 1, 169, 189)
	b:flight(1, 0, 14, 17, 78, 6, "north")
	b:deck(1, 14, 13, 52, 20, 59.8)
	b:flight(1, 0, 14, 152, 112, 6, "south")
	b:deck(1, 14, 149, 130.2, 156, 138)
	for _, x in { 44, 68, 104, 128 } do
		b:put(1, "crate_wall", x, 38, 90)
		b:put(1, "crate_wall", x, 66, 90)
	end
	for _, z in { 118, 142, 166 } do
		b:put(1, "crate_wall", 48, z, 0)
		b:put(1, "crate_wall", 122, z, 0)
	end
	b:put(1, "forklift", 86, 126, 10)
	b:put(1, "barrel_pallet", 86, 74, 0)
	b:put(1, "truck_box", 84, 160, 0)
	b:put(1, "wood_crate", 86, 30, 0, "crate")
	b:put(1, "wood_crate", 26, 176, 45, "crate")
	b:put(1, "gun_crate", 7, 130, 90, "gunbox")
	b:put(1, "metal_shelf", 60, 2.6, 0, "tools")
	b:put(1, "metal_shelf", 90, 2.6, 0, "shelf")
	b:put(1, "workbench", 166.4, 100, -90, "tools")
	b:put(1, "wood_crate", 162, 176, 0, "crate")
	b:loot(1, "weapon", 7, 14.1, 20, 80)
	b:loot(1, "clothes", 162, 14.1, 20, 10)
	b:quest(1, "warehouse", 86, 2.9, 30)
	for _, p in
		{
			{ 86, 50 },
			{ 28, 100 },
			{ 86, 104 },
			{ 142, 100 },
			{ 30, 22 },
			{ 140, 18 },
			{ 84, 182 },
			{ 24, 154 },
		}
	do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 86, 104, 0.45)
	Hall.trusses(b.s, HALL, "x", Hall.steps(23, 167, 24))
	Hall.skylights(
		b,
		HALL,
		90,
		{ { 40, 59 }, { 86, 59 }, { 132, 59 }, { 40, 131 }, { 86, 131 }, { 132, 131 } }
	)
	Hall.lamps(b.s, HALL, 24.6, 70, {
		{ 28, 35 },
		{ 86, 35 },
		{ 142, 35, "dead" },
		{ 28, 95, "dead" },
		{ 86, 95 },
		{ 142, 95 },
		{ 28, 155 },
		{ 86, 155, "dead" },
		{ 142, 155 },
	})
	Hall.outside(b.s, HALL)
	b:close()
end

-- Engine shed: tracks run in, pits and workshops along the side.
local function engineShed(new: New)
	local b = new({
		x = 660,
		z = -200,
		w = 240,
		d = 100,
		storeys = { 26 },
		skin = BRICK,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "west", holes(gate(10, 26, 16), gate(40, 56, 16), door(84)))
	b:outer(1, "east", holes(gate(10, 26, 16), gate(40, 56, 16)))
	b:outer(1, "north", holes(door(60), door(180), windows(2, 238, 9, 9, 12, 20)))
	b:outer(1, "south", holes(door(40), door(200), windows(2, 238, 9, 9, 3, 9)))
	b:inner(1, "x", 68, 1, 239, { door(26), gate(96, 108, 10), door(166), door(214) }, 14)
	for _, x in { 70, 140, 190 } do
		b:inner(1, "z", x, 68.4, 99, if x == 140 then { door(84) } else nil, 14)
	end
	b:put(1, "locomotive", 70, 18, 90)
	b:put(1, "boxcar", 150, 48, 90)
	b:put(1, "boxcar", 200, 18, 90)
	b:put(1, "barrel_pallet", 46, 33, 0)
	b:put(1, "tool_cabinet", 120, 65.8, 180, "tools")
	b:put(1, "workbench", 60, 64.4, 180, "tools")
	b:quest(1, "engine_shed", 60, 3.6, 64.4)
	b:put(1, "wood_crate", 200, 60, 10, "crate")
	b:put(1, "workbench", 50, 72.6, 0, "tools")
	b:put(1, "metal_shelf", 10, 97.4, 180, "tools")
	b:put(1, "lathe", 90, 92, 0)
	b:put(1, "metal_shelf", 126, 97.4, 180, "tools")
	b:put(1, "locker_row", 150, 97, 180, "clothes")
	b:put(1, "canteen_table", 164, 86, 0, "kitchen")
	b:put(1, "metal_shelf", 230, 97.4, 180, "shelf")
	b:put(1, "wood_crate", 220, 80, 0, "crate")
	for _, p in { { 16, 34 }, { 110, 33 }, { 226, 33 }, { 104, 80 }, { 36, 80 }, { 176, 60 }, { 210, 88 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 112, 32, 0.4)
	b:enemy(1, 22, 34, 1, "dispatcher")
	Hall.trusses(b.s, ENGINES, "z", Hall.steps(24, 216, 24))
	Hall.skylights(b, ENGINES, 0, { { 60, 34 }, { 132, 34 }, { 204, 34 } })
	Hall.lamps(b.s, ENGINES, 20.6, 60, {
		{ 24, 34 },
		{ 72, 34 },
		{ 120, 34 },
		{ 168, 34, "dead" },
		{ 216, 34 },
		{ 36, 84 },
		{ 104, 84 },
		{ 164, 84 },
		{ 216, 84, "dead" },
	})
	Hall.outside(b.s, ENGINES)
	b:close()
end

local function sorting(new: New)
	local b = new({
		x = 660,
		z = -70,
		w = 240,
		d = 90,
		storeys = { 22 },
		skin = SHEET,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "north", holes(gate(24, 38), gate(112, 126), gate(200, 214), windows(2, 238, 9, 9, 12, 18)))
	b:outer(1, "south", holes(gate(68, 82), gate(158, 172), windows(2, 238, 9, 9, 12, 18)))
	b:outer(1, "west", holes(door(45, 7)))
	b:outer(1, "east", holes(door(45, 7)))
	b:inner(1, "z", 96, 1, 89, { gate(38, 52, 10) }, 14)
	b:inner(1, "z", 190, 1, 89, { gate(20, 32, 10), door(70) }, 14)
	for _, z in { 24, 62 } do
		b:put(1, "conveyor", 50, z, 0)
		b:put(1, "conveyor", 144, z, 0)
	end
	b:put(1, "parcel_cage", 16, 24, 0)
	b:put(1, "parcel_cage", 16, 66, 0, "clothes")
	b:put(1, "parcel_cage", 84, 12, 90)
	b:put(1, "parcel_cage", 106, 74, 0, "clothes")
	b:put(1, "parcel_cage", 180, 10, 0)
	b:put(1, "wood_crate", 50, 43, 15, "crate")
	b:put(1, "wood_crate", 146, 43, 0, "crate")
	b:put(1, "metal_shelf", 236, 30, -90, "shelf")
	b:put(1, "metal_shelf", 236, 60, -90, "shelf")
	b:put(1, "wood_crate", 206, 80, 0, "crate")
	b:put(1, "barrel_pallet", 214, 45, 0)
	for _, p in { { 30, 44 }, { 80, 44 }, { 120, 44 }, { 176, 44 }, { 200, 30 }, { 224, 74 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 120, 32, 0.4)
	Hall.trusses(b.s, SORTING, "z", Hall.steps(24, 216, 24))
	Hall.skylights(b, SORTING, 0, { { 60, 45 }, { 156, 45 } })
	Hall.lamps(b.s, SORTING, 16.6, 52, {
		{ 24, 24 },
		{ 24, 66 },
		{ 72, 45 },
		{ 120, 24, "dead" },
		{ 120, 66 },
		{ 168, 45 },
		{ 216, 24 },
		{ 216, 66, "dead" },
	})
	Hall.outside(b.s, SORTING)
	b:close()
end

-- Signal box: the office upstairs watches all the tracks and needs a key.
local function signalBox(new: New)
	local b = new({
		x = 627,
		z = -196,
		w = 26,
		d = 46,
		storeys = { 13, 12 },
		skin = BRICK,
		glass = "steel",
		front = "steel_door",
	})
	b:outer(1, "north", { door(8) })
	b:outer(1, "south", { door(18) })
	b:outer(1, "west", windows(4, 42, 2, 6))
	b:outer(1, "east", windows(4, 42, 2, 6))
	b:outer(2, "north", { Shell.window(3, 23, 3, 10) })
	b:outer(2, "south", { Shell.window(6, 20) })
	b:outer(2, "west", { Shell.window(3, 20, 3, 10) })
	b:outer(2, "east", { Shell.window(3, 20, 3, 10) })
	b:dogleg(1, 13.8, 14, 5.4, "south")
	b:inner(2, "x", 11, 1, 25, { door(18) })
	b:locked(2, "key_yard_office", 18, 11)
	b:put(1, "locker_row", 6, 43.4, 180, "clothes")
	b:put(1, "desk", 5, 28, 90, "shelf")
	b:put(2, "control_desk", 9, 3, 0, "weapon")
	b:put(2, "safe", 2.6, 8, 90, "safe")
	b:put(2, "wall_shelf", 5, 44, 180, "tools")
	b:patrol(1, 7, 14)
	b:enemy(2, 2.6, 17, 0.5, "lookout")
	b:light(1, 8, 22, 24)
	b:light(2, 8, 22, 24)
	b:close()
end

local function tracks(s: Sketch.Sketch, y: Shell.Yard)
	-- Wagons on the sidings: walls you can walk round, climb between, or lie under.
	for _, x in { 480, 536, 620, 676, 800, 856 } do
		y.put("boxcar", x, -286, 90)
	end
	for _, x in { 462, 560, 616, 734, 790 } do
		y.put(if x == 560 or x == 790 then "tank_wagon" else "boxcar", x, -224, 90)
	end
	y.put("flat_wagon", 590, -254.1, 88.3, nil, 0.05)
	y.put("flat_wagon", 760, -249, 88.7, nil, 0.05)
	-- The tunnel. The line runs in; the lights at the far end mean out.
	for _, z in { -260, -224 } do
		s:box("concrete", { 172, 170, 164 }, { 930, -0.6, z - 1.5 }, { 1000, 20, z + 1.5 })
	end
	s:box("concrete", { 172, 170, 164 }, { 930, 20, -270 }, { 1000, 24, -214 })
	s:box("turf", { 255, 255, 255 }, { 933, 24, -276 }, { 1000, 26.4, -208 })
	s:box("concrete", { 14, 14, 15 }, { 999, -0.6, -260 }, { 1000, 20, -224 }) -- pitch dark
	s:prop("tunnel_portal", 929, -0.2, -242, -90)
	-- Wing walls, stepping down into the banks on both sides.
	for i = 0, 3 do
		local a, b, top = 21 + i * 11, 32 + i * 11, 25 - i * 5
		s:box("concrete", { 172, 170, 164 }, { 926, -0.6, -242 - b }, { 930, top, -242 - a })
		s:box("concrete", { 172, 170, 164 }, { 926, -0.6, -242 + a }, { 930, top, -242 + b })
	end
	y.put("jersey_barrier", 936, -236, 70)
	y.put("jersey_barrier", 948, -248, 100)
	y.put("wood_crate", 954, -229, 0, "crate")
end

local function grounds(s: Sketch.Sketch, y: Shell.Yard)
	y.pave("concrete", 622, -460, 698, -322)
	y.pave("concrete", 430, -196, 449, 28)
	y.pave("concrete", 450, -9, 659, 28)
	y.pave("concrete", 660, -99, 921, -71)
	y.pave("asphalt", 430, 28, 921, 62)
	-- North side.
	y.put("truck_box", 676, -400, 5)
	y.put("container_red", 690, -340, 0)
	y.put("container", 540, -452, 90)
	y.put("container_grey", 640, -454, 90)
	y.put("dumpster", 760, -450, 0)
	y.put("container_green", 850, -452, 90)
	y.put("wood_crate", 664, -350, 0, "crate")
	y.put("jersey_barrier", 906, -380, 90)
	y.put("container_red", 912, -330, 0)
	y.put("wood_crate", 912, -410, 0, "crate")
	-- Middle, between hall, shed and sorting.
	y.put("container", 640, -120, 0)
	y.put("container_grey", 640, -60, 0)
	y.put("dumpster", 628, -90, 90)
	y.put("truck_tanker", 740, -84, 90)
	y.put("barrel_pallet", 800, -90, 0)
	y.put("container_red", 870, -84, 90)
	y.put("wood_crate", 822, -78, 0, "crate")
	y.put("container", 912, -121, 0)
	y.put("container_green", 912, -20, 0)
	y.put("container_red", 438, -150, 0)
	y.put("jersey_barrier", 440, -60, 90)
	y.put("container", 520, 2, 90)
	y.put("container_grey", 600, 10, 100)
	-- The container row along the road, two high in places, with gaps to slip through.
	local paints = { "container", "container_red", "container_grey", "container", "container_green" }
	for i, x in { 484, 508, 540, 564, 588, 626, 650, 688, 712, 736, 776, 800, 838, 862 } do
		y.put(paints[i % 5 + 1], x, 42, 90)
		if i % 3 ~= 0 then
			y.put(paints[(i + 2) % 5 + 1], x, 42, 90, nil, 8.72)
		end
	end
	y.put("gun_crate", 607, 42, 0, "gunbox")
	y.put("container_red", 664, 56, 90)
	y.put("truck_box", 762, 54, 80)
	y.loot("clothes", 670, 0.4, 24, 10)
	y.loot("weapon", 816, 0.4, 50, 80)
	y.patrol({
		{ 550, -270 },
		{ 700, -266 },
		{ 830, -268 },
		{ 920, -242 },
		{ 676, -440 },
		{ 676, -330 },
		{ 440, -300 },
		{ 440, -100 },
		{ 560, 20 },
		{ 700, 30 },
		{ 840, 28 },
		{ 700, -88 },
		{ 912, -90 },
		{ 750, -212 },
		{ 640, -140 },
	})
	y.enemy(700, -240, 0.4)
	y.enemy(676, -370, 0.4)
	y.enemy(912, -60, 0.35)
	y.enemy(560, 24, 0.35)
	s:mark("EnemySpawn", 520, 0.1, -270, { Zone = ZONE, Danger = 0.4 })
end

-- Everything below is for looks: nothing here blocks a way.

local function rails(s: Sketch.Sketch, y: Shell.Yard)
	-- The through line's own track comes with the roads; these are the sidings.
	for _, line in { { 438, 918, -286 }, { 438, 918, -224 }, { 664, 920, -182 }, { 664, 920, -152 } } do
		for x = line[1] + 12, line[2] - 12, 24 do
			s:prop("track", x, if line[3] > -200 and x < 900 then 0.52 else -0.18, line[3])
		end
	end
	for _, z in { -286, -224 } do
		y.put("buffer_stop", 435.4, z, 90)
	end
	for _, z in { -286, -224, -182, -152 } do
		y.put("buffer_stop", 917, z, -90)
	end
	y.put("signal_light", 446, -268, -90)
	y.put("signal_light", 896, -256, 90)
	y.put("signal_light", 650, -238, -90)
	y.put("point_lever", 470, -278.6, 180)
	y.put("point_lever", 890, -278.6, 180)
	y.put("point_lever", 526, -217.4)
	y.put("loose_wheels", 712, -213, 84)
	y.put("loose_wheels", 893, -214, 100)
	s:prop("tunnel_board", 925.96, 9, -269, -90)
	-- Lamps in the tunnel, further apart towards the way out.
	for _, x in { 938, 956, 982 } do
		s:prop("ceiling_light", x, 19.9, -242, 90)
		s:light(x, 18.4, -242, 34, 1, { 255, 226, 186 })
	end
end

local function walls(s: Sketch.Sketch)
	-- Painted numbers.
	for _, n in
		{
			{ 1, 515, 10.8, -320, 0, 1 },
			{ 1, 550, 10.8, -440, 180, 1 },
			{ 2, 776, 12, -320, 0, 1.7 },
			{ 2, 700, 13, -406, -90, 1.5 },
			{ 3, 534, 10, -200, 180, 1.6 },
			{ 3, 502, 10, -10, 0, 1.6 },
			{ 3, 620, 10, -90, 90, 1.4 },
			{ 4, 660, 9, -167, -90, 1.2 },
			{ 4, 900, 9, -167, 90, 1.2 },
			{ 5, 740, 7, -70, 180, 1.2 },
			{ 5, 780, 7, 20, 0, 1.2 },
		}
	do
		local a = math.rad(n[5])
		s:prop(`shed_{n[1]}`, n[2] + math.sin(a) * 0.03, n[3], n[4] + math.cos(a) * 0.03, n[5], n[6])
	end
	-- A lamp over every gate.
	for _, l in
		{
			{ 481, 16.6, -320, 0 },
			{ 549, 16.6, -320, 0 },
			{ 619, 16.6, -320, 0 },
			{ 587, 16.6, -440, 180 },
			{ 650, 16.6, -383, 90 },
			{ 737, 14.4, -320, 0 },
			{ 857, 14.4, -320, 0 },
			{ 700, 14.4, -381, -90 },
			{ 477, 14.4, -200, 180 },
			{ 587, 14.4, -200, 180 },
			{ 534, 14.4, -10, 0 },
			{ 450, 14.4, -103, -90 },
			{ 620, 14.4, -139, 90 },
			{ 660, 18.4, -182, -90 },
			{ 660, 18.4, -152, -90 },
			{ 735, 11, 20, 0 },
			{ 825, 11, 20, 0 },
			{ 691, 11, -70, 180 },
			{ 779, 11, -70, 180 },
		}
	do
		s:prop("wall_lamp", l[2 - 1], l[2], l[3], l[4])
	end
	for _, i in { 1, 3, 5, 7, 9, 11, 13, 16 } do
		local x = 440 + i * 28
		s:light(x, 14, if i < 8 then -314 else -206, 40, 0.8, { 255, 222, 176 })
	end
	-- Pipes and small things on the inside.
	for x = 474, 554, 24 do
		s:prop("wall_pipes", x, 16.3, -439.2)
	end
	for x = 684, 780, 24 do
		s:prop("wall_pipes", x, 11, -100.8, 180)
	end
	for z = -186, -114, 24 do
		s:prop("wall_pipes", 451, 27, z, 90)
	end
	for x = 736, 856, 24 do
		s:prop("wall_pipes", x, 17, -439.2)
	end
	for _, e in
		{
			{ 494, 7, -320.8, 180 },
			{ 451, 4.6, -112, 90 },
			{ 619, 4.6, -40, -90 },
			{ 724, 4.6, -132.8, 180 },
			{ 899, 4.6, -120, -90 },
			{ 899, 4.6, -36, -90 },
			{ 734, 4.6, -363.6, 180 },
		}
	do
		s:prop("fire_extinguisher", e[1], e[2], e[3], e[4])
	end
	s:prop("tool_board", 710, 7, -131.2, 0)
	s:prop("wall_clock", 630, 10.6, -439.2)
	s:prop("first_aid_box", 706, 5.6, -131.4)
end

-- Dirt, cracks and paint on the floors and the paving.
local function wear(s: Sketch.Sketch)
	local PAVED = 0.14
	local r = Dice(41)
	local outside = { "crack0", "crack1", "dirt", "dirt", "oil", "leaves" }
	Hall.strew(s, r, outside, 652, -458, 696, -324, 12, PAVED)
	Hall.strew(s, r, outside, 432, 30, 919, 60, 26, PAVED)
	Hall.strew(s, r, outside, 452, -7, 657, 26, 12, PAVED)
	Hall.strew(s, r, outside, 662, -97, 919, -73, 12, PAVED)
	local inside = { "dirt", "dirt", "oil", "crack1" }
	Hall.strew(s, r, inside, 452, -394, 648, -322, 12, 2.82)
	Hall.strew(s, r, inside, 452, -198, 618, -12, 22, 0.52)
	Hall.strew(s, r, { "oil", "oil", "dirt" }, 662, -198, 898, -134, 14, 0.52)
	Hall.strew(s, r, inside, 662, -68, 898, 18, 14, 0.52)
	Hall.strew(s, r, { "dirt", "leak" }, 702, -396, 898, -364, 8, 0.52)
	-- Lanes for the forklifts and bays for the lorries.
	for _, x in { 527, 547 } do
		s:overlay("yellow", x, 0.53, -105, 0.5, 180, "up")
	end
	for x = 668, 892, 16 do
		s:overlay("yellow", x, 0.53, -26, 10, 0.5, "up")
	end
	s:overlay("yellow", 550, 2.83, -309.2, 198, 0.6, "up") -- edge of the dock
	for x = 470, 640, 14 do
		s:overlay("line", x, PAVED, 9, 0.5, 26, "up")
	end
	for x = 440, 910, 18 do
		s:overlay("line", x, PAVED, 30.4, 9, 0.45, "up")
	end
	s:overlay("skid", 650, PAVED + 0.03, -390, 6.6, 34, "up", 6)
	s:overlay("skid", 730, PAVED + 0.05, 33, 6.6, 36, "up", 86)
end

local function clutter(s: Sketch.Sketch, y: Shell.Yard)
	y.put("yard_board", 436, 68, 0)
	for _, m in
		{
			{ 652, -271, 90 },
			{ 474, -271, 90 },
			{ 645, -92, 0 },
			{ 442, 14, 90 },
			{ 786, 24, 0 },
			{ 660, -448, 0 },
		}
	do
		y.put("flood_mast", m[1], m[2], m[3])
	end
	for _, p in
		{
			{ "cable_reel", 656, -334, 20 },
			{ "cable_reel", 657, -343, 90 },
			{ "cable_reel", 908, -52, 40 },
			{ "cable_reel", 444, -30, 0 },
			{ "pallet", 690, -424, 10 },
			{ "pallet", 628, -448, 0 },
			{ "pallet", 462, 20, 30 },
			{ "pallet", 494, -4, 0 },
			{ "pallet", 800, 24.6, 5 },
			{ "oil_drum", 653, -404 },
			{ "oil_drum", 655.4, -405.4, 30 },
			{ "oil_drum", 904, -86 },
			{ "oil_drum", 668, 26 },
			{ "tyre_stack", 653, -414 },
			{ "tyre_stack", 580, -4 },
			{ "tyre", 583, -2, 10 },
			{ "tyre", 742, 57, 0 },
			{ "cone", 770, 34 },
			{ "cone", 776, 31, 40 },
			{ "cone", 744, 32, 10 },
			{ "bin", 624, -204 },
			{ "bin", 656, 24, 90 },
			{ "ac_unit", 704, -443, 180 },
			{ "ac_unit", 712, -443, 180 },
			{ "ac_unit", 772, -443, 180 },
			{ "rock", 926, -314, 30 },
			{ "rock", 929, -170, 140 },
			{ "carton_pile", 622, -312, 20 },
			{ "log_pile", 916, -440, 0 },
			{ "concrete_barrier", 470, 68, 90 },
			{ "concrete_barrier", 486, 69, 96 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4], nil, if p[1] == "carton_pile" then 2.8 else nil)
	end
	-- Things to find your way by inside.
	for _, p in
		{
			{ "pallet", 494, 2.8, -346, 0 },
			{ "pallet", 494, 3.46, -346, 14 },
			{ "office_chair", 612, 2.8, -426, 200 },
			{ "office_chair", 638, 2.8, -422, 160 },
			{ "carton_pile", 600, 2.8, -334, 30 },
			{ "cable_reel", 560, 0.5, -20, 60 },
			{ "pallet", 552, 0.5, -103, 8 },
			{ "loose_wheels", 868, 0.5, -146, 4 },
			{ "loose_wheels", 846, 0.5, -146, -6 },
			{ "compressor", 694, 0.5, -136, 180 },
			{ "oil_drum", 676, 0.5, -136 },
			{ "oil_drum", 679, 0.5, -137, 60 },
			{ "pallet", 742, 0.5, -28, 0 },
			{ "carton_pile", 790, 0.5, -24, 50 },
			{ "basket", 760, 0.5, -14, 20 },
			{ "office_chair", 634, 13.5, -189.6, 10 },
		} :: { { any } }
	do
		s:prop(p[1], p[2], p[3], p[4], p[5])
	end
	-- A wire fence along the north edge, long since cut open.
	for x = 436, 916, 10 do
		if not ((x > 500 and x < 530) or (x > 690 and x < 730) or (x > 850 and x < 880)) then
			y.put("mesh_fence", x, -461, 0)
		end
	end
	local r = Dice(77)
	-- Weeds between the rails and along the walls.
	for _, line in
		{
			{ 440, -281, 916, -279, 34 },
			{ 440, -219, 916, -217, 34 },
			{ 440, -292, 916, -290, 24 },
			{ 906, -120, 920, 20, 14 },
			{ 432, -200, 446, 20, 16 },
			{ 452, -458, 616, -446, 18 },
			{ 702, -458, 916, -450, 20 },
		}
	do
		Hall.weeds(s, r, line[1], line[2], line[3], line[4], line[5])
	end
end

local RailYard = {
	zone = ZONE,
	bounds = { x0 = 400, z0 = -500, x1 = 1000, z1 = 110 },
	middle = { 675, -210 },
}

function RailYard.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local new, yard = Shell.of(s, ZONE), Shell.yard(s, ZONE)
	depot(new, yard)
	coldStore(new)
	hall(new)
	engineShed(new)
	sorting(new)
	signalBox(new)
	tracks(s, yard)
	grounds(s, yard)
	rails(s, yard)
	walls(s)
	wear(s)
	clutter(s, yard)
	Stories.hang(s, ZONE)
	return s
end

return RailYard
