--!strict
-- The town bridge: the straight way over the canal, always watched, with a ledge
-- underneath for whoever would rather not be seen.
local Bank = require("../Bank")
local Dice = require("../Dice")
local Hall = require("../Hall")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Canal bridge"
local GREY: Sketch.Colour = { 176, 174, 168 }
local PALE: Sketch.Colour = { 198, 194, 184 }
local DARK: Sketch.Colour = { 150, 148, 142 }
local ROAD, WALK, LEDGE = 0.1, 0.5, -7.2 -- the roadway, the footpaths beside it, the ledge
local FROM, TO = 654, 780
local PIERS = { 690, 740 }
local PILLARS = { 656, 676.5, 697, 717, 737, 757.5, 778 }

local function townBridge(s: Sketch.Sketch, y: Shell.Yard)
	s:box("concrete", GREY, { -21, -1.7, FROM }, { 21, 0.05, TO })
	for _, side in { -1, 1 } do
		local function at(a: number, b: number): (number, number)
			return math.min(side * a, side * b), math.max(side * a, side * b)
		end
		-- Footpath with a kerb, then the parapet: pillars, sunk panels, coping.
		local x0, x1 = at(16.6, 20)
		s:box("slabs", { 206, 202, 194 }, { x0, 0, FROM }, { x1, WALK, TO })
		x0, x1 = at(20, 21)
		s:box("concrete", GREY, { x0, 0, FROM }, { x1, 3.4, TO })
		x0, x1 = at(19.75, 21.25)
		s:box("concrete", PALE, { x0, 3.4, FROM }, { x1, 3.75, TO })
		x0, x1 = at(20.9, 21.5)
		s:box("concrete", PALE, { x0, -2.1, FROM }, { x1, -0.7, TO }, { solid = false })
		for i, z in PILLARS do
			x0, x1 = at(19.5, 21.6)
			s:box("concrete", PALE, { x0, 0, z - 1.3 }, { x1, 4.1, z + 1.3 })
			x0, x1 = at(19.3, 21.8)
			s:box("concrete", PALE, { x0, 4.1, z - 1.5 }, { x1, 4.5, z + 1.5 })
			local next = PILLARS[i + 1]
			if next then
				x0, x1 = at(19.96, 21.04)
				s:box(
					"concrete",
					DARK,
					{ x0, WALK + 0.6, z + 2.4 },
					{ x1, 2.8, next - 2.4 },
					{ solid = false }
				)
			end
		end
	end
	-- Two piers with pointed ends, so ice slides past; deep girders over the water.
	for _, z in PIERS do
		s:box("concrete", GREY, { -16, -20, z - 3 }, { 16, -1.7, z + 3 })
		s:box("concrete", PALE, { -18.6, -3.4, z - 3.6 }, { 18.6, -1.7, z + 3.6 })
		for _, x in { -16, 16 } do
			s:box(
				"concrete",
				GREY,
				{ x - 2.1, -20, z - 2.1 },
				{ x + 2.1, -3.4, z + 2.1 },
				{ turn = { 0, 45, 0 } }
			)
		end
		s:box("rubber", { 60, 60, 60 }, { -16.5, 0.05, z - 0.4 }, { 16.5, 0.12, z + 0.4 }, { solid = false })
	end
	for _, x in { -18, -9, 0, 9, 18 } do
		s:box("concrete", GREY, { x - 0.8, -4, 693.6 }, { x + 0.8, -1.7, 736.4 })
		s:box("concrete", GREY, { x - 0.8, -4, 743.6 }, { x + 0.8, -1.7, 758 })
	end
	-- What it rests on at both ends.
	s:box("concrete", DARK, { -22, -18, 662 }, { 22, -1.7, 672 })
	s:box("concrete", DARK, { -22, -18, 757 }, { 22, -1.7, 768 })
	-- Something to run to every 25 studs.
	y.put("jersey_barrier", -8, 668, 0, nil, ROAD)
	y.put("jersey_barrier", 9, 676, 12, nil, ROAD)
	y.put("car_saloon", -8, 698, 30, nil, ROAD)
	y.put("truck_box", 8, 722, 4, nil, ROAD)
	y.put("jersey_barrier", -9, 738, 0, nil, ROAD)
	y.put("sandbags", 6, 756, 0, nil, ROAD)
	y.put("sandbags", -8, 768, 0, nil, ROAD)
	y.put("wood_crate", 14.6, 760, 0, "crate", ROAD)
	-- Checkpoint ruins south of the bridge.
	y.put("sandbags", -26, 800, 40)
	y.put("jersey_barrier", 20, 806, 0)
	y.put("hedgehog", -13, 788, 15)
	y.put("hedgehog", 12, 792, 70)
	y.put("hedgehog", 1, 784, 40)
	y.put("halt_board", -10, 646, 184, nil, ROAD)
	y.put("halt_board", 9, 812, 8, nil, ROAD)
