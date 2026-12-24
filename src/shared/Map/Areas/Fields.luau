--!strict
-- What stands in the open land between the areas, so that crossing it is a
-- choice between routes and not a run through nothing: hay barns with a little
-- loot, burnt-down farms, boulders, clumps of trees. tools/map/fight.py measures
-- how far any spot is from cover.
local Dice = require("../Dice")
local Ground = require("../Ground")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Fields"
local door, window = Shell.door, Shell.window

local Fields = {
	zone = ZONE,
	bounds = { x0 = -1000, z0 = -1000, x1 = 1000, z1 = 1000 },
	middle = { 0, 0 },
}

type Put = (id: string, x: number, z: number, turn: number?, scale: number?, sink: number?) -> ()

type Barn = { x: number, z: number, long: "x" | "z" }

-- Barns: the corner, and which way the long side runs.
Fields.barns = {
	{ x = -338, z = -172, long = "x" }, -- factory road, west of the junction
	{ x = 348, z = -328, long = "z" }, -- between factory and rail yard
	{ x = -520, z = -78, long = "x" }, -- west meadow
	{ x = 608, z = 388, long = "z" }, -- station to checkpoint
	{ x = -150, z = 618, long = "x" }, -- canal road
	{ x = 850, z = 364, long = "x" }, -- eastern fields
	{ x = -640, z = 534, long = "x" }, -- south-west
	{ x = 642, z = 784, long = "x" }, -- south bank
} :: { Barn }

-- Burnt-down farms: only the foundations and the chimney stand.
local RUINS = { { -300, 92, 12 }, { 320, 806, -8 }, { 88, -238, 85 } }

-- Camps in the forests, where nobody would look: x, z, turn.
local CAMPS = {
	{ 812, -846, 30 }, -- north-east
	{ -872, -716, 200 }, -- north-west, off the logging road
	{ -850, 300, 80 }, -- west
	{ -842, 916, 150 }, -- south-west
	{ 640, 930, -20 }, -- south
}

