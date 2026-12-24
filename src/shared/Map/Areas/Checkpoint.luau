--!strict
-- The south checkpoint on the quarantine line: pay the guard and walk out.
local Dice = require("../Dice")
local Hall = require("../Hall")
local Shell = require("../Shell")
local Sketch = require("../Sketch")
local Stories = require("../Stories")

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
		glass = "steel",
		front = "steel_door",
		inside = "inner_door",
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
	for _, p in
		{
			{ "office_chair", 20, 2.6, 10 },
			{ "filing_cabinet", 25.4, 12, -90 },
			{ "bin", 25.6, 25.6, 0 },
		} :: { { any } }
	do
		s:prop(p[1], 816 + p[2], 0.5, 800 + p[3], p[4])
	end
	s:prop("wall_clock", 816 + 22, 9, 827.3, 180)
	b:hang("east", "wall_lamp", 20, 9.2, 0.1)
	b:hang("west", "wall_lamp", 8, 9.2, 0.1)
	b:hang("north", "sign_quarantine", 14, 10.6, 0.1)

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

	-- For looks from here on.
	for x = 847, 879, 14 do
		y.put("wire_coil", x, 868, 0)
	end
	y.put("wire_coil", 915, 868, 0)
	y.put("wire_coil", 930, 868, 0)
	for _, z in { 786, 800 } do
		y.put("wire_coil", 807, z, 90)
	end
	s:prop("sign_quarantine", 868, 6.6, 863.4, 180)
	s:prop("sign_restricted", 916, 6, 863.4, 180)
	for _, p in
		{
			{ "stop_board", 880, 852, 180 },
			{ "stop_board", 852, 778, 180 },
			{ "search_light", 911, 852, 150 },
			{ "generator", 824, 793, 0 },
			{ "cone", 864, 792, 0 },
			{ "cone", 884, 806, 0 },
			{ "cone", 866, 833, 30 },
			{ "cone", 899, 832, 0 },
			{ "oil_drum", 857, 859, 0 },
			{ "oil_drum", 859.8, 858.4, 40 },
			{ "tyre_stack", 816, 836, 0 },
			{ "pallet", 910, 788, 14 },
			{ "cable_reel", 932, 794, 60 },
			{ "rock", 816, 782, 40 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4])
	end
	for _, m in { { 848, 860, 180 }, { 910, 782, 0 } } do
		y.put("flood_mast", m[1], m[2], m[3])
		s:light(m[1], 39, m[2], 60, 1, { 255, 236, 204 })
	end
	local r = Dice(23)
	for _, line in
		{
			{ 814, 780, 816, 862, 18 },
			{ 936, 780, 939, 860, 16 },
			{ 814, 866, 880, 872, 20 },
			{ 908, 866, 938, 872, 12 },
		}
	do
		Hall.weeds(s, r, line[1], line[2], line[3], line[4], line[5])
	end
	Stories.hang(s, ZONE)
	return s
end

return Checkpoint
