--!strict
-- Main street: pharmacy, town hall, grocer, hotel, hardware shop, police station
-- and bar, with yards behind and the water tower over them. Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "Town centre"
local door, gate, window, windows, holes = Shell.door, Shell.gate, Shell.window, Shell.windows, Shell.holes

local function skin(surface: string, r: number, g: number, b: number): Sketch.Skin
	return { surface = surface, colour = { r, g, b }, thick = 0.6 }
end

type New = (Shell.Options) -> Shell.Shell

-- West of the street, north of the crossing.
local function pharmacy(new: New)
	local b = new({
		x = -140,
		z = -40,
		w = 110,
		d = 80,
		storeys = { 14, 13 },
		skin = skin("plaster", 198, 212, 200),
		floor = "floor",
	})
	b:outer(1, "east", holes(door(40, 7), window(6, 30, 3, 10), window(50, 74, 3, 10)))
	b:outer(1, "west", holes(door(16, 6), window(24, 40), windows(46, 78, 2, 6, 9, 11)))
	b:outer(1, "north", holes(windows(56, 104, 3, 8)))
	b:outer(1, "south", holes(door(44), windows(56, 104, 3, 8)))
	b:outer(2, "east", windows(3, 77, 5, 7))
	b:outer(2, "west", holes(door(30), windows(3, 77, 5, 7)))
	b:outer(2, "north", windows(3, 107, 6, 7))
	b:outer(2, "south", windows(3, 107, 6, 7))
	-- Shop in front, dispensary behind it, locked store in the corner.
	b:inner(1, "z", 52, 1, 79, { door(28), door(62) })
	b:inner(1, "x", 44, 1, 51.6, { door(40) })
	b:inner(1, "z", 24, 44.4, 79, { door(56) })
	b:locked(1, "key_pharmacy_back", 24, 56, 90)
	b:dogleg(1, 2, 8, 5.4, "south")
	-- Doctor's rooms upstairs.
	b:inner(2, "z", 40, 1, 79, { door(16), door(60) })
	b:inner(2, "x", 40, 40.4, 109, { door(70) })
	b:inner(2, "z", 78, 1, 39.6, { door(20) })
	b:inner(2, "x", 42, 1, 39.6, { door(30) })
	b:put(1, "shop_counter", 64, 30, 90)
	b:put(1, "shelf_full", 80, 22, 0, "medical")
	b:put(1, "shelf_looted", 92, 22, 0, "shelf")
	b:put(1, "shelf_looted", 80, 58, 0, "medical")
	b:put(1, "shelf_full", 92, 58, 0, "shelf")
	b:put(1, "medicine_cabinet", 55, 12, 90, "medical")
	b:put(1, "medicine_cabinet", 55, 74, 90, "medical")
	b:put(1, "metal_shelf", 24, 2.6, 0, "medical")
	b:put(1, "metal_shelf", 40, 2.6, 0, "shelf")
	b:put(1, "medical_crate", 48, 40, -90, "medbox")
	b:put(1, "wood_crate", 48, 74, 0, "crate")
	b:put(1, "medicine_cabinet", 8, 77.4, 180, "medical")
	b:put(1, "medicine_cabinet", 18, 77.4, 180, "medical")
	b:put(1, "medical_crate", 4, 60, 90, "medbox")
	b:put(1, "safe", 4, 49, 90, "safe")
	b:quest(1, "pharmacy", 64, 3.9, 26)
	b:put(2, "hospital_bed", 56, 10, 0, "medical")
	b:put(2, "hospital_bed", 92, 10, 0)
	b:put(2, "medical_crate", 106, 34, -90, "medbox")
	b:put(2, "desk", 60, 58, 0, "medical")
	b:put(2, "sofa", 96, 75, 180)
	b:put(2, "wall_shelf", 107, 54, -90, "shelf")
	b:put(2, "locker_row", 16, 76, 180, "clothes")
	for _, p in { { 104, 40 }, { 72, 40 }, { 40, 28 }, { 36, 62 } } do
		b:patrol(1, p[1], p[2])
	end
	b:patrol(2, 56, 26)
	b:patrol(2, 82, 58)
	b:enemy(1, 36, 28, 0.45)
	b:light(1, 82, 40, 40)
	b:light(1, 34, 24, 30)
	b:light(2, 60, 24, 30)
	b:close()
	-- Fire stairs down the back.
	local y = Shell.yard(b.s, ZONE)
	b.s:box("steel", { 120, 124, 126 }, { -147, 14, -20 }, { -140, 14.5, -1 })
	y.steps(-143.5, -19.5 - 18.2, 6, 14, "south")
