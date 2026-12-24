--!strict
-- The mast on its hill, the operator's hut and a dug-in ring around them. You
-- call the helicopter here and hold the place until it comes.
local Dice = require("../Dice")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Radio hill"
local HIGH = 30 -- as in Plan.pads
local door, window = Shell.door, Shell.window

local RadioHill = {
	zone = ZONE,
	bounds = { x0 = -920, z0 = -90, x1 = -730, z1 = 90 },
	middle = { -831, 0 },
}

function RadioHill.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local b = Shell.of(s, ZONE)({
		x = -868,
		z = -38,
		w = 40,
		d = 24,
		storeys = { 12 },
		base = HIGH + 0.5,
		skin = { surface = "concrete", colour = { 186, 188, 180 }, thick = 0.6 },
		glass = "steel",
		broken = 0.4,
		front = "steel_door",
		inside = "inner_door",
	})
	b:outer(1, "south", { door(28), window(6, 16) })
	b:outer(1, "north", { window(24, 34) })
	b:outer(1, "west", { window(6, 14) })
	b:outer(1, "east", { door(12) })
	b:inner(1, "z", 20, 1, 23, { door(17) })
	b:put(1, "radio_rack", 29, 2.4, 0)
	b:put(1, "desk", 10, 7, 180, "shelf")
	b:put(1, "bunk_bed", 5, 18, 0, "clothes")
	b:put(1, "gun_crate", 17.6, 5, -90, "gunbox")
	b:put(1, "tool_cabinet", 37.6, 19, -90, "tools")
	b:quest(1, "radio_hill", 11, 3.6, 7)
	b:patrol(1, 28, 17)
	b:light(1, 28, 12, 24)
	b:light(1, 10, 12, 20)
	b:ladder(-1.6, 6, 0, 14.6)
	b:close()
	for _, p in
		{
			{ "office_chair", 29, 6.4, 170 },
			{ "office_chair", 10, 3.6, 20 },
			{ "filing_cabinet", 25, 21.6, 180 },
		} :: { { any } }
	do
		s:prop(p[1], -868 + p[2], HIGH + 0.5, -38 + p[3], p[4])
	end
	s:prop("wall_clock", -868 + 31, HIGH + 9.2, -38 + 23.3, 180)
	s:prop("fire_extinguisher", -868 + 39.3, HIGH + 4.6, -38 + 8, -90)
	b:hang("south", "wall_lamp", 28, 9.2, 0.1)
	b:hang("east", "wall_lamp", 12, 9.2, 0.1)
	b:hang("south", "sign_restricted", 21.6, 6.4, 0.1)
	s:prop("satellite_dish", -858, HIGH + 12.5, -30, 200, 0.55)
	s:prop("antenna", -836, HIGH + 12.5, -20, 0, 1.4)

	local y = Shell.yard(s, ZONE, HIGH - 0.2)
	y.put("radio_mast", -812, -28, 0)
	y.put("generator", -862, -4, 90)
	y.put("fuel_tank", -862, 16, 90)
	y.put("container", -846, 32, 90)
	y.put("satellite_dish", -796.5, -15, -60)
	-- Cover on every side of the pickup, none of it in the middle.
	y.put("sandbags", -806, 18, 60)
	y.put("sandbags", -832, 24, 0)
	y.put("sandbags", -850, 6, 90)
	y.put("sandbags", -834, -10.5, 180)
	y.put("jersey_barrier", -812, -12, 40)
	y.put("wood_crate", -808, 32, 20, "crate")
	y.put("medical_crate", -864, 28, 90, "medbox")
	y.put("wood_crate", -798, -34, 0, "crate")
	y.loot("weapon", -846, 0.3, 14, 30)
	y.patrol({
		{ -831, 0 },
		{ -800, 12 },
		{ -820, 34 },
		{ -856, 24 },
		{ -846, -8 },
		{ -820, -36 },
		{ -802, -8 },
		{ -838, 14 },
	})
	y.enemy(-818, 10, 0.45)
	y.enemy(-838, 14, 0.45)

	-- For looks from here on.
	for i = 0, 2 do
		y.put("mast_wire", -812, -28, 60 + i * 120, nil, HIGH - 0.6)
	end
	s:light(-812, HIGH + 81, -28, 40, 1, { 255, 60, 40 })
	for _, p in
		{
			{ "search_light", -802, 26, -30 },
			{ "search_light", -853, -11, 100 },
			{ "cable_reel", -831, 37, 20 },
			{ "oil_drum", -866, 23, 0 },
			{ "oil_drum", -863.4, 24, 40 },
			{ "pallet", -806, -36, 10 },
			{ "tyre_stack", -858, 36, 0 },
			{ "rock", -783, 3, 30 },
			{ "rock", -868, -40, 100 },
			{ "rock", -796, 36, 210 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4])
	end
	local r = Dice(83)
	for _, line in
		{
			{ -870, -41, -830, -39, 12 },
			{ -796, -40, -791, 38, 16 },
			{ -868, 36, -800, 39, 16 },
		}
	do
		for _ = 1, line[5] do
			s:prop(
				if r.between(0, 1) < 0.7 then "weed" else "shrub",
				r.between(line[1], line[3]),
				HIGH - 0.25,
				r.between(line[2], line[4]),
				r.between(0, 360),
				r.between(0.5, 1)
			)
		end
	end
	return s
end

return RadioHill
