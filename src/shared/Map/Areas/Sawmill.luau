--!strict
-- The sawmill on the logging road: saw hall, office, locked tool shed and the
-- log yard.
local Dice = require("../Dice")
local Hall = require("../Hall")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Sawmill"
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local BOARDS: Sketch.Skin = { surface = "planks", colour = { 168, 160, 148 }, thick = 0.6 }
local INSIDE: Sketch.Skin = { surface = "planks", colour = { 224, 214, 198 }, thick = 0.4 }

local HALL: Hall.Roof = { x = -600, z = -670, w = 130, d = 90, high = 24 }
local SHEET: Sketch.Colour = { 132, 74, 58 } -- red tin roofs
local COOL: Sketch.Colour = { 236, 238, 236 }

type New = (Shell.Options) -> Shell.Shell

-- Adds windows high up in the wall, between the lower ones.
local function twoRows(low: { Sketch.Hole }, middles: { number }): { Sketch.Hole }
	local all = table.clone(low)
	for _, u in middles do
		table.insert(all, Shell.window(u - 5, u + 5, 15, 21))
	end
	return all
end

local function sawHall(new: New)
	local b = new({
		x = -600,
		z = -670,
		w = 130,
		d = 90,
		storeys = { 24 },
		skin = BOARDS,
		lining = INSIDE,
		floor = "screed",
		glass = "steel",
		broken = 0.45,
		front = "house_door",
		inside = "house_door",
		ceiling = false,
		bands = false,
		gable = { rise = 17, surface = "ribbed", colour = SHEET, plain = true },
	})
	b:outer(1, "west", holes(gate(48, 64, 14), windows(4, 40, 2, 9)))
	b:outer(
		1,
		"south",
		twoRows(holes(gate(50, 66, 14), door(110), windows(4, 126, 5, 9, 4, 10)), { 28.4, 77, 100 })
	)
	b:outer(1, "east", holes(gate(50, 64), door(14), windows(4, 46, 2, 9)))
	b:outer(1, "north", twoRows(holes(door(70), windows(4, 126, 5, 9, 4, 10)), { 28.4, 53, 79 }))
	-- Office in the north-east corner with a store on top, reached by stairs.
	b:inner(1, "z", 92, 1, 40, { door(30) }, 11)
	b:inner(1, "x", 40, 91.6, 129, nil, 11)
	b:deck(1, 11.4, 91.6, 1, 129, 40.4)
	b:flight(1, 0, 11, 88.8, 44.7, 5, "north")
	b:deck(1, 11, 86, 23, 91.6, 30.4)
	-- A catwalk from the store's roof to the high south windows, over the log yard.
	b:deck(1, 11.4, 123.4, 40.4, 129.2, 89.2)
	b:deck(1, 11.4, 71, 83.4, 123.4, 89.2)
	b:rail(1, 11.4, 123.6, 40.8, 123.6, 83.4)
	b:rail(1, 11.4, 71.2, 83.6, 123.4, 83.6)
	b:rail(1, 11.4, 71.2, 83.6, 71.2, 89)
	for _, x in { 74, 90, 106, 122 } do
		b.s:box(
			"steel",
			{ 126, 130, 132 },
			{ -600 + x - 0.3, 0.5, -587 + 0.6 },
			{ -600 + x + 0.3, 11.5, -587 + 1.2 }
		)
	end
	b.s:mark("EnemySpawn", -600 + 77, 11.9, -670 + 86.4, { Zone = ZONE, Danger = 0.5, Kind = "lookout" })
	b:put(1, "desk", 112, 10, 0, "shelf")
	b:put(1, "filing_cabinet", 95, 18, 90, "shelf")
	b:put(1, "safe", 126, 34, -90, "safe")
	b:quest(1, "sawmill", 113.6, 3.6, 10)
	b:loot(1, "weapon", 116, 11.5, 20, 40)
	b:loot(1, "clothes", 104, 11.5, 12)
	b:put(1, "band_saw", 28, 28, 90)
	b:put(1, "band_saw", 60, 28, 90)
	b:put(1, "roller_table", 44, 56, 0)
	b:put(1, "roller_table", 90, 56, 0)
	b:put(1, "plank_stack", 14, 78, 90)
	b:put(1, "plank_stack", 84, 78, 90)
	b:put(1, "wood_crate", 10, 10, 0, "crate")
	b:put(1, "workbench", 48, 3, 0, "tools")
	b:put(1, "tool_cabinet", 126, 48, -90, "tools")
	b:put(1, "wood_crate", 122, 82, 20, "crate")
	for _, p in { { 12, 52 }, { 44, 42 }, { 76, 40 }, { 58, 70 }, { 112, 72 }, { 104, 26 } } do
		b:patrol(1, p[1], p[2])
	end
	b:enemy(1, 74, 66, 0.4)
	b:close()
	Hall.trusses(b.s, HALL, "z", { 16, 32, 48, 64, 80, 96, 112 })
	Hall.lamps(b.s, HALL, 18, 46, {
		{ 24, 24 },
		{ 24, 64 },
		{ 56, 24 },
		{ 56, 64 },
		{ 88, 64, "dead" },
		{ 116, 64 },
	})
	-- The office has its own ceiling.
	for _, x in { 104, 120 } do
		b.s:prop(if x == 120 then "ceiling_light" else "ceiling_light_dead", -600 + x, 11.3, -650)
	end
	b.s:light(-480, 9.8, -650, 24, 1.2, COOL)
	for _, p in
		{
			{ "office_chair", 112, 14.6, 170 },
			{ "sawdust", 37.6, 20, 80 },
			{ "sawdust", 69.6, 19, 95 },
			{ "plank_loose", 70, 46, 70 },
			{ "plank_loose", 30, 68, 100 },
			{ "oil_drum", 4, 38 },
			{ "oil_drum", 4, 34.6, 40 },
			{ "compressor", 78, 4, 0 },
			{ "pallet", 98, 80, 4 },
			{ "coat_rack", 95, 36, 90 },
			{ "bin", 126, 24, -90 },
		} :: { { any } }
	do
		b.s:prop(p[1], -600 + p[2], 0.5, -670 + p[3], p[4])
	end
	b.s:prop("tool_board", -600 + 48, 7.4, -670 + 0.7, 0)
	b.s:prop("fire_extinguisher", -600 + 0.7, 5, -670 + 44, 90)
	b.s:prop("wall_clock", -600 + 104, 8.4, -670 + 39.4, 180)
	b:hang("south", "sign_timber", 58, 17.4, 0.1)
	b:hang("south", "wall_lamp", 58, 15, 0.1)
	b:hang("east", "wall_lamp", 57, 13.4, 0.1)
	b:hang("west", "wall_lamp", 56, 15, 0.1)
	-- Dust is blown out through the north wall into a heap.
	b.s:prop("chip_blower", -560, -0.2, -679.6, 0)
	local r = Dice(31)
	Hall.strew(b.s, r, { "dirt", "dirt", "oil" }, -598, -668, -512, -584, 16, 0.52)
