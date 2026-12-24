--!strict
-- The Kestner chemical works: the most dangerous and the richest part of the map.
-- Process hall in the west, laboratory in the north-east, the Foreman's
-- building in the south-east, offices and canteen by the main gate.
local Dice = require("../Dice")
local Hall = require("../Hall")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Factory"
local CREW = "Foreman's building" -- a zone of its own, so he and his guards stay home
local door, gate, windows, holes = Shell.door, Shell.gate, Shell.windows, Shell.holes

local BRICK: Sketch.Skin = { surface = "brick", colour = { 172, 112, 92 }, thick = 0.6 }
local PANEL: Sketch.Skin = { surface = "concrete", colour = { 186, 184, 176 }, thick = 0.6 }
local BARE: Sketch.Skin = { surface = "concrete", colour = { 196, 196, 190 }, thick = 0.4 }

local TILE: Sketch.Colour = { 126, 148, 138 }

local PROCESS: Hall.Roof = { x = -230, z = -800, w = 290, d = 220, high = 44 }
local PRESSES: Hall.Roof = { x = 89, z = -641, w = 181, d = 201, base = 18.5, high = 14 }
local BOILERS: Hall.Roof = { x = -10, z = -545, w = 70, d = 90, high = 18 }

-- A ceiling lamp in a room lower than its hall.
local function lamp(s: Sketch.Sketch, x: number, y: number, z: number, range: number, turn: number?)
	s:prop("ceiling_light", x, y, z, turn)
	s:light(x, y - 1, z, range, 1.2, { 236, 238, 236 })
end