end

-- Three floors of rooms off one corridor; the roof looks down both roads.
local function hotel(new: New)
	local b = new({
		x = -140,
		z = 190,
		w = 110,
		d = 100,
		storeys = { 15, 12, 12 },
		skin = skin("plaster", 214, 196, 160),
	})
	b:outer(1, "east", holes(door(50, 8), windows(4, 96, 5, 10, 3, 11)))
	b:outer(1, "west", holes(door(60), windows(4, 96, 5, 7)))
	b:outer(1, "north", holes(door(20), windows(4, 106, 6, 8)))
	b:outer(1, "south", holes(door(76), windows(4, 106, 6, 8)))
	for storey = 2, 3 do
		for _, side in { "north", "south" } do
			b:outer(storey, side :: any, windows(1, 109, 5, 7))
		end
		b:outer(storey, "east", windows(3, 97, 5, 6))
		b:outer(storey, "west", windows(3, 97, 5, 6))
	end
	-- Lobby and bar in front, kitchen and store behind.
	b:inner(1, "z", 48, 1, 99, { door(20), gate(46, 56, 9), door(93) })
	b:inner(1, "x", 36, 1, 47.6, { door(36) })
	b:inner(1, "x", 70, 1, 47.6, { door(12) })
	b:inner(1, "x", 70, 48.4, 109, { gate(66, 80, 10) })
	b:dogleg(1, 4, 43, 6, "south")
	for storey = 2, 3 do
		b:inner(storey, "x", 42, 23.6, 109, { door(32), door(50), door(72), door(98) })
		b:inner(storey, "z", 24, 1, 42.4)
		b:inner(storey, "x", 58, 24, 109, { door(36), door(72), door(94) })
		b:inner(storey, "z", 24, 58.4, 99, { door(80) })
		for _, x in { 40, 62, 84 } do
			-- Two walls are knocked through on each floor, so no room is a dead end.
			b:inner(storey, "z", x, 1, 41.6, if (x == 62) == (storey == 2) then { door(30, 6) } else nil)
			if x ~= 62 then
				b:inner(storey, "z", x + 4, 58.4, 99, if storey == 3 then { door(70, 6) } else nil)
			end
		end
	end
	b:dogleg(2, 4, 43, 6, "south")
	b:put(1, "reception_desk", 60, 28, 90, "shelf")
	b:put(1, "sofa", 90, 8, 0)
	b:put(1, "sofa", 104, 30, -90)
	b:put(1, "bar_counter", 60, 86, 90, "kitchen")
	b:put(1, "canteen_table", 84, 84, 0, "kitchen")
	b:put(1, "canteen_table", 100, 92, 90)
	b:put(1, "kitchen_range", 18, 97, 180, "kitchen")
	b:put(1, "kitchen_counter", 30, 84, 0, "kitchen")
	b:put(1, "metal_shelf", 10, 3, 0, "shelf")
	b:put(1, "safe", 45, 10, -90, "safe")
	b:put(1, "wood_crate", 28, 26, 10, "crate")
	for storey = 2, 3 do
		for i, x in { 32, 51, 73, 98 } do
			b:put(storey, "bed", x, 8, 0, if (i + storey) % 2 == 0 then "clothes" else nil)
			b:put(storey, "wardrobe", x + 4, 40, 180, if (i + storey) % 2 == 1 then "clothes" else nil)
		end
		b:put(storey, "bed", 34, 92, 180, "clothes")
		b:put(storey, "bed", 66, 92, 180, "shelf")
		b:put(storey, "wardrobe", 104, 97, 180, "clothes")
	end
	b:put(3, "gun_crate", 78, 95, 180, "gunbox")
	b:put(2, "medical_crate", 58, 97, 180, "medbox")
	for _, p in { { 90, 50 }, { 70, 20 }, { 34, 50 }, { 76, 78 }, { 34, 78 } } do
		b:patrol(1, p[1], p[2])
	end
	for storey = 2, 3 do
		b:patrol(storey, 30, 50)
		b:patrol(storey, 90, 50)
		b:light(storey, 60, 50, 30)
	end
	b:enemy(1, 92, 56, 0.4)
	b:light(1, 80, 34, 40)
	b:light(1, 26, 54, 30)
	b:ladder(-1.6, 88, 0, 42)
	b:loot(3, "weapon", 60, 12.1, 40, 30) -- on the roof
	b:close()
