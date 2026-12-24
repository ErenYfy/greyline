--!strict
-- The quay on the canal's north bank: a fish hall, the boat shed with its cage,
-- four piers, and two barges moored across the water as the second way over.
-- Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Docks"
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local SHEET: Sketch.Skin = { surface = "ribbed", colour = { 132, 150, 158 }, thick = 0.6 }
local BRICK: Sketch.Skin = { surface = "brick", colour = { 160, 116, 100 }, thick = 0.6 }
local BARE: Sketch.Skin = { surface = "concrete", colour = { 196, 196, 190 }, thick = 0.4 }

type New = (Shell.Options) -> Shell.Shell

local function fishHall(new: New)
	local b = new({ x = -530, z = 522, w = 230, d = 58, storeys = { 20 }, skin = BRICK, lining = BARE })
	b:outer(1, "north", holes(gate(40, 54), gate(150, 164), windows(2, 228, 9, 9, 10, 16)))
	b:outer(1, "south", holes(gate(76, 90), door(130), gate(186, 200), windows(2, 228, 9, 9, 10, 16)))
	b:outer(1, "west", holes(door(28, 7)))
	b:outer(1, "east", holes(door(16)))
	b:inner(1, "z", 70, 1, 57, { gate(22, 34, 10) }, 14)
	b:inner(1, "z", 170, 1, 57, { gate(30, 42, 10) }, 14)
	b:inner(1, "x", 26, 170.4, 229, { door(186), door(220) }, 14)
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
	for _, p in { { 34, 28 }, { 80, 32 }, { 124, 32 }, { 160, 32 }, { 200, 40 }, { 212, 18 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 210, 40, 0.35)
	for _, x in { 34, 90, 146, 200 } do
		b:light(1, x, 30, 40)
	end
	b:close()
end

local function boatShed(new: New)
	local b = new({ x = -460, z = 600, w = 240, d = 48, storeys = { 24 }, skin = SHEET, lining = BARE })
	b:outer(1, "south", holes(gate(28, 48, 16), gate(100, 120, 16), door(160), gate(196, 214, 14)))
	b:outer(1, "north", holes(door(70), gate(150, 164), windows(2, 238, 9, 9, 12, 18)))
	b:outer(1, "west", holes(door(24)))
	b:outer(1, "east", holes(door(38)))
	b:inner(1, "z", 136, 1, 47, { door(12), door(38) }, 14)
	-- The cage: wire you can see and shoot through, one locked gate.
	local y = b:level(1)
	for _, wall in
		{
			{ -460 + 176, 600 + 1, -460 + 176.4, 600 + 26 },
			{ -460 + 176, 600 + 26, -460 + 200, 600 + 26.4 },
			{ -460 + 204.4, 600 + 26, -460 + 239, 600 + 26.4 },
		}
	do
		b.s:box(
			"steel",
			{ 140, 144, 146 },
			{ wall[1], y, wall[2] },
			{ wall[3], y + 11, wall[4] },
			{ clear = 0.6 }
		)
	end
	b:locked(1, "key_dock_cage", 202.2, 26)
	b:put(1, "gun_crate", 190, 3.4, 0, "gunbox")
	b:put(1, "gun_crate", 206, 3.4, 0, "gunbox")
	b:put(1, "safe", 236, 8, -90, "safe")
	b:put(1, "metal_shelf", 226, 3, 0, "shelf")
	b:put(1, "wood_crate", 180, 20, 0, "crate")
	b:put(1, "boat_stand", 38, 22, 0)
	b:put(1, "boat_stand", 110, 22, 0)
	b:put(1, "workbench", 74, 45, 180, "tools")
	b:put(1, "tool_cabinet", 90, 45.6, 180, "tools")
	b:put(1, "metal_shelf", 60, 3, 0, "tools")
	b:put(1, "barrel_pallet", 74, 22, 0)
	b:put(1, "wood_crate", 12, 6, 0, "crate")
	b:put(1, "locker_row", 144, 3.4, 0, "clothes")
	b:put(1, "boat_stand", 156, 30, 90)
	b:deck(1, 12, 1, 1, 22, 47)
	b:flight(1, 0, 12, 37.6, 44, 5, "west")
	b:loot(1, "weapon", 8, 12.1, 24, 60)
	b:put(1, "workbench", 128, 3, 0, "tools")
	b:quest(1, "docks", 128, 4.5, 3)
	for _, p in { { 20, 34 }, { 74, 32 }, { 128, 30 }, { 146, 14 }, { 184, 36 }, { 224, 36 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 56, 34, 0.4)
	for _, x in { 40, 100, 156, 206 } do
		b:light(1, x, 30, 40)
	end
	b:close()
end

local function quay(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
	y.pave("concrete", -550, 581, -200, 599)
	y.pave("concrete", -550, 599, -461, 662)
	y.pave("concrete", -219, 599, -200, 662)
	y.pave("asphalt", -299, 520, -200, 581)
	-- The quay stands on the bank and drops straight into the water.
	s:box("concrete", { 176, 174, 168 }, { -550, -18, 648 }, { -200, 0.12, 662 })
	for _, x in { -440, -381, -320, -260 } do
		s:box("planks", { 150, 132, 108 }, { x - 8, -1, 662 }, { x + 8, 0, 690 })
		for _, dx in { -7, 7 } do
			for _, z in { 668, 687 } do
				s:box(
					"bark",
					{ 120, 104, 86 },
					{ x + dx - 0.6, -18, z - 0.6 },
					{ x + dx + 0.6, 2.6, z + 0.6 }
				)
			end
		end
	end
	-- Two barges end to end reach the far bank. Low sides, no roof: a risky way over.
	s:box("rust", { 150, 132, 124 }, { -392, -13, 690.4 }, { -370, 0, 752 })
	for _, x in { -392, -370.6 } do
		s:box("rust", { 150, 132, 124 }, { x, 0, 694 }, { x + 0.6, 3, 748 })
	end
	y.put("container", -386, 712, 0, nil, 0)
	y.put("wood_crate", -374, 734, 0, "crate", 0)
	s:box("planks", { 150, 132, 108 }, { -386, -0.8, 751 }, { -376, 0, 762 })
	-- The barge that sometimes leaves lies off the south landing.
	y.put("motor_barge", -340, 736, 90, nil, -9)
	s:box("planks", { 150, 132, 108 }, { -354, -0.8, 744 }, { -346, 0, 762 })
	y.row("jersey_barrier", -388, 790, -372, 790, 2)
	y.put("wood_crate", -326, 776, 15, "crate")
	y.put("garden_shed", -318, 794, 180, "tools")
	-- Two more boats, for cover on the water side.
	y.put("motor_boat", -424, 676, 0, nil, -9)
	y.put("motor_boat", -300, 678, 4, nil, -9)
	-- Ladders out of the water.
	for _, x in { -500, -410, -290, -216 } do
		s:climb(x, -14, 663, 15)
	end
	-- Cranes, stacks and things on the quay.
	y.put("quay_crane", -480, 640, 0)
	y.put("container", -520, 630, 0)
	y.put("container", -536, 600, 0)
	y.put("fish_boxes", -500, 590, 0)
	y.put("container", -440, 588, 90)
	y.put("jersey_barrier", -400, 594, 0)
	y.put("fish_boxes", -350, 588, 0)
	y.put("dumpster", -290, 584, 0)
	y.put("container", -216, 566, 0)
	y.put("truck_box", -262, 548, 20)
	y.put("container", -214, 536, 0)
	y.put("car_estate", -288, 530, 160)
	y.put("barrel_pallet", -210, 624, 0)
	y.put("fish_boxes", -400, 655, 0)
	y.put("barrel_pallet", -350, 655, 0)
	y.put("fish_boxes", -300, 655, 90)
	y.put("net_rack", -330, 656, 0)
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
		{ -240, 655 },
		{ -340, 652 },
		{ -430, 655 },
		{ -500, 620 },
		{ -381, 680 },
		{ -350, 782 },
	})
	y.enemy(-500, 648, 0.4)
	y.enemy(-250, 591, 0.35)
	y.enemy(-240, 526, 0.35)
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
	return s
end

return Docks