end

-- Out of sight from the bridge, steps at both ends. Somebody has slept here.
local function ledge(s: Sketch.Sketch, y: Shell.Yard)
	s:box("concrete", GREY, { -36, -18, 672 }, { 36, LEDGE, 684 })
	s:box("concrete", GREY, { -45, -18, 672.6 }, { -36, LEDGE - 0.1, 683.4 })
	s:box("concrete", GREY, { 36, -18, 672.6 }, { 45, LEDGE - 0.1, 683.4 })
	for _, side in { -1, 1 } do
		local foot = side * 36
		y.steps(foot, 678, 10, 7, if side < 0 then "west" else "east", LEDGE)
		local far = side * 45.1
		s:box(
			"concrete",
			GREY,
			{ math.min(far, side * 56), -18, 650 },
			{ math.max(far, side * 56), -0.2, 684 }
		)
	end
	y.put("wood_crate", -30, 681, 0, "crate", LEDGE)
	y.loot("medical", 20, -6.9, 681)
	s:mark("QuestSpot", 0, -7, 675, { Id = "canal_bridge" })
	s:prop("bedroll", 15, LEDGE, 676.4, 90)
	y.put("fire_drum", 25, 674.4, 0, nil, LEDGE)
	y.put("fish_box", -14, 673.6, 6, nil, LEDGE)
	s:prop("rope_coils", -21, LEDGE, 674.4, 0)
	for _, x in { -12, 12 } do
		s:prop("wall_pipes", x, -3.5, 672)
	end
	s:prop("wall_lamp", 4, -3.2, 672)
	s:light(4, -3.8, 674.4, 26, 0.9, { 255, 214, 160 })
	-- A way out of the water on both banks.
	s:climb(-24, -15, 685, 8)
	s:prop("quay_ladder", -24, LEDGE, 684, 0, 0.7)
	for _, p in { { -33, 30, 0 }, { -14, 0, 0 }, { 9, 60, 0 }, { 32, 10, 0 } } do
		s:prop("mooring_bollard", p[1], LEDGE, 682.7, p[2], 0.8)
	end
	s:box("concrete", PALE, { -36, LEDGE - 0.4, 683.6 }, { 36, LEDGE + 0.06, 684.3 }, { solid = false })
	s:prop("sunk_boat", 70, -9.6, 700, 118)
end