end

local function grocer(new: New)
	local b = new({
		x = -140,
		z = 60,
		w = 110,
		d = 60,
		storeys = { 14, 12 },
		skin = skin("brick", 178, 120, 98),
		floor = "floor",
	})
	b:outer(1, "east", holes(door(30, 7), window(4, 22, 3, 10), window(38, 56, 3, 10)))
	b:outer(1, "west", holes(gate(22, 34, 10)))
	b:outer(1, "north", holes(door(20), windows(50, 106, 3, 8)))
	b:outer(1, "south", holes(windows(50, 106, 3, 8)))
	b:outer(2, "east", windows(2, 58, 4, 6))
	b:outer(2, "west", windows(2, 58, 4, 6))
	b:outer(2, "north", windows(2, 108, 6, 6))
	b:outer(2, "south", windows(2, 108, 6, 6))
	b:inner(1, "z", 40, 1, 59, { door(14), door(46) })
	b:dogleg(1, 7, 40, 5.4, "east")
	b:inner(2, "x", 36, 30, 109, { door(40), door(86) })
	b:inner(2, "z", 30, 1, 59, { door(20), door(48) })
	b:inner(2, "z", 66, 1, 35.6, { door(20) })
	b:inner(2, "z", 74, 36.4, 59, { door(48) })
	for _, x in { 58, 74, 90 } do
		b:put(1, if x == 74 then "shelf_full" else "shelf_looted", x, 14, 90, "kitchen")
		b:put(1, if x == 74 then "shelf_looted" else "shelf_full", x, 46, 90, "kitchen")
	end
	b:put(1, "shop_counter", 100, 14, 0, "shelf")
	b:put(1, "drinks_fridge", 60, 57.4, 180, "kitchen")
	b:put(1, "drinks_fridge", 82, 2.6, 0, "kitchen")
	b:put(1, "metal_shelf", 30, 2.4, 0, "kitchen")
	b:put(1, "metal_shelf", 37, 30, -90, "shelf")
	b:put(1, "wood_crate", 24, 14, 10, "crate")
	b:put(2, "bed", 44, 8, 0, "clothes")
	b:put(2, "wardrobe", 100, 33.6, 180, "clothes")
	b:put(2, "sofa", 90, 3, 0)
	b:put(2, "kitchen_range", 50, 57, 180, "kitchen")
	b:put(2, "canteen_table", 58, 46, 0)
	b:put(2, "bed", 96, 52, 90, "clothes")
	b:put(2, "wall_shelf", 107, 44, -90, "shelf")
	for _, p in { { 104, 30 }, { 66, 30 }, { 24, 28 } } do
		b:patrol(1, p[1], p[2])
	end
	b:patrol(2, 48, 28)
	b:patrol(2, 86, 24)
	b:light(1, 76, 30, 40)
	b:light(1, 22, 24, 24)
	b:light(2, 60, 24, 30)
	b:close()
end

