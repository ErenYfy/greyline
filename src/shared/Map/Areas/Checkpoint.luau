--!strict
-- The south checkpoint on the quarantine line: pay the guard and walk out.
-- Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "South checkpoint"
local door, window = Shell.door, Shell.window

local Checkpoint = {
	zone = ZONE,
	bounds = { x0 = 780, z0 = 745, x1 = 975, z1 = 930 },
	middle = { 870, 830 },
}

function Checkpoint.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local b = Shell.of(s, ZONE)({
		x = 816,
		z = 800,
		w = 28,
		d = 28,
		storeys = { 12 },
		skin = { surface = "concrete", colour = { 196, 200, 196 }, thick = 0.6 },
	})
	b:outer(1, "east", { door(20), window(3, 13) })
	b:outer(1, "west", { door(8) })
	b:outer(1, "north", { window(8, 22) })
	b:outer(1, "south", { window(8, 22) })
	b:inner(1, "z", 14, 1, 27, { door(20) })
	b:put(1, "desk", 20, 6, 180, "shelf")
	b:put(1, "safe", 11, 25, 180, "safe")
	b:put(1, "bunk_bed", 5, 20, 0, "clothes")
	b:put(1, "gun_crate", 8, 3, 0, "gunbox")
	b:patrol(1, 20, 18)
	b:light(1, 20, 14, 24)
	b:close()

	local y = Shell.yard(s, ZONE)
	-- The line itself: concrete, wire and one gap for the road.
	y.fence("z", 812, 780, 864, 10, { { 836, 846 } })
	y.fence("x", 864, 812, 940, 10, { { 882, 906 } })
	y.fence("z", 940, 780, 864, 10, { { 806, 816 } })
	y.put("barrier_arm", 894, 860, 0)
	y.put("guard_tower", 926, 850, 180)
	s:climb(926, -0.2, 844.4, 14)
	-- A chicane on the road in.
	y.put("jersey_barrier", 858, 786, 20)
	y.put("jersey_barrier", 876, 800, 20)
	y.put("jersey_barrier", 872, 826, 20)
	y.put("jersey_barrier", 892, 838, 20)
	y.put("sandbags", 874, 856, 0)
	y.put("sandbags", 914, 830, -40)
	y.put("army_tent", 920, 806, 90)
	y.put("medical_crate", 930, 822, -90, "medbox")
	y.put("truck_box", 838, 846, 80)
	y.put("wood_crate", 818, 856, 0, "crate")
	y.put("wood_crate", 902, 790, 20, "crate")
	y.put("container", 928, 784, 90)
	y.patrol({
		{ 866, 812 },
		{ 896, 822 },
		{ 893, 850 },
		{ 862, 850 },
		{ 906, 846 },
		{ 850, 792 },
		{ 932, 830 },
		{ 893, 872 },
	})
	y.enemy(886, 812, 0.4)
	return s
end

return Checkpoint