local function processHall(new: (Shell.Options) -> Shell.Shell)
	local b = new({
		x = -230,
		z = -800,
		w = 290,
		d = 220,
		storeys = { 44 },
		skin = BRICK,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "north", holes(gate(222, 236), door(70), windows(50, 285, 9, 14, 22, 36)))
	b:outer(1, "south", holes(gate(70, 84), gate(228, 242), windows(50, 285, 9, 14, 22, 36)))
	b:outer(1, "west", holes(door(135), door(20), windows(5, 215, 7, 8, 5, 10)))
	b:outer(1, "east", holes(door(40), gate(150, 162), windows(5, 215, 7, 14, 22, 36)))
	-- Reaction hall in the west, packing hall in the east.
	b:inner(1, "z", 170, 1, 219, { gate(28, 42), door(104), gate(172, 186) })
	-- Service rooms along the west wall, with the control room on top of them.
	b:inner(1, "z", 46, 1, 219, { door(24), door(80), door(135), door(188) }, 14.6)
	for _, z in { 50, 110, 160 } do
		b:inner(1, "x", z, 1, 45.6, if z == 110 then { door(12) } else nil, 14.6)
	end
	b:deck(1, 15, 1, 1, 46.4, 219)
	for _, at in { { 60, 40.5 }, { 180, 160.5 } } do
		b:flight(1, 0, 15, 49.4, at[1], 5, "north")
		b:deck(1, 15, 46.4, at[2] - 7, 52, at[2])
	end
	-- Control room: windows over the hall, a door at each end.
	local up = 15
	for _, z in { 74, 146 } do
		b.s:wall({
			along = "x",
			from = -229,
			to = -184,
			at = -800 + z,
			low = b:level(1) + up,
			high = b:level(1) + up + 11,
			skins = { BARE, BARE },
			holes = { { from = -200, to = -195.6, low = b:level(1) + up, high = b:level(1) + up + 8 } },
		})
	end
	b.s:wall({
		along = "z",
		from = -725.2,
		to = -654,
		at = -184.8,
		low = b:level(1) + up,
		high = b:level(1) + up + 11,
		skins = { BARE, BARE },
		holes = {
			{ from = -720, to = -700, low = b:level(1) + up + 3, high = b:level(1) + up + 9 },
			{ from = -692, to = -687.6, low = b:level(1) + up, high = b:level(1) + up + 8 },
			{ from = -680, to = -660, low = b:level(1) + up + 3, high = b:level(1) + up + 9 },
		},
	})
	b.s:box(
		"concrete",
		{ 180, 180, 176 },
		{ -229, b:level(1) + up + 11, -726 },
		{ -184, b:level(1) + up + 12, -653.2 }
	)
	-- Catwalks: from the control room between the vats to the far wall and down.
	b:deck(1, 15, 46.4, 107, 160, 113)
	b:deck(1, 15, 160, 20, 168, 180)
	b:flight(1, 0, 15, 164, 199.5, 6, "north")
	for _, x in { 76, 106, 136 } do
		for _, z in { 38, 82, 138, 184 } do
			b:put(1, "vat", x, z, 0)
		end
	end
	b:put(1, "pipe_manifold", 91, 60, 0)
	b:put(1, "pipe_manifold", 121, 160, 90)
	b:put(1, "barrel_pallet", 58, 140, 10)
	b:put(1, "barrel_pallet", 62, 20, 0)
	b:put(1, "wood_crate", 152, 60, 20, "crate")
	b:put(1, "barrel_pallet", 152, 110, 0)
	b:put(1, "wood_crate", 91, 200, 70, "crate")
	-- Service rooms: switch room, pumps, store, workshop.
	b:put(1, "switch_cabinet", 12, 3.2, 0)
	b:put(1, "switch_cabinet", 22, 3.2, 0)
	b:put(1, "switch_cabinet", 32, 3.2, 0)
	b:put(1, "tool_cabinet", 43, 40, -90, "tools")
	b:put(1, "pump_set", 14, 66, 0)
	b:put(1, "pump_set", 14, 94, 0)
	b:put(1, "tool_cabinet", 42, 104, -90, "tools")
	b:put(1, "metal_shelf", 20, 157.8, 180, "shelf")
	b:put(1, "metal_shelf", 34, 157.8, 180, "tools")
	b:put(1, "metal_shelf", 24, 112.4, 0, "shelf")
	b:put(1, "workbench", 20, 162.4, 0, "tools")
	b:put(1, "workbench", 20, 216.6, 180, "tools")
	b:put(1, "lathe", 14, 190, 90)
	-- Packing hall.
	for _, z in { 60, 96, 132 } do
		b:put(1, "conveyor", 226, z, 0)
	end
	for _, x in { 186, 204 } do
		for _, z in { 24, 196 } do
			b:put(1, "pallet_rack", x, z, 90)
		end
	end
	b:put(1, "pallet_rack", 266, 26, 0)
	b:put(1, "pallet_rack", 272, 200, 0)
	b:put(1, "filling_machine", 188, 78, 0)
	b:put(1, "filling_machine", 188, 126, 0)
	b:put(1, "forklift", 262, 178, 30)
	b:put(1, "barrel_pallet", 262, 80, 0)
	b:put(1, "barrel_pallet", 270, 116, 20)
	b:put(1, "wood_crate", 204, 114, 10, "crate")
	b:put(1, "gun_crate", 282, 134, -90, "gunbox")
	b:put(1, "wood_crate", 282, 60, -90, "crate")
	b:put(1, "crate_wall", 236, 172, 0)
	b:put(1, "crate_wall", 236, 188, 0)
	b:put(1, "crate_wall", 236, 30, 90)
	b:put(1, "crate_wall", 250, 30, 90)
	for i = 0, 2 do
		b:put(1, "barrel_pallet", 200 + i * 6, 164, i * 4)
		b:put(1, "barrel_pallet", 284, 82 + i * 6, i * 5)
	end
	b:put(1, "switch_cabinet", 200, 217.2, 180)
	b:put(1, "tool_cabinet", 174, 100, 90)
	b:put(1, "workbench", 174, 142, 90)
	-- Control room.
	local base = b:level(1) + up
	local zone = Shell.yard(b.s, ZONE, base)
	zone.put("control_desk", -190, -712, -90, nil, base)
	zone.put("control_desk", -190, -668, -90, "shelf", base)
	zone.put("filing_cabinet", -227.4, -700, 90, "shelf", base)
	zone.put("safe", -226, -660, 90, "safe", base)
	b:patrol(1, 60, 110)
	b:patrol(1, 91, 110)
	b:patrol(1, 121, 60)
	b:patrol(1, 156, 145)
	b:patrol(1, 30, 24)
	b:patrol(1, 30, 80)
	b:patrol(1, 30, 188)
	b:patrol(1, 210, 40)
	b:patrol(1, 250, 114)
	b:patrol(1, 210, 176)
	b:enemy(1, 121, 111, 0.65)
	b:enemy(1, 246, 160, 0.6)
	-- Railings along the catwalks and the roofs of the service rooms.
	for _, r in
		{
			{ 46.4, 1, 46.4, 33 },
			{ 46.4, 41, 46.4, 73 },
			{ 46.4, 161, 46.4, 219 },
			{ 46.4, 33.5, 52, 33.5 },
			{ 52, 33.5, 52, 40.5 },
			{ 46.4, 153.5, 52, 153.5 },
			{ 52, 153.5, 52, 160.5 },
			{ 47, 107, 160, 107 },
			{ 47, 113, 160, 113 },
			{ 160, 20, 160, 107 },
			{ 160, 113, 160, 180 },
			{ 160, 20, 168, 20 },
		}
	do
		b:rail(1, 15, r[1], r[2], r[3], r[4])
	end
	local columns = {}
	for _, x in { 72, 144, 196, 220, 244, 268 } do
		for _, z in if x < 170 then { 61, 160 } else { 76, 148 } do
			table.insert(columns, { x, z })
		end
	end
	Hall.columns(b.s, PROCESS, 39.6, columns)
	Hall.trusses(b.s, PROCESS, "z", { 24, 48, 72, 96, 120, 144, 196, 220, 244, 268 })
	Hall.skylights(b, PROCESS, 90, {
		{ 84, 40 },
		{ 84, 110 },
		{ 84, 180 },
		{ 132, 40 },
		{ 132, 110 },
		{ 132, 180 },
		{ 208, 60 },
		{ 208, 160 },
		{ 256, 60 },
		{ 256, 160 },
	})
	Hall.lamps(b.s, PROCESS, 33, 80, {
		{ 60, 20 },
		{ 60, 110, "dead" },
		{ 60, 200 },
		{ 91, 60 },
		{ 91, 160 },
		{ 121, 20, "dead" },
		{ 121, 110 },
		{ 121, 200 },
		{ 152, 60 },
		{ 152, 160, "dead" },
		{ 205, 40 },
		{ 205, 110 },
		{ 205, 180, "dead" },
		{ 262, 40, "dead" },
		{ 262, 110 },
		{ 262, 180 },
	})
	for _, z in { 24, 80, 135, 188 } do
		lamp(b.s, -207, 15, -800 + z, 34, 90)
	end
	for _, z in { 92, 128 } do
		lamp(b.s, -207, 26.4, -800 + z, 30, 90)
	end
	-- Pipes over the reactors, along the walls and down to the ground.
	for _, z in { 38, 82, 138, 184 } do
		for i = 0, 3 do
			b.s:prop("pipe_run", -230 + 62 + i * 24, 35, -800 + z)
		end
	end
	for z = 20, 200, 24 do
		b.s:prop("wall_pipes", -60.6, 24, -800 + z, -90)
	end
	for x = 190, 270, 24 do
		b.s:prop("wall_pipes", -230 + x, 16, -581, 180)
	end
	Hall.outside(b.s, PROCESS)
	b:close()
end

local function laboratory(new: (Shell.Options) -> Shell.Shell)
	local b = new({
		x = 89,
		z = -821,
		w = 181,
		d = 151,
		storeys = { 14, 14 },
		skin = PANEL,
		floor = "tiles",
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		lit = 0.65,
	})
	for storey = 1, 2 do
		local ground = storey == 1
		b:outer(storey, "north", holes(windows(3, 178, 10, 9)))
		b:outer(
			storey,
			"south",
			holes(if ground then { door(20), gate(134, 146, 10) } else {}, windows(3, 178, 10, 9))
		)
		b:outer(
			storey,
			"west",
			holes(if ground then { door(73, 7) } else {}, windows(4, 62, 3, 9), windows(86, 146, 3, 9))
		)
		b:outer(
			storey,
			"east",
			holes(if ground then { door(73, 7) } else {}, windows(4, 62, 3, 9), windows(86, 146, 3, 9))
		)
	end
	-- Ground floor: a corridor right through, labs north, stores south.
	b:inner(1, "x", 66, 1, 180, { door(22), door(68), door(112), gate(150, 162, 9) })
	b:inner(1, "x", 80, 1, 180, { gate(14, 26, 9), door(70), door(98), door(150) })
	b:inner(1, "z", 45, 1, 65.6, { door(30) })
	b:inner(1, "z", 90, 1, 65.6, { door(20) })
	b:inner(1, "z", 135, 1, 65.6, { door(50) })
	b:inner(1, "z", 50, 80.4, 150, { door(136) })
	b:inner(1, "z", 116, 80.4, 150, { door(120) })
	-- Two staircases, at opposite ends.
	b:dogleg(1, 6, 92, 6, "south")
	b:dogleg(1, 160, 20, 6, "north")
	-- Upstairs: the cold lab behind a keycard, offices, a meeting room.
	b:inner(2, "x", 66, 1, 180, { door(22), door(112), gate(150, 162, 9) })
	b:inner(2, "x", 80, 1, 180, { gate(8, 26, 9), door(80), door(130) })
	b:inner(2, "z", 45, 1, 65.6)
	b:inner(2, "z", 135, 1, 65.6)
	b:inner(2, "z", 50, 80.4, 150, { door(130) })
	b:inner(2, "z", 110, 80.4, 150, { door(140) })
	b:locked(2, "key_factory_lab", 112, 66)
	for _, x in { 12, 30 } do
		b:put(1, "lab_bench", x, 20, 0, if x == 12 then "medical" else nil)
		b:put(1, "lab_bench", x, 44, 0, if x == 30 then "shelf" else nil)
	end
	for _, x in { 58, 78 } do
		b:put(1, "lab_bench", x, 32, 90, if x == 78 then "medical" else nil)
	end
	b:put(1, "fume_hood", 58, 3, 0)
	b:put(1, "fume_hood", 72, 3, 0, "medical")
	b:put(1, "lab_bench", 104, 24, 0)
	b:put(1, "lab_bench", 122, 24, 0, "shelf")
	b:put(1, "specimen_fridge", 94, 50, 90, "medical")
	b:put(1, "medical_crate", 132.6, 12, -90, "medbox")
	b:put(1, "metal_shelf", 62, 148.4, 180, "shelf")
	b:put(1, "metal_shelf", 80, 148.4, 180, "tools")
	b:put(1, "metal_shelf", 98, 148.4, 180, "shelf")
	b:put(1, "barrel_pallet", 70, 112, 0)
	b:put(1, "barrel_pallet", 96, 112, 12)
	b:put(1, "wood_crate", 112, 92, 0, "crate")
	b:put(1, "wood_crate", 172, 140, -20, "crate")
	b:put(1, "forklift", 140, 112, 160)
	b:put(1, "barrel_pallet", 164, 100, 0)
	b:put(1, "reception_desk", 38, 69, 0)
	b:put(1, "lab_bench", 20, 58, 90)
	b:put(1, "specimen_fridge", 4, 30, 90)
	b:put(1, "specimen_fridge", 4, 36, 90)
	b:put(1, "fume_hood", 24, 3, 0)
	b:put(1, "lab_bench", 80, 48, 90)
	b:put(1, "desk", 84, 58, 180)
	b:put(1, "filing_cabinet", 48, 58, 90)
	b:put(1, "lab_bench", 104, 42, 0)
	b:put(1, "lab_bench", 122, 42, 0)
	b:put(1, "fume_hood", 114, 3, 0)
	b:put(1, "metal_shelf", 92.8, 34, 90)
	b:put(1, "metal_shelf", 178, 100, -90)
	b:put(1, "barrel_pallet", 172, 114, 8)
	-- Cold lab: the reason to bring the key.
	b:put(2, "fume_hood", 56, 3, 0)
	b:put(2, "fume_hood", 68, 3, 0)
	b:put(2, "fume_hood", 98, 3, 0)
	b:put(2, "lab_bench", 90, 44, 0)
	b:put(2, "lab_bench", 116, 34, 90)
	b:put(2, "specimen_fridge", 48, 40, 90)
	b:put(2, "specimen_fridge", 48, 46, 90)
	b:put(2, "specimen_fridge", 48, 52, 90)
	b:put(2, "specimen_fridge", 132, 46, -90)
	b:put(2, "metal_shelf", 62, 63.6, 180)
	b:put(2, "metal_shelf", 70, 63.6, 180)
	b:put(2, "desk", 92, 60, 180)
	b:put(2, "specimen_fridge", 150, 3, 0)
	b:put(2, "wall_shelf", 142, 63.8, 180)
	b:put(2, "lab_bench", 62, 24, 0, "medical")
	b:put(2, "lab_bench", 62, 44, 0, "medical")
	b:put(2, "lab_bench", 90, 24, 0, "shelf")
	b:put(2, "specimen_fridge", 48, 34, 90, "medical")
	b:put(2, "specimen_fridge", 132, 40, -90, "medical")
	b:put(2, "medical_crate", 110, 4, 0, "medbox")
	b:put(2, "medical_crate", 80, 4, 0, "medbox")
	b:put(2, "safe", 131, 14, -90, "safe")
	b:put(2, "gun_crate", 120, 62, 180, "gunbox")
	b:put(2, "desk", 20, 14, 0, "shelf")
	b:put(2, "desk", 20, 40, 0, "shelf")
	b:put(2, "filing_cabinet", 42, 14, -90, "shelf")
	b:put(2, "desk", 62, 100, 0, "shelf")
	b:put(2, "desk", 62, 124, 0)
	b:put(2, "desk", 92, 100, 0)
	b:put(2, "filing_cabinet", 107, 100, -90, "shelf")
	b:put(2, "meeting_table", 144, 114, 90)
	b:put(2, "wall_shelf", 176.6, 114, -90, "shelf")
	b:put(2, "coat_rack", 114, 146, 90, "clothes")
	for _, p in
		{
			{ 12, 73 },
			{ 60, 73 },
			{ 112, 73 },
			{ 170, 73 },
			{ 68, 54 },
			{ 112, 54 },
			{ 80, 130 },
			{ 150, 88 },
		}
	do
		b:patrol(1, p[1], p[2])
	end
	for _, p in { { 20, 73 }, { 80, 73 }, { 140, 73 }, { 80, 88 }, { 22, 54 } } do
		b:patrol(2, p[1], p[2])
	end
	b:enemy(1, 84, 126, 0.6)
	b:enemy(2, 100, 73, 0.7)
	-- Tiles to shoulder height in the corridors and the labs.
	for storey = 1, 2 do
		b:paint(storey, { 1, 66.4, 180, 79.6 }, TILE, 4.4, "tiles")
		for _, x in if storey == 1 then { 1, 45.4, 90.4, 135.4 } else { 1, 45.4, 135.4 } do
			local to = if x == 1
				then 44.6
				elseif x == 135.4 then 180
				elseif storey == 1 then x + 44.2
				else 134.6
			b:paint(storey, { x, 1, to, 65.6 }, { 214, 220, 214 }, 4.4, "tiles")
		end
	end
	for storey = 1, 2 do
		for _, x in { 25, 68, 112, 156 } do
			for _, z in { 34, 73, 114 } do
				b:light(storey, x, z, 30)
			end
		end
	end
	b:close()
end

local function foreman(new: (Shell.Options) -> Shell.Shell)
	local b = new({
		x = 89,
		z = -641,
		w = 181,
		d = 201,
		storeys = { 18, 14 },
		skin = BRICK,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
	})
	b:outer(1, "north", holes(door(20), door(100), windows(40, 178, 7, 9)))
	b:outer(1, "south", holes(gate(40, 54), door(150), windows(4, 178, 9, 9, 6, 13)))
	b:outer(1, "west", holes(gate(108, 122), door(30), windows(66, 198, 6, 9, 6, 13)))
	b:outer(1, "east", holes(gate(138, 152), windows(4, 198, 9, 9, 6, 13)))
	for _, side in { "north", "south" } do
		b:outer(2, side :: any, holes(windows(3, 178, 9, 10)))
	end
	b:outer(2, "west", holes(windows(4, 198, 9, 10)))
	b:outer(2, "east", holes(windows(4, 198, 9, 10)))
	-- Ground: guard rooms north, the machine hall south of them.
	b:inner(1, "x", 60, 1, 180, { door(16), door(70), gate(120, 132, 10) })
	b:inner(1, "z", 40, 1, 59.6, { door(40) })
	b:inner(1, "z", 110, 1, 59.6, { door(46) })
	b:dogleg(1, 6, 24, 6, "north")
	b:stairs(1, 172, 190, 6, "north")
	-- Upstairs: a gallery round the hall, offices north, the Foreman's in the corner.
	b:void(2, 40, 92, 140, 172)
	b:inner(2, "x", 60, 1, 180, { door(24), door(80), door(130) })
	b:inner(2, "z", 40, 1, 59.6, { door(50) })
	b:inner(2, "z", 110, 1, 59.6, { door(14) })
	for _, r in { { 40, 92, 140, 92 }, { 40, 172, 140, 172 }, { 40, 92, 40, 172 }, { 140, 92, 140, 172 } } do
		b:rail(2, 0, r[1], r[2], r[3], r[4])
	end
	b:put(1, "bunk_bed", 52, 6, 90, "clothes")
	b:put(1, "bunk_bed", 66, 6, 90)
	b:put(1, "bunk_bed", 80, 6, 90, "clothes")
	b:put(1, "canteen_table", 74, 36, 0, "kitchen")
	b:put(1, "locker_row", 60, 57.8, 180, "clothes")
	b:put(1, "gun_crate", 176, 12, -90, "gunbox")
	b:put(1, "gun_crate", 176, 30, -90, "gunbox")
	b:put(1, "weapon_rack", 140, 3, 0, "weapon")
	b:put(1, "weapon_rack", 156, 3, 0, "weapon")
	b:put(1, "workbench", 160, 57.2, 180, "tools")
	b:put(1, "press_machine", 60, 88, 0)
	b:put(1, "press_machine", 100, 88, 0)
	b:put(1, "press_machine", 80, 140, 90)
	b:put(1, "press_machine", 120, 150, 0)
	b:put(1, "barrel_pallet", 32, 90, 0)
	b:put(1, "barrel_pallet", 30, 146, 20)
	b:put(1, "press_machine", 160, 100, -90)
	b:put(1, "lathe", 130, 192, 180)
	b:put(1, "pallet_rack", 6, 84, 90)
	b:put(1, "pallet_rack", 6, 156, 90)
	b:put(1, "switch_cabinet", 176, 84, -90)
	b:put(1, "switch_cabinet", 176, 74, -90)
	b:put(1, "steel_stack", 48, 194, 0)
	b:put(1, "steel_stack", 48, 184, 0)
	b:put(1, "metal_shelf", 150, 198, 180)
	b:put(1, "crate_wall", 160, 128, 90)
	b:put(1, "steel_stack", 110, 126, 0)
	b:put(1, "steel_stack", 60, 120, 90)
	b:put(1, "wood_crate", 26, 172, 15, "crate")
	b:put(1, "wood_crate", 146, 80, 0, "crate")
	b:put(1, "forklift", 146, 118, 200)
	b:put(1, "tool_cabinet", 90, 197.6, 180, "tools")
	b:put(1, "workbench", 110, 197, 180, "tools")
	b:put(1, "barrel_pallet", 74, 184, 0)
	-- Offices, and the Foreman's own.
	b:put(2, "desk", 60, 16, 0, "shelf")
	b:put(2, "desk", 90, 16, 0, "shelf")
	b:put(2, "desk", 60, 42, 0)
	b:put(2, "filing_cabinet", 107.2, 40, -90, "shelf")
	b:put(2, "boss_desk", 156, 22, 0, "weapon")
	b:put(2, "safe", 177, 8, -90, "safe")
	b:put(2, "gun_crate", 177, 44, -90, "gunbox")
	b:put(2, "weapon_rack", 124, 3, 0, "weapon")
	b:put(2, "medical_crate", 113, 30, 90, "medbox")
	b:put(2, "sofa", 150, 56, 180)
	b:quest(2, "factory_office", 152, 3.6, 22)
	b:put(2, "steel_stack", 20, 120, 90)
	b:put(2, "wood_crate", 90, 80, 0, "crate")
	b:put(2, "wood_crate", 100, 186, 30, "crate")
	b:put(2, "barrel_pallet", 158, 130, 0)
	b:put(2, "barrel_pallet", 26, 184, 0)
	for _, p in
		{
			{ 20, 72 },
			{ 90, 72 },
			{ 126, 72 },
			{ 130, 104 },
			{ 90, 164 },
			{ 30, 118 },
			{ 74, 46 },
			{ 126, 40 },
		}
	do
		b:patrol(1, p[1], p[2])
	end
	for _, p in { { 30, 76 }, { 116, 76 }, { 158, 100 }, { 80, 180 }, { 20, 150 }, { 140, 40 }, { 76, 30 } } do
		b:patrol(2, p[1], p[2])
	end
	b:enemy(1, 85, 110, 1, "foreman")
	b:enemy(1, 130, 32, 0.8)
	b:enemy(2, 30, 84, 0.8)
	b:enemy(2, 5, 166, 0.8, "lookout") -- at a west window, over the yard
	for _, x in { 30, 90, 150 } do
		for _, z in { 30, 100, 160 } do
			if x ~= 90 or z == 30 then -- the hall is open to the roof there
				b:light(1, x, z, 40)
			end
			b:light(2, x, z, 36)
		end
	end
	local ground: Hall.Roof = { x = 89, z = -641, w = 181, d = 201, high = 18 }
	Hall.columns(b.s, ground, 17, {
		{ 40, 92 },
		{ 90, 92 },
		{ 140, 92 },
		{ 40, 132 },
		{ 140, 132 },
		{ 40, 172 },
		{ 90, 172 },
		{ 140, 172 },
	})
	Hall.trusses(b.s, PRESSES, "x", { 72, 88, 112, 128, 144, 172, 188 })
	Hall.skylights(b, PRESSES, 0, { { 60, 120 }, { 120, 120 }, { 60, 150 }, { 120, 150 } }, 3)
	for z = 78, 174, 24 do
		b.s:prop("wall_pipes", 90, 14, -641 + z, 90)
	end
	for _, x in { 60, 100 } do -- a bay round every press
		for _, e in { { 0, -7, 14, 0.5 }, { 0, 7, 14, 0.5 }, { -7, 0, 0.5, 14 }, { 7, 0, 0.5, 14 } } do
			b.s:overlay("yellow", 89 + x + e[1], 0.53, -641 + 88 + e[2], e[3], e[4], "up")
		end
	end
	b:close()
end

local function offices(new: (Shell.Options) -> Shell.Shell)
	local b = new({
		x = -220,
		z = -540,
		w = 180,
		d = 110,
		storeys = { 13, 13 },
		skin = PANEL,
		floor = "floor",
		glass = "block",
		front = "steel_door",
	})
	for storey = 1, 2 do
		local ground = storey == 1
		b:outer(storey, "north", holes(if ground then { door(150, 6) } else {}, windows(3, 177, 10, 9)))
		b:outer(
			storey,
			"south",
			holes(if ground then { door(40, 7), door(98) } else {}, windows(3, 177, 10, 9))
		)
		b:outer(
			storey,
			"west",
			holes(if ground then { door(54) } else {}, windows(4, 44, 2, 9), windows(64, 106, 2, 9))
		)
		b:outer(
			storey,
			"east",
			holes(if ground then { door(54, 7) } else {}, windows(4, 44, 2, 9), windows(64, 106, 2, 9))
		)
	end
	b:inner(1, "x", 48, 1, 179, { door(30), door(90), gate(142, 156, 9) })
	b:inner(1, "x", 60, 1, 179, { gate(30, 44, 9), door(98), door(140) })
	b:inner(1, "z", 60, 1, 47.6, { door(36) })
	b:inner(1, "z", 120, 1, 47.6, { door(10) })
	b:inner(1, "z", 82, 60.4, 109, { door(80, 7) })
	b:inner(1, "z", 116, 60.4, 109, { door(100) })
	b:dogleg(1, 162, 20, 6, "north")
	b:dogleg(1, 4, 76, 5.5, "south")
	b:inner(2, "x", 48, 1, 179, { door(20), door(76), door(118), gate(150, 166, 9) })
	b:inner(2, "x", 60, 1, 179, { gate(4, 18, 9), door(70), door(150) })
	b:inner(2, "z", 50, 1, 47.6, { door(24) })
	b:inner(2, "z", 100, 1, 47.6)
	b:inner(2, "z", 140, 1, 47.6, { door(24) })
	b:inner(2, "z", 40, 60.4, 109, { door(90) })
	b:inner(2, "z", 110, 60.4, 109, { door(84) })
	-- Sick bay, changing room, stairs; canteen, kitchen, showers.
	b:put(1, "hospital_bed", 10, 12, 0, "medical")
	b:put(1, "hospital_bed", 26, 12, 0)
	b:put(1, "medical_crate", 56, 8, -90, "medbox")
	b:put(1, "medicine_cabinet", 42, 2.6, 0, "medical")
	b:put(1, "locker_row", 72, 2.6, 0, "clothes")
	b:put(1, "locker_row", 90, 24, 0, "clothes")
	b:put(1, "locker_row", 108, 2.6, 0, "clothes")
	b:put(1, "reception_desk", 134, 30, 0)
	for _, x in { 30, 50, 70 } do
		for _, z in { 76, 96 } do
			b:put(1, "canteen_table", x, z, 90, if x == 50 then "kitchen" else nil)
		end
	end
	b:put(1, "kitchen_range", 99, 107, 180, "kitchen")
	b:put(1, "kitchen_counter", 90, 74, 90, "kitchen")
	b:put(1, "drinks_fridge", 112.6, 70, -90, "kitchen")
	b:put(1, "locker_row", 130, 106.6, 180, "clothes")
	b:put(1, "locker_row", 150, 106.6, 180)
	b:put(1, "locker_row", 160, 80, 0, "clothes")
	-- Upstairs offices.
	b:put(2, "desk", 14, 20, 0, "shelf")
	b:put(2, "desk", 34, 20, 0)
	b:put(2, "filing_cabinet", 48, 40, -90, "shelf")
	b:put(2, "desk", 64, 20, 0, "shelf")
	b:put(2, "desk", 86, 20, 0, "shelf")
	b:put(2, "metal_shelf", 110, 2.4, 0, "shelf")
	b:put(2, "metal_shelf", 124, 2.4, 0, "shelf")
	b:put(2, "wood_crate", 136, 40, -90, "crate")
	b:put(2, "desk", 60, 84, 0, "shelf")
	b:put(2, "desk", 90, 84, 0)
	b:put(2, "filing_cabinet", 107.4, 100, -90, "shelf")
	b:put(2, "meeting_table", 144, 88, 0)
	b:put(2, "safe", 176, 100, -90, "safe")
	for _, p in { { 12, 54 }, { 60, 54 }, { 110, 54 }, { 170, 54 }, { 40, 68 }, { 90, 34 }, { 150, 24 } } do
		b:patrol(1, p[1], p[2])
	end
	for _, p in { { 24, 54 }, { 90, 54 }, { 150, 54 }, { 70, 70 }, { 146, 30 } } do
		b:patrol(2, p[1], p[2])
	end
	b:enemy(1, 140, 74, 0.5)
	b:enemy(2, 60, 54, 0.55)
	b:enemy(2, 175, 75, 0.8, "lookout") -- at an east window, over the gate
	b:paint(1, { 1, 60.4, 81.6, 109 }, { 206, 214, 206 }, 4, "tiles")
	b:paint(1, { 116.4, 60.4, 179, 109 }, { 206, 214, 206 }, 7, "tiles")
	for storey = 1, 2 do
		b:paint(storey, { 1, 48.4, 179, 59.6 }, { 112, 132, 122 }, 4)
	end
	for storey = 1, 2 do
		for _, x in { 26, 90, 148 } do
			for _, z in { 24, 54, 84 } do
				b:light(storey, x, z, 30)
			end
		end
	end
	b:close()
end

-- Boiler house, with the gate crew's room at its south end.
local function boilers(new: (Shell.Options) -> Shell.Shell)
	local b = new({
		x = -10,
		z = -545,
		w = 70,
		d = 90,
		storeys = { 18 },
		skin = BRICK,
		lining = BARE,
		glass = "steel",
		front = "steel_door",
		inside = "steel_door",
		floor = "screed",
		ceiling = false,
		bands = false,
	})
	b:outer(1, "north", holes(gate(28, 42), windows(2, 68, 3, 8, 6, 13)))
	b:outer(1, "south", holes(door(20), windows(28, 68, 3, 8)))
	b:outer(1, "west", holes(door(74), windows(4, 56, 3, 9, 6, 13)))
	b:outer(1, "east", holes(door(30), door(70), windows(4, 86, 5, 8, 6, 13)))
	b:inner(1, "x", 58, 1, 69, { door(48) })
	b:put(1, "boiler", 16, 24, 0)
	b:put(1, "boiler", 52, 24, 0)
	b:put(1, "pump_set", 36, 48, 0)
	b:put(1, "tool_cabinet", 4, 52, 90, "tools")
	b:put(1, "gun_crate", 10, 87, 180, "gunbox")
	b:put(1, "desk", 52, 80, 0, "shelf")
	b:put(1, "canteen_table", 26, 70, 0, "kitchen")
	b:patrol(1, 35, 12)
	b:patrol(1, 60, 66)
	Hall.trusses(b.s, BOILERS, "x", { 8, 24, 40 })
	Hall.lamps(b.s, BOILERS, 13.4, 44, { { 34, 14 }, { 34, 40 }, { 10, 48, "dead" } })
	lamp(b.s, 25, 17.5, -471, 30)
	for x = 14, 38, 24 do
		b.s:prop("wall_pipes", -10 + x, 14, -487.8, 180)
	end
	b:ladder(-1.6, 30, 0, 21)
	b:loot(1, "weapon", 40, 18.1, 60, 40) -- on the roof
	b:close()
end

local function grounds(s: Sketch.Sketch, y: Shell.Yard)
	-- The works wall. Main gate south, freight gate north, and two breaches.
	y.fence("x", -392, -279, 319, 11, { { -17, 17 }, { 200, 208 } })
	y.fence("x", -869, -279, 319, 11, { { -16, 16 } })
	y.fence("z", -279, -869, -392, 11, { { -646, -634 } })
	y.fence("z", 319, -869, -392, 11, { { -566, -554 } })
	y.pave("concrete", -278, -868, 318, -801)
	y.pave("concrete", -278, -579, 88, -541)
	y.pave("asphalt", 61, -801, 88, -580)
	y.pave("asphalt", -39, -541, -11, -393)
	y.pave("concrete", -11, -454, 88, -393)
	y.pave("concrete", 271, -801, 318, -393)
	for _, x in { -160, -100, -40 } do
		y.put("smokestack", x, -834, 0)
	end
	-- North yard: freight.
	y.put("truck_box", 34, -838, 80)
	y.put("container_grey", 66, -850, 90)
	y.put("container", 92, -850, 90)
	y.put("container_red", 60, -815, 0)
	y.put("wood_crate", 18, -812, 10, "crate")
	y.row("jersey_barrier", -10, -846, 12, -846, 2)
	y.put("storage_tank", -214, -834, 0)
	y.put("storage_tank", -252, -834, 0)
	y.put("storage_tank", 140, -846, 0)
	y.put("storage_tank", 190, -846, 0)
	y.put("container_green", 250, -846, 90)
	-- West yard: pipes on stands give cover all the way down.
	for _, z in { -770, -700, -600 } do
		y.put("pipe_stack", -256, z, 0)
	end
	y.put("container_grey", -262, -668, 0)
	y.put("container", -248, -560, 90)
	y.put("dumpster", -240, -520, 90)
	y.put("container_red", -256, -470, 10)
	y.put("wood_crate", -250, -742, 30, "crate")
	-- Middle alleys.
	y.put("truck_tanker", -130, -560, 90)
	y.put("container_green", -30, -562, 90)
	y.put("barrel_pallet", -190, -566, 0)
	y.put("container_grey", 70, -770, 0)
	y.put("truck_box", 80, -690, 0)
	y.put("jersey_barrier", 74, -640, 90)
	y.put("container", 80, -600, 0)
	y.put("dumpster", 66, -560, 90)
	y.put("barrel_pallet", 74, -520, 0)
	y.put("jersey_barrier", 74, -470, 0)
	y.put("container_red", 160, -655, 90)
	y.put("barrel_pallet", 220, -655, 0)
	y.put("wood_crate", 190, -664, 0, "crate")
	-- East yard.
	y.put("container_green", 296, -780, 0)
	y.put("truck_box", 300, -700, 8)
	y.put("pipe_stack", 292, -640, 0)
	y.put("container_grey", 298, -530, 90)
	y.put("barrel_pallet", 284, -480, 0)
	y.put("container", 300, -430, 0)
	-- Main gate: barriers in a chicane, two towers looking down the road.
	y.put("guard_tower", -30, -406, 180)
	y.put("guard_tower", 40, -406, 180)
	s:climb(-30, -0.2, -400.4, 14)
	s:climb(40, -0.2, -400.4, 14)
	y.put("jersey_barrier", -8, -384, 0)
	y.put("jersey_barrier", 8, -364, 0)
	y.put("jersey_barrier", 6, -402, 0)
	y.put("truck_box", 70, -424, 100)
	y.put("sandbags", 20, -426, 0)
	y.put("sandbags", -20, -430, 0)
	y.put("container_red", -100, -410, 90)
	y.put("container_green", -180, -412, 90)
	y.put("dumpster", -60, -424, 0)
	y.put("barrel_pallet", 120, -414, 0)
	y.put("container_grey", 200, -418, 90)
	y.put("jersey_barrier", 240, -420, 20)
	y.put("medical_crate", 58, -399, 180, "medbox")
	y.patrol({
		{ 0, -410 },
		{ -26, -480 },
		{ -110, -420 },
		{ 74, -500 },
		{ 74, -580 },
		{ 74, -720 },
		{ 20, -826 },
		{ -70, -812 },
		{ 220, -836 },
		{ -262, -640 },
		{ -262, -730 },
		{ -140, -570 },
		{ 300, -560 },
		{ 300, -740 },
		{ 260, -416 },
		{ 0, -350 },
	})
	y.enemy(-60, -556, 0.55)
	y.enemy(112, -838, 0.55)
	y.enemy(-256, -440, 0.5)
	y.enemy(296, -600, 0.55)
end

-- Everything below is for looks: nothing here blocks a way.

local function outside(s: Sketch.Sketch, y: Shell.Yard)
	-- The gate: the works' name beside the opening, a striped edge, wire on the wall.
	s:prop("works_board", -32, 7.4, -391.46, 0)
	for _, x in { -17.5, 17.5 } do
		s:box("concrete", { 172, 170, 164 }, { x - 1.4, -0.8, -393.4 }, { x + 1.4, 12.4, -390.6 })
		s:prop("wall_lamp", x, 10, -390.6)
		s:light(x, 9.4, -388, 26, 1, { 255, 222, 176 })
	end
	local function coping(x0: number, z0: number, x1: number, z1: number)
		s:box("concrete", { 168, 166, 160 }, { x0, 10.8, z0 }, { x1, 11.2, z1 }, { solid = false })
		for _, up in { 11.7, 12.3, 12.9 } do -- three strands of wire
			local long = x1 - x0 > z1 - z0
			local x, z = (x0 + x1) / 2, (z0 + z1) / 2
			s:box(
				"steel",
				{ 110, 104, 98 },
				{ if long then x0 else x - 0.05, up - 0.05, if long then z - 0.05 else z0 },
				{ if long then x1 else x + 0.05, up + 0.05, if long then z + 0.05 else z1 },
				{ solid = false }
			)
		end
		local long = math.max(x1 - x0, z1 - z0)
		for i = 0, math.floor(long / 12) do
			local x = if x1 - x0 > z1 - z0 then x0 + 0.5 + i * 12 else (x0 + x1) / 2
			local z = if x1 - x0 > z1 - z0 then (z0 + z1) / 2 else z0 + 0.5 + i * 12
			s:box(
				"steel",
				{ 96, 92, 88 },
				{ x - 0.1, 11.2, z - 0.1 },
				{ x + 0.1, 13.1, z + 0.1 },
				{ solid = false }
			)
		end
	end
	for _, w in { { -279, -19 }, { 19, 200 }, { 208, 319 } } do
		coping(w[1], -392.7, w[2], -391.3)
	end
	for _, w in { { -279, -16 }, { 16, 319 } } do
		coping(w[1], -869.7, w[2], -868.3)
	end
	for _, w in { { -869, -646 }, { -634, -392 } } do
		coping(-279.7, w[1], -278.3, w[2])
	end
	for _, w in { { -869, -566 }, { -554, -392 } } do
		coping(318.3, w[1], 319.7, w[2])
	end
	-- Pipe bridges from the tanks to the halls and between them.
	for i = 0, 2 do
		y.put("pipe_bridge", -196 + i * 30, -812, 0)
	end
	for i = 0, 2 do
		y.put("pipe_bridge", 113 + i * 30, -828, 0)
	end
	-- Names on the buildings, lamps over the gates, warnings at the doors.
	for _, n in
		{
			{ "name_process", -145, 19, -580, 0 },
			{ "name_process", -85, 19, -800, 180 },
			{ "name_laboratory", 180, 13.4, -670, 0 },
			{ "name_laboratory", 89, 13.4, -748, -90 },
			{ "name_workshop", 89, 15.8, -526, -90 },
			{ "name_workshop", 230, 15.8, -440, 0 },
			{ "name_offices", -122, 12.4, -430, 0 },
			{ "name_boilers", 25, 15.6, -545, 180 },
			{ "sign_no_smoking", -154, 6, -580, 0 },
			{ "sign_no_smoking", 8, 6, -580, 0 },
			{ "sign_no_smoking", 89, 6, -536, -90 },
			{ "sign_hard_hats", -164, 6, -800, 180 },
			{ "sign_hard_hats", 60, 6, -752, 90 },
			{ "sign_hard_hats", 89, 6, -606, -90 },
			{ "sign_acid", -218, 6, -800, 180 },
			{ "sign_acid", 117, 6, -670, 0 },
		} :: { { any } }
	do
		s:prop(n[1], n[2], n[3], n[4], n[5])
	end
	for _, l in
		{
			{ -153, 14.6, -580, 0 },
			{ 5, 14.6, -580, 0 },
			{ -1, 14.6, -800, 180 },
			{ 60, 14.6, -644, 90 },
			{ 229, 12.4, -670, 0 },
			{ 109, 10.4, -670, 0 },
			{ 136, 14.6, -440, 0 },
			{ 89, 14.6, -526, -90 },
			{ 270, 14.6, -496, 90 },
			{ -180, 10.4, -430, 0 },
			{ -122, 10.2, -430, 0 },
			{ -40, 10.4, -486, 90 },
			{ 10, 10.4, -455, 0 },
			{ 25, 14, -545, 180 },
		}
	do
		s:prop("wall_lamp", l[1], l[2], l[3], l[4])
	end
	for _, at in
		{
			{ -153, -574 },
			{ 5, -574 },
			{ 66, -644 },
			{ 82, -526 },
			{ -122, -424 },
			{ 25, -552 },
			{ 229, -664 },
		}
	do
		s:light(at[1], 12, at[2], 34, 0.9, { 255, 222, 176 })
	end
	for _, m in
		{
			{ -262, -800, 0 },
			{ 300, -808, 0 },
			{ 64, -640, 90 },
			{ 66, -402, 0 },
			{ -270, -404, 0 },
			{ 292, -404, 0 },
		}
	do
		y.put("flood_mast", m[1], m[2], m[3])
		s:light(m[1], 39, m[2], 60, 1, { 255, 236, 204 })
	end
end

local function wear(s: Sketch.Sketch, y: Shell.Yard)
	local PAVED = 0.14
	local r = Dice(93)
	local out = { "crack0", "crack1", "dirt", "dirt", "oil", "leaves" }
	Hall.strew(s, r, out, -276, -866, 316, -803, 34, PAVED)
	Hall.strew(s, r, out, -276, -577, 86, -543, 18, PAVED)
	Hall.strew(s, r, out, 63, -799, 86, -582, 14, PAVED)
	Hall.strew(s, r, out, -37, -539, -13, -395, 10, PAVED)
	Hall.strew(s, r, out, -9, -452, 86, -395, 9, PAVED)
	Hall.strew(s, r, out, 273, -799, 316, -395, 22, PAVED)
	-- Inside: spills under the reactors, tracks through the packing hall.
	for _, x in { 76, 106, 136 } do
		for _, z in { 38, 82, 138, 184 } do
			s:overlay(
				r.pick({ "oil", "dirt", "oil" }),
				x - 230 + r.between(-3, 3),
				0.525,
				z - 800 - 6,
				16,
				14,
				"up",
				r.between(0, 360)
			)
			for _, e in
				{ { 0, -9.6, 19, 0.5 }, { 0, 9.6, 19, 0.5 }, { -9.6, 0, 0.5, 19 }, { 9.6, 0, 0.5, 19 } }
			do
				s:overlay("yellow", x - 230 + e[1], 0.53, z - 800 + e[2], e[3], e[4], "up")
			end
		end
	end
	Hall.strew(s, r, { "dirt", "oil", "crack1" }, -58, -798, 58, -582, 14, 0.52)
	Hall.strew(s, r, { "oil", "oil", "dirt" }, 91, -578, 268, -442, 14, 0.52)
	Hall.strew(s, r, { "oil", "dirt" }, -8, -543, 58, -490, 5, 0.52)
	for _, x in { -14, 14 } do
		s:overlay("yellow", x, 0.53, -690, 0.5, 200, "up")
	end
	s:overlay("skid", 74, PAVED + 0.03, -700, 6.6, 34, "up", 4)
	s:overlay("skid", 292, PAVED + 0.03, -600, 6.6, 36, "up", -6)
	for x = -6, 80, 14 do
		s:overlay("line", x, PAVED, -446, 0.5, 14, "up")
	end
	-- Weeds along the walls and in the west yard.
	for _, line in
		{
			{ -277, -866, -20, -865, 20 },
			{ 20, -866, 316, -865, 20 },
			{ -277, -396, -44, -394, 24 },
			{ -277, -864, -275, -396, 34 },
			{ 315, -864, 317, -396, 30 },
			{ -272, -796, -234, -584, 30 },
			{ -274, -536, -224, -434, 22 },
			{ 92, -668, 268, -643, 24 },
			{ -276, -390, -22, -386, 16 },
			{ 22, -390, 316, -386, 18 },
		}
	do
		Hall.weeds(s, r, line[1], line[2], line[3], line[4], line[5])
	end
	-- Small things.
	for _, p in
		{
			{ "oil_drum", -226, -806 },
			{ "oil_drum", -223, -807.4, 40 },
			{ "oil_drum", -201, -574, 10 },
			{ "oil_drum", 70, -752, 0 },
			{ "oil_drum", 276, -664 },
			{ "oil_drum", 279, -663, 70 },
			{ "pallet", -60, -574, 10 },
			{ "pallet", 280, -760, 0 },
			{ "pallet", 100, -806, 15 },
			{ "cable_reel", -266, -500, 30 },
			{ "cable_reel", 308, -650, 0 },
			{ "tyre_stack", 64, -604 },
			{ "tyre", 64, -448, 0 },
			{ "cone", 12, -398 },
			{ "cone", -12, -400, 30 },
			{ "cone", 24, -816, 10 },
			{ "bin", -128, -426 },
			{ "bin", 118, -664, 0 },
			{ "ac_unit", -90, -426.6, 0 },
			{ "ac_unit", 150, -823.4, 180 },
			{ "ac_unit", 160, -823.4, 180 },
			{ "ac_unit", 240, -823.4, 180 },
			{ "gas_cage", 256, -667, 0 },
			{ "steel_stack", 276, -470, 90 },
		} :: { { any } }
	do
		y.put(p[1], p[2], p[3], p[4])
	end
	for _, p in
		{
			{ "oil_drum", -190, 0.5, -742, 0 },
			{ "oil_drum", -96, 0.5, -774, 0 },
			{ "oil_drum", -93, 0.5, -773, 50 },
			{ "pallet", -20, 0.5, -616, 8 },
			{ "pallet", -20, 1.16, -616, -6 },
			{ "carton_pile", 44, 0.5, -704, 30 },
			{ "carton_pile", 12, 0.5, -596, 80 },
			{ "compressor", 172, 0.5, -444, 180 },
			{ "oil_drum", 262, 0.5, -470, 0 },
			{ "oil_drum", 264, 0.5, -473, 30 },
			{ "office_chair", -194, 15.5, -712, 80 },
			{ "office_chair", -195, 15.5, -668, 110 },
			{ "fire_extinguisher", -61.4, 4.6, -700, -90 },
			{ "fire_extinguisher", 90, 4.6, -500, 90 },
			{ "fire_extinguisher", 269, 4.6, -520, -90 },
			{ "wall_clock", -59.6, 12, -690, 90 },
			{ "tool_board", 211, 6.6, -441, 180 },
			{ "oil_drum", 40, 0.5, -492, 0 },
		} :: { { any } }
	do
		s:prop(p[1], p[2], p[3], p[4], p[5])
	end
end

local Factory = {
	zone = ZONE,
	bounds = { x0 = -300, z0 = -890, x1 = 340, z1 = -340 },
	middle = { 20, -630 },
}

function Factory.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local new = Shell.of(s, ZONE)
	processHall(new)
	laboratory(new)
	foreman(Shell.of(s, CREW))
	offices(new)
	boilers(new)
	local y = Shell.yard(s, ZONE)
	grounds(s, y)
	outside(s, y)
	wear(s, y)
	return s
end

return Factory