-- Town hall: hall through the middle, the archive locked in the back upstairs.
local function townHall(new: New)
	local b = new({
		x = 30,
		z = -40,
		w = 120,
		d = 90,
		storeys = { 16, 14 },
		skin = skin("plaster", 208, 200, 182),
	})
	b:outer(1, "west", holes(door(45, 9), windows(4, 86, 5, 8, 4, 11)))
	b:outer(1, "east", holes(door(45), windows(4, 86, 5, 8, 4, 11)))
	b:outer(1, "north", holes(door(96), windows(4, 116, 6, 8, 4, 11)))
	b:outer(1, "south", holes(door(30), windows(4, 116, 6, 8, 4, 11)))
	b:outer(2, "west", windows(4, 86, 5, 7))
	b:outer(2, "east", windows(4, 86, 5, 7))
	b:outer(2, "north", windows(4, 116, 6, 7))
	b:outer(2, "south", windows(4, 116, 6, 7))
	b:inner(1, "x", 30, 1, 119, { door(20), door(56), door(100) })
	b:inner(1, "x", 60, 1, 119, { gate(16, 34, 11), door(80), door(108) })
	b:inner(1, "z", 40, 1, 29.6, { door(12) })
	b:inner(1, "z", 80, 1, 29.6)
	b:inner(1, "z", 60, 60.4, 89, { door(74) })
	b:inner(1, "z", 96, 60.4, 89, { door(80) })
	b:stairs(1, 58, 40, 7, "east")
	b:inner(2, "x", 30, 1, 119, { door(20), door(66), door(112) })
	b:inner(2, "x", 60, 1, 119, { door(20), gate(66, 80, 9) })
	b:inner(2, "z", 40, 1, 29.6, { door(20) })
	b:inner(2, "z", 86, 1, 29.6)
	b:inner(2, "z", 86, 30.4, 59.6, { door(52) })
	b:inner(2, "z", 44, 60.4, 89, { door(80) })
	-- The archive: two rooms behind the lobby upstairs, one locked door.

	b:locked(2, "key_town_archive", 86, 52, 90)
	b:put(1, "reception_desk", 32, 46, 90, "shelf")
	b:put(1, "desk", 14, 12, 0, "shelf")
	b:put(1, "desk", 60, 12, 0, "shelf")
	b:put(1, "filing_cabinet", 76, 8, -90, "shelf")
	b:put(1, "desk", 104, 10, 0)
	b:put(1, "meeting_table", 30, 76, 0)
	b:put(1, "desk", 76, 76, 0, "shelf")
	b:put(1, "metal_shelf", 108, 87, 180, "shelf")
	b:put(1, "coat_rack", 4, 34, 90, "clothes")
	b:put(2, "boss_desk", 16, 76, 0, "shelf")
	b:put(2, "safe", 3, 66, 90, "safe")
	b:put(2, "sofa", 30, 86, 180)
	b:put(2, "desk", 60, 12, 0, "shelf")
	b:put(2, "desk", 16, 12, 0)
	b:put(2, "meeting_table", 84, 76, 0)
	b:put(2, "archive_shelf", 96, 38, 90, "shelf")
	b:put(2, "archive_shelf", 106, 38, 90, "shelf")
	b:put(2, "safe", 117, 40, -90, "safe")
	b:put(2, "gun_crate", 110, 57.4, 180, "gunbox")
	b:put(2, "wall_shelf", 90, 3, 0, "shelf")
	b:put(2, "wood_crate", 92, 24, 0, "crate")
	for _, p in { { 12, 45 }, { 104, 46 }, { 24, 66 }, { 76, 66 }, { 58, 24 } } do
		b:patrol(1, p[1], p[2])
	end
	for _, p in { { 20, 45 }, { 70, 54 }, { 66, 22 }, { 72, 66 } } do
		b:patrol(2, p[1], p[2])
	end
	b:enemy(1, 40, 50, 0.45)
	b:light(1, 40, 45, 40)
	b:light(1, 90, 45, 30)
	b:light(2, 40, 45, 40)
	b:light(2, 102, 45, 24)
	b:close()
end

local function hardware(new: New)
	local b = new({
		x = 30,
		z = 190,
		w = 110,
		d = 70,
		storeys = { 16 },
		skin = skin("brick", 196, 176, 150),
	})
	b:outer(1, "west", holes(door(35, 8), window(4, 26, 3, 11), window(44, 66, 3, 11)))
	b:outer(1, "east", holes(gate(12, 26)))
	b:outer(1, "north", holes(door(84), windows(4, 70, 4, 8)))
	b:outer(1, "south", holes(door(30), windows(40, 106, 3, 8)))
	b:inner(1, "z", 74, 1, 69, { gate(28, 38, 10), door(60) })
	b:inner(1, "x", 44, 74.4, 109, { door(98) })
	for _, z in { 14, 28, 44, 58 } do
		b:put(1, "metal_shelf", 24, z, 0, "tools")
		b:put(1, "metal_shelf", 44, z, 0, if z == 28 then "shelf" else "tools")
	end
	b:put(1, "shop_counter", 60, 16, 90, "tools")
	b:put(1, "pallet_rack", 90, 10, 0)
	b:put(1, "wood_crate", 84, 32, 10, "crate")
	b:put(1, "workbench", 90, 67.6, 180, "tools")
	b:put(1, "tool_cabinet", 78, 48, 90, "tools")
	b:put(1, "wood_crate", 104, 60, 0, "crate")
	for _, p in { { 10, 35 }, { 66, 36 }, { 92, 26 }, { 92, 56 } } do
		b:patrol(1, p[1], p[2])
	end
	b:light(1, 34, 35, 40)
	b:light(1, 92, 24, 30)
	b:ladder(111.6, 40, 0, 18.6)
	b:loot(1, "weapon", 60, 16.1, 40, 10)
	b:close()
