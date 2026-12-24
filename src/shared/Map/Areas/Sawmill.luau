--!strict
-- The sawmill on the logging road: saw hall, office, locked tool shed and the
-- log yard. Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Sawmill"
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local BOARDS: Sketch.Skin = { surface = "planks", colour = { 168, 142, 110 }, thick = 0.6 }
local INSIDE: Sketch.Skin = { surface = "planks", colour = { 186, 164, 134 }, thick = 0.4 }

type New = (Shell.Options) -> Shell.Shell

local function sawHall(new: New)
	local b = new({ x = -600, z = -670, w = 130, d = 90, storeys = { 24 }, skin = BOARDS, lining = INSIDE })
	b:outer(1, "west", holes(gate(48, 64, 14), windows(4, 40, 2, 9)))
	b:outer(1, "south", holes(gate(50, 66, 14), door(110), windows(4, 126, 5, 9, 4, 10)))
	b:outer(1, "east", holes(gate(50, 64), door(14), windows(4, 46, 2, 9)))
	b:outer(1, "north", holes(door(70), windows(4, 126, 5, 9, 4, 10)))
	-- Office in the north-east corner with a store on top, reached by stairs.
	b:inner(1, "z", 92, 1, 40, { door(30) }, 11)
	b:inner(1, "x", 40, 91.6, 129, nil, 11)
	b:deck(1, 11.4, 91.6, 1, 129, 40.4)
	b:flight(1, 0, 11, 88.8, 44.7, 5, "north")
	b:deck(1, 11, 86, 23, 91.6, 30.4)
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
	b:light(1, 40, 40, 50)
	b:light(1, 100, 66, 40)
	b:close()
end

local function shed(new: New)
	local b = new({ x = -442, z = -650, w = 50, d = 64, storeys = { 15 }, skin = BOARDS, lining = INSIDE })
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
end

local function logYard(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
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
