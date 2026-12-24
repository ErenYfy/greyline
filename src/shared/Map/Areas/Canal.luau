--!strict
-- The town bridge: the straight way over the canal, always watched, with a ledge
-- underneath for whoever would rather not be seen. Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Canal bridge"
local GREY: Sketch.Colour = { 176, 174, 168 }

local function townBridge(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
	s:box("concrete", GREY, { -21, -1.7, 654 }, { 21, 0.1, 780 })
	for _, x in { -21, 20 } do
		s:box("concrete", GREY, { x, 0.1, 654 }, { x + 1, 3.4, 780 })
	end
	for _, z in { 690, 740 } do
		s:box("concrete", GREY, { -16, -20, z - 3 }, { 16, -1.7, z + 3 })
	end
	-- Something to run to every 25 studs.
	y.put("jersey_barrier", -8, 668, 0, nil, 0.1)
	y.put("jersey_barrier", 9, 676, 12, nil, 0.1)
	y.put("car_saloon", -8, 698, 30, nil, 0.1)
	y.put("truck_box", 8, 722, 4, nil, 0.1)
	y.put("jersey_barrier", -9, 738, 0, nil, 0.1)
	y.put("sandbags", 6, 756, 0, nil, 0.1)
	y.put("sandbags", -8, 768, 0, nil, 0.1)
	y.put("wood_crate", 17, 760, 0, "crate", 0.1)
	-- Checkpoint ruins south of the bridge.
	y.put("sandbags", -26, 800, 40)
	y.put("jersey_barrier", 20, 806, 0)
	-- The ledge below: out of sight from the bridge, steps at both ends.
	s:box("concrete", GREY, { -36, -18, 672 }, { 36, -7.2, 684 })
	for _, side in { -1, 1 } do
		local foot = side * 36
		y.steps(foot, 678, 10, 7, if side < 0 then "west" else "east", -7.2)
		local far = side * 45.1
		s:box(
			"concrete",
			GREY,
			{ math.min(far, side * 56), -18, 650 },
			{ math.max(far, side * 56), -0.2, 684 }
		)
	end
	y.put("wood_crate", -30, 681, 0, "crate", -7.2)
	y.loot("medical", 20, -6.9, 681)
	s:mark("QuestSpot", 0, -7, 675, { Id = "canal_bridge" })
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
	s:mark("EnemyPatrol", 6, -7.2, 678, { Zone = ZONE })
	y.enemy(0, 620, 0.4)
	y.enemy(0, 830, 0.4)
end

local Canal = {
	zone = ZONE,
	bounds = { x0 = -90, z0 = 590, x1 = 90, z1 = 850 },
	middle = { 0, 715 },
}

function Canal.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	townBridge(s)
	return s
end

return Canal