end

-- Police station: the armory is the best gun loot outside the factory.
local function police(new: New)
	local b = new({
		x = 30,
		z = 280,
		w = 131,
		d = 80,
		storeys = { 14, 13 },
		skin = skin("concrete", 190, 194, 196),
	})
	b:outer(1, "west", holes(door(40, 8), windows(4, 76, 4, 7)))
	b:outer(1, "east", holes(gate(50, 64, 11), door(20)))
	b:outer(1, "north", holes(door(60), windows(4, 127, 7, 6)))
	b:outer(1, "south", holes(door(100), windows(4, 90, 5, 6, 6, 10)))
	for _, side in { "north", "south" } do
		b:outer(2, side :: any, windows(4, 127, 7, 7))
	end
	b:outer(2, "west", windows(4, 76, 4, 7))
	b:outer(2, "east", windows(4, 76, 4, 7))
	b:inner(1, "z", 34, 1, 79, { door(20), door(40, 6), door(68) })
	b:inner(1, "x", 32, 34.4, 130, { door(50), door(110) })
	b:inner(1, "x", 46, 34.4, 130, { door(42), door(56), door(70), door(84), door(108) })
	for _, x in { 49, 63, 77, 91 } do -- the cells
		b:inner(1, "z", x, 46.4, 79, if x == 63 then { door(72, 5) } else nil)
	end
	b:inner(1, "z", 72, 1, 31.6, { door(22) })
	b:stairs(1, 94, 39, 6, "east")
	b:inner(2, "x", 32, 1, 130, { door(20), door(70), door(118) })
	b:inner(2, "x", 46, 1, 130, { door(30), door(80) })
	b:inner(2, "z", 44, 1, 31.6, { door(16) })
	b:inner(2, "z", 96, 1, 31.6)
	b:inner(2, "z", 56, 46.4, 79, { door(70) })
	b:put(1, "reception_desk", 20, 40, -90, "shelf")
	b:put(1, "sofa", 6, 74, 180)
	b:put(1, "desk", 46, 10, 0, "shelf")
	b:put(1, "desk", 62, 24, 0, "shelf")
	b:put(1, "locker_row", 96, 2.8, 0, "clothes")
	b:put(1, "locker_row", 112, 2.8, 0, "clothes")
	b:put(1, "bunk_bed", 42, 74, 0)
	b:put(1, "bunk_bed", 56, 74, 0, "clothes")
	b:put(1, "bunk_bed", 70, 74, 0)
	b:put(1, "bunk_bed", 84, 74, 0, "clothes")
	b:put(1, "police_car", 112, 66, 90)
	-- Armory at the back upstairs.
	b:put(2, "weapon_rack", 114, 3, 0, "weapon")
	b:put(2, "weapon_rack", 124, 3, 0, "weapon")
	b:put(2, "gun_crate", 128, 18, -90, "gunbox")
	b:put(2, "gun_crate", 100, 12, 90, "gunbox")
	b:put(2, "desk", 14, 12, 0, "shelf")
	b:put(2, "desk", 64, 12, 0, "shelf")
	b:put(2, "desk", 82, 12, 0)
	b:put(2, "meeting_table", 30, 64, 0)
	b:put(2, "boss_desk", 76, 64, 0, "shelf")
	b:put(2, "safe", 60, 76, 90, "safe")
	b:put(2, "wood_crate", 116, 70, 0, "crate")
	for _, p in { { 10, 40 }, { 56, 39 }, { 120, 39 }, { 42, 20 }, { 120, 24 }, { 104, 54 } } do
		b:patrol(1, p[1], p[2])
	end
	for _, p in { { 20, 39 }, { 80, 39 }, { 70, 24 }, { 100, 60 } } do
		b:patrol(2, p[1], p[2])
	end
	b:enemy(1, 62, 39, 0.5)
	b:light(1, 18, 40, 30)
	b:light(1, 80, 39, 40)
	b:light(2, 30, 39, 40)
	b:light(2, 112, 20, 24)
	b:close()