-- Smaller cover: what, where, turned how far.
local COVER: { { any } } = {
	{ "rocks", -940, 652, 20 }, -- both sides of the squad's way out
	{ "copse", -962, 618, 0 },
	{ "copse", 944, 262, 60 }, -- between a start and the rail yard
	{ "racks", -271, -915, 105 },
	{ "racks", -137, -967, 330 },
	{ "racks", -75, -923, 60 },
	{ "windfall", -9, -929, 120 },
	{ "copse", 55, -969, 255 },
	{ "copse", 133, -939, 270 },
	{ "racks", 215, -927, 225 },
	{ "racks", 353, -921, 225 },
	{ "heap", 417, -945, 315 },
	{ "windfall", 453, -901, 285 },
	{ "copse", 457, -763, 180 },
	{ "windfall", -331, -601, 0 },
	{ "copse", -331, -513, 135 },
	{ "windfall", 407, -527, 345 },
	{ "racks", 473, -571, 330 },
	{ "racks", 503, -699, 120 },
	{ "copse", 519, -625, 120 },
	{ "copse", 571, -589, 240 },
	{ "copse", 641, -591, 165 },
	{ "rocks", 679, -535, 75 },
	{ "rocks", 747, -525, 165 },
	{ "windfall", 847, -525, 330 },
	{ "copse", 927, -525, 165 },
	{ "heap", -671, -261, 180 },
	{ "heap", -605, -263, 210 },
	{ "copse", -597, -319, 105 },
	{ "heap", -467, -333, 270 },
	{ "windfall", -463, -263, 330 },
	{ "copse", -339, -441, 45 },
	{ "racks", -295, -251, 150 },
	{ "heap", -177, -313, 120 },
	{ "copse", -167, -257, 330 },
	{ "rocks", -123, -337, 60 },
	{ "heap", -25, -313, 225 },
	{ "heap", 25, -257, 45 },
	{ "rocks", 49, -313, 45 },
	{ "heap", 163, -297, 330 },
	{ "rocks", 221, -255, 180 },
	{ "racks", 277, -319, 195 },
	{ "racks", 393, -379, 195 },
	{ "copse", 969, -399, 330 },
	{ "racks", 969, -461, 30 },
	{ "heap", -685, -99, 135 },
	{ "rocks", -671, -13, 180 },
	{ "racks", -611, -209, 30 },
	{ "windfall", -583, -11, 255 },
	{ "racks", -569, -83, 180 },
	{ "copse", -537, -247, 60 },
	{ "racks", -525, -141, 240 },
	{ "racks", -485, -203, 180 },
	{ "racks", -463, -3, 315 },
	{ "racks", -393, -15, 90 },
	{ "windfall", -387, -225, 315 },
	{ "racks", -291, -95, 165 },
	{ "rocks", -207, -15, 135 },
	{ "heap", -181, -175, 210 },
	{ "rocks", -49, -159, 165 },
	{ "copse", -33, -233, 345 },
	{ "windfall", 159, -215, 75 },
	{ "rocks", 231, -193, 60 },
	{ "copse", 273, -49, 345 },
	{ "windfall", 283, -245, 15 },
	{ "copse", 343, -221, 135 },
	{ "racks", 361, -133, 225 },
	{ "windfall", 387, -23, 30 },
	{ "windfall", 969, -93, 345 },
	{ "rocks", 969, -15, 345 },
	{ "windfall", -633, 119, 45 },
	{ "copse", -627, 29, 45 },
	{ "windfall", -483, 115, 60 },
	{ "heap", -375, 127, 165 },
	{ "rocks", -351, 33, 150 },
	{ "copse", -293, 5, 75 },
	{ "heap", -233, 127, 345 },
	{ "racks", -215, 235, 45 },
	{ "copse", 325, 11, 15 },
	{ "rocks", 375, 137, 345 },
	{ "rocks", 501, 129, 60 },
	{ "windfall", 587, 207, 180 },
	{ "heap", 619, 121, 345 },
	{ "windfall", 685, 121, 330 },
	{ "windfall", 757, 123, 60 },
	{ "heap", 771, 185, 315 },
	{ "heap", 907, 161, 300 },
	{ "heap", 929, 105, 285 },
	{ "rocks", 969, 47, 195 },
	{ "rocks", -685, 365, 285 },
	{ "copse", -685, 425, 165 },
	{ "windfall", -233, 475, 225 },
	{ "copse", -215, 351, 60 },
	{ "racks", -49, 463, 165 },
	{ "heap", 25, 485, 345 },
	{ "heap", 79, 423, 30 },
	{ "heap", 101, 489, 120 },
	{ "heap", 137, 423, 315 },
	{ "windfall", 531, 391, 90 },
	{ "heap", 563, 455, 240 },
	{ "rocks", 613, 331, 90 },
	{ "windfall", 617, 479, 165 },
	{ "rocks", 671, 315, 300 },
	{ "windfall", 775, 251, 315 },
	{ "windfall", 795, 381, 240 },
	{ "racks", 905, 315, 120 },
	{ "heap", 921, 415, 15 },
	{ "rocks", -953, 545, 105 },
	{ "racks", -863, 587, 195 },
	{ "copse", -795, 543, 165 },
	{ "rocks", -691, 541, 135 },
	{ "heap", -689, 647, 315 },
	{ "rocks", -617, 639, 210 },
	{ "racks", -151, 559, 300 },
	{ "windfall", -81, 569, 105 },
	{ "heap", -29, 545, 300 },
	{ "heap", 25, 581, 15 },
	{ "heap", 121, 647, 330 },
	{ "rocks", 583, 537, 15 },
	{ "rocks", 695, 601, 195 },
	{ "copse", 787, 577, 345 },
	{ "copse", 885, 523, 165 },
	{ "rocks", 909, 595, 345 },
	{ "heap", 969, 639, 315 },
	{ "rocks", 969, 579, 105 },
	{ "heap", -741, 777, 255 },
	{ "heap", -679, 769, 75 },
	{ "heap", -455, 761, 180 },
	{ "heap", -69, 777, 135 },
	{ "heap", 147, 769, 150 },
	{ "heap", 239, 769, 120 },
	{ "heap", 515, 753, 285 },
	{ "heap", 593, 753, 0 },
}

local BOARDS: Sketch.Skin = { surface = "planks", colour = { 122, 104, 88 }, thick = 0.5 }
local INSIDE: Sketch.Skin = { surface = "planks", colour = { 150, 128, 104 }, thick = 0.3 }
local OUT: { [string]: { number } } =
	{ south = { 0, 1 }, north = { 0, -1 }, east = { 1, 0 }, west = { -1, 0 } }
local LOOT = { "tools", "crate", "clothes", "weapon" }