local function life(s: Sketch.Sketch, y: Shell.Yard)
	for i, z in PILLARS do
		if i % 2 == 0 then
			continue
		end
		for _, x in { -20.5, 20.5 } do
			s:prop("bridge_lamp", x, 4.5, z, 90)
			if (i + (if x > 0 then 2 else 0)) % 4 == 1 then
				s:light(x * 0.93, 15, z, 40, 1, { 255, 222, 170 })
			end
		end
	end
	s:prop("sign_plaque", 19.48, 2.5, 656, -90)
	s:prop("sign_plaque", -19.48, 2.5, 778, 90)
	y.put("bridge_plate", 25, 642, 180)
	y.put("bridge_plate", -25, 792, 0)
	y.put("deep_water_sign", 60, 658, 180)
	y.put("deep_water_sign", -60, 772, 0)
	y.put("lifebuoy_post", 40, 654, 180)
	-- What the people who held the bridge left behind.
	for _, p in
		{
			{ "oil_drum", 13.6, 744, 0 },
			{ "oil_drum", 11.2, 745, 40 },
			{ "tyre_stack", -14.6, 750, 0 },
			{ "tyre", -12, 747, 10 },
			{ "cone", 3, 664, 0 },
			{ "cone", 6, 690, 50 },
			{ "cone", -3, 712, 20 },
			{ "carton_pile", -14, 690, 60 },
			{ "pallet", 13, 700, 20 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4], nil, ROAD)
	end
	s:prop("spilled_goods", -8, ROAD, 688, 30)
	s:prop("spilled_goods", 4, ROAD, 739, 100)
	s:prop("fire_drum", 0, ROAD, 763, 0)
end

local function wear(s: Sketch.Sketch)
	local r = Dice(71)
	for z = 660, 774, 18 do
		s:overlay("line", 0, 0.13, z, 0.5, 9, "up")
	end
	Hall.strew(s, r, { "crack0", "crack1", "dirt", "oil", "leaves" }, -16, 656, 16, 778, 20, 0.14)
	s:overlay("skid", -4, 0.18, 712, 6.6, 34, "up", 12)
	Hall.strew(s, r, { "dirt", "oil", "leaves" }, -35, 672.4, 35, 683.4, 8, LEDGE + 0.02)
	-- Water marks down the parapets, the piers and the walls below.
	for z = 662, 774, 14 do
		for _, side in { -1, 1 } do
			local face: Sketch.Facing = if side < 0 then "west" else "east"
			s:overlay("leak", side * 21.52, -1.4, z + r.between(-3, 3), 6, 1.4, face)
		end
	end
	for _, x in { -14, -5, 6, 14 } do
		s:overlay("leak", x, -4, 672.02, 7, 5, "south")
		s:overlay("leak", x + 2, -5.4, 756.98, 7, 5, "north")
	end
	for _, z in PIERS do
		for _, x in { -9, 1, 10 } do
			s:overlay("leak", x, -5.8, z + 3.02, 8, 5, "south")
			s:overlay("leak", x, -5.8, z - 3.02, 8, 5, "north")
		end
	end
	for _ = 1, 26 do -- weeds in the gutters and between the slabs
		local side = if r.between(0, 1) < 0.5 then -1 else 1
		s:prop(
			"weed",
			side * r.pick({ 16.4, 19.6 }),
			0.3,
			r.between(FROM + 2, TO - 2),
			r.between(0, 360),
			r.between(0.3, 0.6)
		)
	end
	Bank.grow(s, r, -1, -88, -60)
	Bank.grow(s, r, -1, 60, 88)
	Bank.grow(s, r, 1, -88, -24)
	Bank.grow(s, r, 1, 24, 88)
end

local Canal = {
	zone = ZONE,
	bounds = { x0 = -90, z0 = 590, x1 = 90, z1 = 850 },
	middle = { 0, 715 },
}

function Canal.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local y = Shell.yard(s, ZONE)
	townBridge(s, y)
	ledge(s, y)
	life(s, y)
	wear(s)
	y.patrol({
		{ 0, 640 },
		{ 0, 684 },
		{ 0, 745 },
		{ 0, 796 },
		{ -30, 640 },
		{ 30, 646 },
		{ 34, 800 },
		{ -10, 800 },
	})
	s:mark("EnemyPatrol", 6, LEDGE, 678, { Zone = ZONE })
	y.enemy(0, 620, 0.4)
	y.enemy(0, 830, 0.4)
	return s
end

return Canal