end

local function bar(new: New)
	local b = new({
		x = -140,
		z = 310,
		w = 110,
		d = 70,
		storeys = { 14, 12 },
		skin = skin("brick", 160, 104, 88),
	})
	b:outer(1, "east", holes(door(20, 7), door(56), window(28, 48, 3, 10)))
	b:outer(1, "west", holes(door(34, 7), windows(42, 68, 2, 6)))
	b:outer(1, "north", holes(door(30), windows(40, 106, 4, 8)))
	b:outer(1, "south", holes(door(90), windows(4, 80, 4, 8)))
	b:outer(2, "east", windows(2, 68, 4, 6))
	b:outer(2, "west", windows(2, 68, 4, 6))
	b:outer(2, "north", windows(2, 108, 6, 6))
	b:outer(2, "south", windows(2, 108, 6, 6))
	-- Bar in the north, laundrette in the south-east, kitchen behind.
	b:inner(1, "z", 44, 1, 69, { door(16), door(56) })
	b:inner(1, "x", 40, 44.4, 109, { door(60) })
	b:dogleg(1, 8, 40, 5.4, "east")
	b:inner(2, "x", 38, 1, 109, { door(34), door(80) })
	b:inner(2, "z", 58, 1, 37.6, { door(20) })
	b:inner(2, "z", 58, 38.4, 69, { door(56) })
	b:put(1, "bar_counter", 76, 6, 0, "kitchen")
	b:put(1, "canteen_table", 64, 26, 0)
	b:put(1, "canteen_table", 90, 28, 0, "kitchen")
	b:put(1, "washing_machines", 80, 66.8, 180, "clothes")
	b:put(1, "washing_machines", 60, 66.8, 180, "clothes")
	b:put(1, "kitchen_range", 14, 3, 0, "kitchen")
	b:put(1, "metal_shelf", 41.4, 34, -90, "kitchen")
	b:put(1, "wood_crate", 20, 24, 0, "crate")
	b:put(2, "bed", 12, 8, 0, "clothes")
	b:put(2, "wardrobe", 40, 3, 0, "clothes")
	b:put(2, "sofa", 80, 3, 0)
	b:put(2, "wall_shelf", 106.8, 20, -90, "shelf")
	b:put(2, "bed", 96, 60, 180, "clothes")
	b:put(2, "gun_crate", 66, 66.8, 180, "gunbox")
	for _, p in { { 100, 20 }, { 60, 16 }, { 80, 54 }, { 28, 34 } } do
		b:patrol(1, p[1], p[2])
	end
	b:patrol(2, 40, 26)
	b:patrol(2, 80, 24)
	b:enemy(1, 24, 14, 0.35)
	b:light(1, 76, 22, 36)
	b:light(1, 80, 54, 30)
	b:light(2, 40, 26, 30)
	b:close()
end

