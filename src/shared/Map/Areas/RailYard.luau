--!strict
-- Five warehouses either side of the rail line, a container row along the road
-- and the tunnel in the east that is always a way out. Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Rail yard"
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local SHEET: Sketch.Skin = { surface = "ribbed", colour = { 150, 160, 166 }, thick = 0.6 }
local BRICK: Sketch.Skin = { surface = "brick", colour = { 168, 118, 98 }, thick = 0.6 }
local BARE: Sketch.Skin = { surface = "concrete", colour = { 196, 196, 190 }, thick = 0.4 }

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
	for _, x in { 36, 84, 130 } do
		b:light(1, x, 60, 50)
	end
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
	local b = new({ x = 700, z = -440, w = 200, d = 120, storeys = { 22 }, skin = SHEET, lining = BARE })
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
	for _, x in { 34, 100, 166 } do
		for _, z in { 22, 60, 98 } do
			b:light(1, x, z, 34)
		end
	end
	b:close()
end

-- The big hall by the crossing: crates stacked into lanes, an upper walkway.
local function hall(new: New)
	local b = new({ x = 450, z = -200, w = 170, d = 190, storeys = { 30 }, skin = SHEET, lining = BARE })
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
	for _, x in { 40, 86, 132 } do
		for _, z in { 40, 100, 160 } do
			b:light(1, x, z, 50)
		end
	end
	b:close()
end

-- Engine shed: tracks run in, pits and workshops along the side.
local function engineShed(new: New)
	local b = new({ x = 660, z = -200, w = 240, d = 100, storeys = { 26 }, skin = BRICK, lining = BARE })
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
	for _, x in { 40, 110, 180 } do
		b:light(1, x, 34, 50)
		b:light(1, x, 84, 30)
	end
	b:close()
end

local function sorting(new: New)
	local b = new({ x = 660, z = -70, w = 240, d = 90, storeys = { 22 }, skin = SHEET, lining = BARE })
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
	for _, x in { 48, 144, 214 } do
		b:light(1, x, 44, 46)
	end
	b:close()
end

-- Signal box: the office upstairs watches all the tracks and needs a key.
local function signalBox(new: New)
	local b = new({ x = 627, z = -196, w = 26, d = 46, storeys = { 13, 12 }, skin = BRICK })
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
	b:patrol(2, 7, 24)
	b:light(1, 8, 22, 24)
	b:light(2, 8, 22, 24)
	b:close()
end

local function tracks(s: Sketch.Sketch, y: Shell.Yard)
	-- Wagons on the sidings: walls you can walk round, climb between, or lie under.
	for _, x in { 480, 536, 620, 676, 800, 856 } do
		y.put("boxcar", x, -286, 90)
	end
	for _, x in { 456, 560, 616, 734, 790 } do
		y.put(if x == 560 or x == 790 then "tank_wagon" else "boxcar", x, -224, 90)
	end
	y.put("flat_wagon", 590, -256, 88)
	y.put("flat_wagon", 760, -251, 91)
	-- The tunnel. The line runs in; the lights at the far end mean out.
	for _, z in { -260, -224 } do
		s:box("concrete", { 172, 170, 164 }, { 930, -0.6, z - 1.5 }, { 1000, 20, z + 1.5 })
	end
	s:box("concrete", { 172, 170, 164 }, { 930, 20, -270 }, { 1000, 24, -214 })
	s:box("concrete", { 172, 170, 164 }, { 926, -0.6, -290 }, { 930, 26, -258.5 })
	s:box("concrete", { 172, 170, 164 }, { 926, -0.6, -225.5 }, { 930, 26, -194 })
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
	y.put("container", 690, -340, 0)
	y.put("container", 540, -452, 90)
	y.put("container", 640, -454, 90)
	y.put("dumpster", 760, -450, 0)
	y.put("container", 850, -452, 90)
	y.put("wood_crate", 664, -350, 0, "crate")
	y.put("jersey_barrier", 906, -380, 90)
	y.put("container", 912, -330, 0)
	y.put("wood_crate", 912, -410, 0, "crate")
	-- Middle, between hall, shed and sorting.
	y.put("container", 640, -120, 0)
	y.put("container", 640, -60, 0)
	y.put("dumpster", 628, -90, 90)
	y.put("truck_tanker", 740, -84, 90)
	y.put("barrel_pallet", 800, -90, 0)
	y.put("container", 870, -84, 90)
	y.put("wood_crate", 822, -78, 0, "crate")
	y.put("container", 912, -140, 0)
	y.put("container", 912, -20, 0)
	y.put("container", 438, -150, 0)
	y.put("jersey_barrier", 440, -60, 90)
	y.put("container", 520, 2, 90)
	y.put("container", 600, 10, 100)
	-- The container row along the road, two high in places, with gaps to slip through.
	for i, x in { 484, 508, 540, 564, 588, 626, 650, 688, 712, 736, 776, 800, 838, 862 } do
		y.put("container", x, 42, 90)
		if i % 3 ~= 0 then
			y.put("container", x, 42, 90, nil, 8.4)
		end
	end
	y.put("gun_crate", 607, 42, 0, "gunbox")
	y.put("container", 664, 56, 90)
	y.put("truck_box", 756, 54, 80)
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
	return s
end

return RailYard