end

local function shed(new: New)
	local b = new({
		x = -442,
		z = -650,
		w = 50,
		d = 64,
		storeys = { 15 },
		skin = BOARDS,
		lining = INSIDE,
		floor = "screed",
		glass = "steel",
		front = "house_door",
		inside = "house_door",
		bands = false,
		ceiling = { 186, 164, 134 },
		gable = { rise = 10, surface = "ribbed", colour = SHEET, plain = true },
	})
	b:outer(1, "west", holes(door(14), gate(36, 48, 11)))
	b:outer(1, "south", { door(38) })
	b:outer(1, "north", { Shell.window(20, 28, 9.5, 12) })
	b:outer(1, "east", { door(50) })
	b:inner(1, "x", 28, 1, 49, { door(30) })
	b:locked(1, "key_sawmill_shed", 0.5, 14, 90)
	b:locked(1, "key_sawmill_shed", 30, 28)
	b:put(1, "gun_crate", 40, 3.4, 0, "gunbox")
	b:put(1, "metal_shelf", 20, 3, 0, "tools")
	b:put(1, "medical_crate", 46, 20, -90, "medbox")
	b:put(1, "wood_crate", 12, 24, 0, "crate")
	b:put(1, "plank_stack", 22, 56, 90)
	b:put(1, "workbench", 46.6, 38, -90, "tools")
	b:patrol(1, 30, 42)
	b:light(1, 26, 16, 24)
	b:light(1, 26, 46, 24)
	b:close()
	for _, p in
		{
			{ "oil_drum", 4, 5 },
			{ "tyre_stack", 5, 32 },
			{ "metal_shelf", 34, 61.6, 180 },
			{ "plank_loose", 34, 46, 60 },
		} :: { { any } }
	do
		b.s:prop(p[1], -442 + p[2], 0.5, -650 + p[3], p[4])
	end
	b.s:prop("tool_board", -442 + 25, 7.2, -650 + 0.7, 0)
	b:hang("west", "sign_restricted", 14, 10, 0.1)
	b:hang("west", "wall_lamp", 42, 12.4, 0.1)