local function streets(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
	-- Pavements both sides of the street, broken at the crossing and at alleys.
	for _, x in { -29.8, 17 } do
		y.pave("slabs", x, -110, x + 12.8, 134)
		y.pave("slabs", x, 166, x + 12.8, 400)
	end
	y.pave("slabs", -29.8, 120, -17, 134)
	y.pave("asphalt", -141, 40.2, -30, 59.8)
	y.pave("asphalt", 30.2, 261, 161, 279)
	y.pave("asphalt", 161.2, 280, 200, 360)
	-- Street: wrecks and barriers every 40 studs, so nobody crosses it for free.
	y.put("bus_wreck", -4, -66, 12)
	y.put("car_saloon", 9, -20, 170)
	y.put("jersey_barrier", -9, 8, 20)
	y.put("car_estate", 8, 40, 24)
	y.put("car_saloon", -8, 84, 4)
	y.put("jersey_barrier", 6, 112, 90)
	y.put("sandbags", -18, 152, 90)
	y.put("jersey_barrier", 10, 168, 10)
	y.put("car_estate", -9, 206, 190)
	y.put("truck_box", 8, 246, 6)
	y.put("car_saloon", -8, 288, 30)
	y.put("jersey_barrier", 8, 318, 80)
	y.put("police_car", 10, 348, 60)
	y.put("car_estate", -7, 384, 14)
	y.row("street_lamp", -20, -90, -20, 110, 4, 90)
	y.row("street_lamp", 20, 190, 20, 390, 4, -90)
	y.row("bench", 24, -30, 24, 40, 2, -90)
	y.put("kiosk", 26, 92, -90, "kitchen")
	y.put("phone_box", 26, 174, -90)
	y.put("bus_stop", -25, 146, 90)
	-- The square south of the town hall.
	y.pave("slabs", 30, 60, 150, 130)
	y.put("monument", 90, 92, 0)
	y.row("bench", 70, 76, 110, 76, 2)
	y.row("jersey_barrier", 46, 122, 134, 122, 4)
	y.put("army_tent", 132, 84, 90)
	y.put("medical_crate", 132, 94, 0, "medbox")
	y.put("sandbags", 118, 66, 0)
	y.put("wood_crate", 58, 100, 20, "crate")
	-- Yards behind the west side.
	y.put("dumpster", -150, 50, 90)
	y.put("container", -156, 90, 0)
	y.put("car_saloon", -154, 14, 0)
	y.put("brick_wall", -154, 176, 90)
	y.put("dumpster", -150, 222, 90)
	y.put("brick_wall", -100, 300, 0)
	y.put("container", -156, 280, 8)
	y.put("car_estate", -154, 336, 4)
	y.put("wood_crate", -148, 262, 0, "crate")
	y.put("dumpster", -60, 390, 0)
	y.put("garages_row", -86, 173, 0)
	-- North end: what the army left when it pulled back.
	y.put("truck_box", -110, -92, 80)
	y.put("sandbags", -70, -100, 0)
	y.put("jersey_barrier", -50, -76, 30)
	y.put("container", -152, -84, 12)
	y.put("wood_crate", -132, -76, 0, "crate")
	y.put("jersey_barrier", 60, -92, 0)
	y.put("truck_box", 112, -90, 100)
	y.put("container", 148, -100, 0)
	y.put("jersey_barrier", 226, -100, 70)
	-- Behind the east side, up to the water tower.
	y.put("water_tower", 190, -80, 0)
	y.put("brick_wall", 162, 0, 90)
	y.put("car_saloon", 168, 40, 0)
	y.put("container", 176, -20, 90)
	y.put("garden_shed", 206, 60, -90, "tools")
	y.put("garden_shed", 214, 110, -90, "tools")
	y.put("brick_wall", 180, 90, 0)
	y.put("container", 226, 18, 10)
	y.put("dumpster", 156, 214, 90)
	y.put("container", 168, 240, 0)
	y.put("police_car", 178, 300, 0)
	y.put("jersey_barrier", 194, 334, 90)
	y.put("container", 180, 380, 90)
	y.put("brick_wall", 200, 172, 90)
	y.put("wood_crate", 162, 226, 0, "crate")
	y.put("wood_crate", 204, -60, 0, "crate")
	y.loot("clothes", 100, 0.4, 268, 0)
	s:mark("QuestSpot", 190, 0.4, -64, { Id = "water_tower" })
	y.patrol({
		{ -22, -90 },
		{ -22, 0 },
		{ 22, 70 },
		{ 0, 134 },
		{ -90, 50 },
		{ -152, 130 },
		{ -152, 240 },
		{ -22, 300 },
		{ 22, 270 },
		{ 100, 270 },
		{ 176, 340 },
		{ 176, 200 },
		{ 90, 112 },
		{ 166, 70 },
		{ 190, -58 },
		{ 22, 380 },
	})
	y.enemy(90, 60, 0.4)
	y.enemy(-154, 200, 0.35)
	y.enemy(186, 200, 0.35)
	y.enemy(200, 14, 0.35)
end

local Town = {
	zone = ZONE,
	bounds = { x0 = -200, z0 = -140, x1 = 250, z1 = 430 },
	middle = { 0, 140 },
}

function Town.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local new = Shell.of(s, ZONE)
	pharmacy(new)
	grocer(new)
	townHall(new)
	hotel(new)
	hardware(new)
	police(new)
	bar(new)
	streets(s)
	return s
end

return Town