local function barn(s: Sketch.Sketch, put: Put, i: number, about: Barn)
	local w, d = 32, 22
	if about.long == "z" then
		w, d = d, w
	end
	local low, high = math.huge, -math.huge
	for x = about.x - 2, about.x + w + 2, 4 do
		for z = about.z - 2, about.z + d + 2, 4 do
			local y = Ground.height(x, z)
			low, high = math.min(low, y), math.max(high, y)
		end
	end
	local base = high + 0.5
	-- A dry stone footing, down to the lowest ground.
	s:box(
		"concrete",
		{ 150, 148, 140 },
		{ about.x - 0.4, low - 1.5, about.z - 0.4 },
		{ about.x + w + 0.4, base - 1.02, about.z + d + 0.4 }
	)
	local b = Shell.of(s, ZONE)({
		x = about.x,
		z = about.z,
		w = w,
		d = d,
		storeys = { 11 },
		base = base,
		skin = BOARDS,
		lining = INSIDE,
		floor = "planks",
		glass = "steel",
		broken = 0.6,
		front = "house_door",
		inside = "house_door",
		ceiling = false,
		bands = false,
		gable = { rise = 7, surface = "ribbed", colour = { 120, 84, 70 }, plain = true },
	})
	-- Two ways in on opposite sides and a window in each end.
	local function wide(at: number)
		return Shell.gate(at - 3.5, at + 3.5, 8.6)
	end
	if about.long == "x" then
		b:outer(1, "south", { wide(9) })
		b:outer(1, "north", { door(24) })
		b:outer(1, "west", { window(9, 14) })
		b:outer(1, "east", { window(8, 13) })
	else
		b:outer(1, "east", { wide(9) })
		b:outer(1, "west", { door(24) })
		b:outer(1, "north", { window(9, 14) })
		b:outer(1, "south", { window(8, 13) })
	end
	-- Steps down to the grass outside both doors.
	local doors = if about.long == "x"
		then { { 9, d, "south" }, { 24, 0, "north" } }
		else { { w, 9, "east" }, { 0, 24, "west" } }
	for _, at in doors :: { { any } } do
		local x, z = about.x + at[1], about.z + at[2]
		local out = OUT[at[3]]
		for k = 1, 3 do
			local far = 0.4 + k * 1.3
			local half = if k == 1 then 3.4 else 3.4 - k * 0.2
			local x0, x1 = x + math.min(0, out[1] * far), x + math.max(0, out[1] * far)
			local z0, z1 = z + math.min(0, out[2] * far), z + math.max(0, out[2] * far)
			if out[1] == 0 then
				x0, x1 = x - half, x + half
			else
				z0, z1 = z - half, z + half
			end
			local top = base - k * 0.95
			if top > low - 0.4 then
				s:box("concrete", { 150, 148, 140 }, { x0, low - 1.4, z0 }, { x1, top, z1 })
			end
		end
	end
	local function at(u: number, v: number): (number, number)
		if about.long == "x" then
			return u, v
		end
		return v, u
	end
	local kind = LOOT[i % #LOOT + 1]
	local x, z = at(28.4, 17.6)
	b:put(1, "wood_crate", x, z, 12, "crate")
	x, z = at(28.6, 6)
	b:loot(1, kind, x, 0.3, z, 40)
	x, z = at(3.4, 4)
	b:put(1, "round_bale", x, z, 0)
	x, z = at(16.5, 18.4)
	b:put(1, "round_bale", x, z, 90)
	b:close()
	x, z = at(27.6, 3)
	s:prop("pallet", about.x + x, base, about.z + z, 6)
end

local function ruin(s: Sketch.Sketch, put: Put, x: number, z: number, turn: number)
	local a = math.rad(turn)
	local y = Ground.height(x, z)
	local function wall(surface: string, u: number, v: number, w: number, d: number, high: number)
		local px, pz = x + u * math.cos(a) + v * math.sin(a), z - u * math.sin(a) + v * math.cos(a)
		s:box(
			surface,
			if surface == "brick" then { 150, 112, 98 } else { 142, 140, 132 },
			{ px - w / 2, y - 3, pz - d / 2 },
			{ px + w / 2, y + high, pz + d / 2 },
			{ turn = { 0, turn, 0 } }
		)
	end
	-- Stone foundation, 40 by 26, with gaps where walls and doors were.
	wall("concrete", -13, -13, 14, 1.8, 3.6)
	wall("concrete", 10, -13, 16, 1.8, 2.9)
	wall("concrete", -19.1, -2, 1.8, 20, 3.2)
	wall("concrete", -9, 13, 22, 1.8, 3.4)
	wall("concrete", 19.1, 5, 1.8, 17.8, 3.9)
	wall("concrete", 12, 13, 8, 1.8, 2.4)
	-- The chimney with its hearth, seen from far off.
	wall("brick", 3, 0, 6.4, 5, 5.4)
	wall("brick", 3.4, 0, 3.6, 3.4, 21)
	for i, p in { { -10, -6, 30 }, { 11, 6, 200 }, { -4, 7, 100 }, { 9, -8, 10 } } do
		local px, pz = x + p[1], z + p[2]
		put(if i == 3 then "stone_heap" else "rubble", px, pz, p[3], if i == 3 then 0.55 else 1.3, 0.3)
	end
end

-- Groups of things round a middle point; the turn swings the whole group.
local function round(put: Put, x: number, z: number, turn: number, list: { { any } })
	local a = math.rad(turn)
	for _, p in list do
		local u, v = p[2], p[3]
		put(
			p[1],
			x + u * math.cos(a) + v * math.sin(a),
			z - u * math.sin(a) + v * math.cos(a),
			turn + (p[4] or 0),
			p[5],
			p[6]
		)
	end
end

local TREES = { "birch_tall", "birch_mid", "birch_mid", "spruce_mid", "spruce_small", "birch_tall" }

local GROUPS: { [string]: (put: Put, x: number, z: number, turn: number, dice: Dice.Dice) -> () } = {
	-- Birches and spruces round a boulder nobody could plough away.
	copse = function(put, x, z, turn, dice)
		round(put, x, z, turn, {
			{ "boulders", 0, 0, 0, 1.15, 0.5 },
			{ "boulder", 13, 9, 60 },
			{ "shrub", -7, 6, 20, 1.2 },
			{ "shrub", 5, -7, 80 },
		})
		for i = 1, 7 do
			local a, far = i * 0.9 + dice.between(-0.25, 0.25), dice.between(8, 17)
			put(
				dice.pick(TREES),
				x + math.cos(a) * far,
				z + math.sin(a) * far,
				dice.between(0, 360),
				dice.between(0.8, 1.15)
			)
		end
	end,
	windfall = function(put, x, z, turn)
		round(put, x, z, turn, {
			{ "fallen_spruce", 0, 0 },
			{ "boulder", 9, 9, 40, 0.9 },
			{ "birch_mid", -4, -9 },
			{ "shrub", 4, -4, 50, 1.1 },
		})
	end,
	heap = function(put, x, z, turn)
		round(put, x, z, turn, {
			{ "stone_heap", 0, 0 },
			{ "shrub", 6.4, 2, 0, 1.1 },
			{ "birch_mid", -7, 2, 0, 0.8 },
		})
	end,
	rocks = function(put, x, z, turn)
		round(put, x, z, turn, {
			{ "boulders", 0, 0, 0, 1.2, 0.4 },
			{ "boulder", -11, 7, 130 },
			{ "rock", 8, 6, 20 },
			{ "rock", -6, -5, 80, 0.8 },
		})
	end,
	-- Hay drying on wires: hides you, and stops nothing.
	racks = function(put, x, z, turn)
		round(put, x, z, turn, {
			{ "hay_rack", -11, -4, 0, nil, 0.5 },
			{ "hay_rack", 13, -2, 4, nil, 0.5 },
			{ "boulder", 1, 6, 20 },
		})
	end,
}

local function camp(s: Sketch.Sketch, put: Put, i: number, x: number, z: number, turn: number)
	round(put, x, z, turn, {
		{ "army_tent", 0, -3, 0, nil, 0.1 },
		{ "log_pile", -11, 7, 60 },
		{ "boulder", 9, 11, 130 },
		{ "oil_drum", 5, 6, 0, nil, 0.1 },
	})
	local a = math.rad(turn)
	for k, p in { { "wood_crate", -4.4, -5, "crate" }, { "gun_crate", 3.6, -6, "gunbox" } } :: { { any } } do
		if k == 2 and i % 2 == 0 then
			p = { "medical_crate", 4, -5.6, "medbox" }
		end
		local u, v = p[2] :: number, p[3] :: number
		local px, pz = x + u * math.cos(a) + v * math.sin(a), z - u * math.sin(a) + v * math.cos(a)
		local yard = Shell.yard(s, ZONE, Ground.height(px, pz) - 0.1)
		yard.put(p[1] :: string, px, pz, turn, p[4] :: string)
	end
end

-- Where Woods must not plant trees: x, z, radius.
function Fields.clearings(): { { number } }
	local list = {}
	for _, b in Fields.barns do
		local w, d = 32, 22
		if b.long == "z" then
			w, d = d, w
		end
		table.insert(list, { b.x + w / 2, b.z + d / 2, 26 })
	end
	for _, r in RUINS do
		table.insert(list, { r[1], r[2], 27 })
	end
	for _, c in CAMPS do
		table.insert(list, { c[1], c[2], 17 })
	end
	for _, c in COVER do
		table.insert(
			list,
			{ c[2], c[3], if c[1] == "racks" then 26 elseif c[1] == "windfall" then 17 else 12 }
		)
	end
	return list
end

function Fields.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local dice = Dice(77)
	local put: Put = function(id, x, z, turn, scale, sink)
		if math.min(Ground.offRoad(x, z), (Ground.offPad(x, z))) < 6 then
			return
		end
		s:prop(id, x, Ground.height(x, z) - (sink or 0.3), z, turn or 0, scale)
	end
	for i, about in Fields.barns do
		barn(s, put, i, about)
	end
	for _, r in RUINS do
		ruin(s, put, r[1], r[2], r[3])
	end
	for i, c in CAMPS do
		camp(s, put, i, c[1], c[2], c[3])
	end
	for _, c in COVER do
		GROUPS[c[1]](put, c[2], c[3], c[4], dice)
	end
	return s
end

return Fields