end

-- For looks: nothing here blocks a way.
local function clutter(s: Sketch.Sketch, y: Shell.Yard)
	for _, p in
		{
			{ "log_deck", -545, -481.6, 84 },
			{ "log_deck", -412, -508, 100 },
			{ "sawdust", -596, -574, 20 },
			{ "sawdust", -462, -590, 70 },
			{ "plank_loose", -494, -578, 70 },
			{ "plank_loose", -430, -574, 20 },
			{ "plank_loose", -396, -606, 100 },
			{ "pallet", -474, -574, 10 },
			{ "pallet", -464, -604, 0 },
			{ "oil_drum", -530, -683, 0 },
			{ "oil_drum", -527.4, -682, 50 },
			{ "tyre_stack", -450, -578, 0 },
			{ "tyre", -447, -575, 0 },
			{ "cable_reel", -606, -640, 30 },
			{ "cone", -604, -606, 0 },
			{ "stop_board", -632, -560, 60 },
			{ "ac_unit", -484, -672.4, 180 },
			{ "rock", -636, -690, 30 },
			{ "rock", -372, -690, 100 },
			{ "rock", -640, -480, 200 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4])
	end
	for _, m in { { -612, -566, 90 }, { -426, -580, 0 }, { -414, -470, 180 } } do
		y.put("flood_mast", m[1], m[2], m[3])
	end
	-- What is left of the fence along the back.
	for x = -636, -376, 10 do
		if (x < -580 or x > -520) and not (x > -470 and x < -440) then
			y.put("mesh_fence", x, -698, 0)
		end
	end
	local r = Dice(57)
	-- Bark and sawdust trodden into the ground, and ruts from the loader.
	Hall.strew(s, r, { "dirt", "dirt", "leaves" }, -598, -579, -470, -563, 8, 0.14)
	s:overlay("oil", -520, 0.145, -571, 8, 8, "up", 40)
	s:overlay("skid", -548, 0.15, -571, 6.6, 34, "up", 82)
	for _, line in
		{
			{ -638, -694, -602, -676, 16 },
			{ -470, -690, -380, -654, 26 },
			{ -390, -648, -378, -590, 12 },
			{ -638, -486, -380, -478, 34 },
			{ -640, -640, -628, -500, 14 },
		}
	do
		Hall.weeds(s, r, line[1], line[2], line[3], line[4], line[5])
	end
end

local function logYard(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
	y.pave("concrete", -600, -580, -468, -562) -- in front of the saw hall
	-- Log piles in rows: long lanes, short gaps.
	for i, x in { -560, -530, -500, -470, -440 } do
		y.put("log_stack", x, -536, 0)
		if i % 2 == 1 then
			y.put("log_stack", x, -500, 0)
		end
	end
	y.put("log_loader", -520, -498, 40)
	y.put("truck_logs", -584, -548, 32)
	y.put("plank_stack", -486, -566, 0)
	y.put("plank_stack", -456, -566, 0)
	y.put("container", -400, -560, 0)
	y.put("wood_crate", -404, -530, 0, "crate")
	y.put("dumpster", -456, -640, 90)
	y.put("log_stack", -390, -490, 90)
	y.put("wood_crate", -456, -600, 10, "crate")
	y.put("plank_stack", -384, -620, 0)
	y.put("fuel_tank", -540, -682, 0)
	y.put("plank_stack", -500, -682, 90)
	y.put("log_stack", -620, -600, 30)
	y.put("log_stack", -626, -512, 30)
	y.put("medical_crate", -447, -654, 0, "medbox")
	y.put("jersey_barrier", -620, -660, 60)
	y.loot("weapon", -520, 0.3, -520, 20)
	y.patrol({
		{ -610, -620 },
		{ -545, -515 },
		{ -485, -515 },
		{ -455, -515 },
		{ -470, -576 },
		{ -520, -570 },
		{ -455, -620 },
		{ -400, -574 },
		{ -520, -678 },
		{ -384, -660 },
	})
	y.enemy(-428, -508, 0.35)
	y.enemy(-460, -682, 0.35)
	y.enemy(-544, -562, 0.4)
	clutter(s, y)
end

local Sawmill = {
	zone = ZONE,
	bounds = { x0 = -680, z0 = -720, x1 = -350, z1 = -450 },
	middle = { -505, -585 },
}

function Sawmill.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local new = Shell.of(s, ZONE)
	sawHall(new)
	shed(new)
	logYard(s)
	return s
end

return Sawmill
