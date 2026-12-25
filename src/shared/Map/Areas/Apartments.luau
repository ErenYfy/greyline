--!strict
-- Four slab blocks of four floors round two courtyards. Every floor is one
-- corridor with flats either side; some flats are open, some are bricked shut,
-- and holes knocked between flats make a second way along.
local Dress = require("../Dress")
local Lane = require("./Lane")
local Shell = require("../Shell")
local Sketch = require("../Sketch")
local Stories = require("../Stories")

local ZONE = "Apartment blocks"
local door, windows, holes = Shell.door, Shell.windows, Shell.holes

local PANELS: { Sketch.Skin } = {
	{ surface = "concrete", colour = { 194, 190, 180 }, thick = 0.6 },
	{ surface = "concrete", colour = { 186, 192, 194 }, thick = 0.6 },
	{ surface = "concrete", colour = { 198, 184, 170 }, thick = 0.6 },
	{ surface = "concrete", colour = { 188, 188, 182 }, thick = 0.6 },
}
-- Each block has its own colour on the stair ends and in the corridors.
local ACCENTS: { Sketch.Colour } = { { 96, 128, 118 }, { 104, 124, 150 }, { 164, 112, 82 }, { 158, 144, 92 } }
local WALLPAPER: { Sketch.Colour } =
	{ { 198, 182, 150 }, { 164, 182, 172 }, { 190, 158, 146 }, { 168, 176, 194 }, { 196, 194, 170 } }
local FLAT = 38 -- how wide one flat is
local STOREYS = { 12, 12, 12, 12 }

-- What each open flat holds; they take turns.
local FLATS = {
	{
		{ "bed", 8, 9, 180, "clothes" },
		{ "wardrobe", 13.3, 2, 0, "clothes" },
		{ "sofa", 30, 4, 0 },
		{ "rug", 29, 11, 0 },
		{ "desk", 31, 20.6, 180 },
		{ "office_chair", 31, 17, 20 },
	},
	{
		{ "kitchen_range", 30, 2.4, 0, "kitchen" },
		{ "canteen_table", 26, 13, 0 },
		{ "bed", 8, 9, 180, "shelf" },
		{ "carton_pile", 3, 20, 40 },
		{ "drinks_fridge", 21, 2, 0 },
	},
	{
		{ "wall_shelf", 30, 1.6, 0, "shelf" },
		{ "sofa", 31, 14, 0 },
		{ "wardrobe", 5, 2, 0, "clothes" },
		{ "rug", 30, 8, 0 },
		{ "bed", 12, 9, 180 },
		{ "spilled_goods", 24, 11, 70 },
	},
	{
		{ "wood_crate", 6, 4, 10, "crate" },
		{ "kitchen_range", 30, 2.4, 0, "kitchen" },
		{ "bed", 13, 9, 180 },
		{ "rug", 28, 13, 90 },
		{ "sofa", 32, 20.4, 180 },
	},
	{
		{ "desk", 30, 5, 0, "shelf" },
		{ "bed", 8, 9, 180, "clothes" },
		{ "filing_cabinet", 15, 2, 0, "shelf" },
		{ "office_chair", 30, 9, 170 },
		{ "sofa", 32, 20.4, 180 },
		{ "carton_pile", 22, 3, 10 },
	},
}

type Block = {
	x: number,
	z: number,
	w: number,
	d: number,
	open: { string }, -- per storey: north or west side, then the other side; o is open, k needs the key
	broken: { string }, -- per storey, like open: which walls between flats have a hole (between i and i+1)
}

-- A block along x is 240 by 60; the one along z is the same thing turned.
local function block(new: (Shell.Options) -> Shell.Shell, index: number, plan: Block)
	local alongX = plan.w > plan.d
	local long, deep = if alongX then plan.w else plan.d, if alongX then plan.d else plan.w
	local b = new({
		x = plan.x,
		z = plan.z,
		w = plan.w,
		d = plan.d,
		storeys = STOREYS,
		base = 1.8,
		skin = PANELS[index],
		floor = "planks",
		glass = "block",
		front = "steel_door",
		trim = { 172, 170, 164 },
		lit = 0.22,
	})
	local a, c = deep / 2 - 5, deep / 2 + 5 -- corridor walls
	-- Turns "along and across" into x and z.
	local function at(u: number, v: number): (number, number)
		if alongX then
			return u, v
		end
		return v, u
	end
	local sides: { Shell.Side } = if alongX then { "north", "south" } else { "west", "east" }
	local ends: { Shell.Side } = if alongX then { "west", "east" } else { "north", "south" }
	local run: "x" | "z", over: "x" | "z" = if alongX then "x" else "z", if alongX then "z" else "x"
	local wells = { 1, long - 25 } -- a stairwell at each end
	local first = 25
	local count = (long - 50) // FLAT
	local papered: { any } = {}
	for storey = 1, 4 do
		for k, side in sides do
			b:outer(
				storey,
				side,
				holes(
					if storey == 1 then { door(13, 5), door(long - 13, 5) } else {},
					windows(first, long - 25, count * 2, 7)
				)
			)
			-- Corridor walls with a doorway for each open flat.
			local wall = if k == 1 then a else c
			local doors = { Shell.gate(8, 18, 9), Shell.gate(long - 18, long - 8, 9) }
			local row = string.split(plan.open[storey], " ")[k]
			local gaps = string.split(plan.broken[storey], " ")[k]
			for i = 1, count do
				local u = first + (i - 1) * FLAT
				local kind = string.sub(row, i, i)
				if kind ~= "-" then
					table.insert(doors, door(u + 21))
				end
				if kind == "k" then
					local x, z = at(u + 21, wall)
					b:locked(storey, "key_apartment_3b", x, z, if alongX then 0 else 90)
				end
				-- The wall to the next flat.
				local near, far = if k == 1 then 1 else c + 0.4, if k == 1 then a - 0.4 else deep - 1
				if i > 1 then
					local hole = string.sub(gaps, i - 1, i - 1) == "x"
					b:inner(storey, over, u, near, far, if hole then { door((near + far) / 2, 5) } else nil)
				end
				if kind ~= "-" then
					-- Bedroom and living room.
					b:inner(storey, over, u + 18, near, far, { door(if k == 1 then far - 6 else near + 6) })
					local p0, q0 = at(u + 0.4, near)
					local p1, q1 = at(u + 17.6, far)
					table.insert(papered, {
						storey,
						{ p0, q0, p1, q1 },
						WALLPAPER[(i * 2 + storey + k * 3 + index) % #WALLPAPER + 1],
					})
					local set = FLATS[(i * 3 + storey * 2 + k + index) % #FLATS + 1]
					for _, thing in set do
						local id, du, dv = thing[1] :: string, thing[2] :: number, thing[3] :: number
						local facing = thing[4] :: number
						-- Things stand against the outer wall, so the south row is mirrored.
						local v = if k == 1 then 1 + dv else deep - 1 - dv
						local turn = facing + (if k == 1 then 0 else 180)
						local x, z = at(u + du + 1.5, v)
						if not alongX then
							turn = 90 - turn + (if k == 1 then 0 else 0)
						end
						b:put(storey, id, x, z, turn, thing[5] :: any)
					end
				end
			end
			b:inner(storey, run, wall, 1, long - 1, doors)
			for _, u in { first, long - 25 } do
				b:inner(storey, over, u, if k == 1 then 1 else c + 0.4, if k == 1 then a - 0.4 else deep - 1)
			end
		end
		for _, side in ends do
			b:outer(
				storey,
				side,
				if storey == 1 then { door(deep / 2, 5) } else { Shell.window(deep / 2 - 3, deep / 2 + 3) }
			)
		end
		-- Stairs in the rooms by both ends, on opposite sides of the corridor.
		if storey < 4 then
			for k, u in wells do
				local v = if k == 1 then 2 else c + 8
				local x, z = at(u + 5, v)
				b:dogleg(
					storey,
					x,
					z,
					5,
					if alongX
						then (if k == 1 then "north" else "south")
						else (if k == 1 then "west" else "east")
				)
			end
		end
		local x, z = at(long / 2, deep / 2)
		b:patrol(storey, x, z)
		b:light(storey, x, z, 36)
		x, z = at(13, deep / 2)
		b:patrol(storey, x, z)
		x, z = at(long - 13, deep / 2)
		b:patrol(storey, x, z)
	end
	for _, room in papered do
		b:paint(room[1], room[2], room[3], 10.9, "plaster")
	end
	if index == 2 then -- the trial flat (Lane)
		b:paint(1, { 195.4, 1, 214.6, 24.6 }, { 172, 158, 122 }, 10.9, "plaster")
		b:paint(1, { 195.46, 1.06, 214.54, 24.54 }, { 92, 104, 84 }, 4.6)
	end
	local accent = ACCENTS[index]
	for storey = 1, 4 do
		local x0, z0 = at(1, a + 0.4)
		local x1, z1 = at(long - 1, c - 0.4)
		b:lay(storey, "floor", { 196, 190, 176 }, { x0, z0, x1, z1 })
		b:paint(storey, { x0, z0, x1, z1 }, accent, 4.8)
		-- Panel joints and balconies.
		for k, side in sides do
			for i = 1, count do
				-- The living room's window is the flat's second one.
				if storey > 1 and (i + k) % 3 ~= 0 then
					b:hang(side, "balcony", first + (i - 1) * FLAT + 28.5, (storey - 1) * 12)
				end
			end
		end
	end
	for k, side in sides do
		for u = first, long - 25, FLAT / 2 do
			b:band(side, "concrete", { 128, 126, 120 }, u - 0.12, u + 0.12, 0, 50.4, 0.03)
		end
		for _, u in wells do
			-- The stair ends are painted, over a canopy above the door.
			b:band(side, "plaster", accent, u + 3, u + 21, 10.4, 47.6, 0.06)
			b:band(side, "concrete", { 184, 182, 176 }, u + 7, u + 17, 8.7, 9.3, 4.4)
			b:hang(side, "wall_lamp", u + 7.6, 7.4, 0.1)
			b:hang(side, "poster_notice", u + 17.4, 5.4, 0.04)
		end
		local letter = string.sub("abcd", index, index)
		b:hang(side, `sign_block_{letter}`, if k == 1 then 13 else long - 13, 15.4, 0.07)
		b:hang(ends[k], `sign_block_{letter}`, deep / 2 + 9, 14, 0.03)
	end
	-- On the roof: where the stairs end, vents and aerials.
	for _, u in wells do
		local x0, z0 = at(u + 3, deep / 2 - 6)
		local x1, z1 = at(u + 19, deep / 2 + 6)
		b.s:box(
			"plaster",
			PANELS[index].colour,
			{ plan.x + x0, 49.8, plan.z + z0 },
			{ plan.x + x1, 58, plan.z + z1 }
		)
		b.s:box(
			"roofing",
			{ 190, 190, 190 },
			{ plan.x + x0 - 0.4, 58, plan.z + z0 - 0.4 },
			{ plan.x + x1 + 0.4, 58.5, plan.z + z1 + 0.4 }
		)
	end
	for i = 0, 4 do
		local x, z = at(44 + i * 38, if i % 2 == 0 then 18 else deep - 18)
		b:put(5, "roof_vent", x, z)
		x, z = at(56 + i * 34, if i % 2 == 0 then deep - 10 else 10)
		b:put(5, "antenna", x, z, i * 40)
	end
	b:close()
	return b
end

local function courtyards(s: Sketch.Sketch)
	local y = Shell.yard(s, ZONE)
	-- Steps up to every door; the ground floor sits two steps above the ground.
	for _, z0 in { 200, 300, 410 } do
		for _, x in { -607, -393 } do
			y.steps(x, z0 - 2.6, 8, 2, "south")
			y.steps(x, z0 + 62.6, 8, 2, "north")
		end
		y.steps(-622.6, z0 + 30, 8, 2, "east")
		y.steps(-377.4, z0 + 30, 8, 2, "west")
	end
	for _, z in { 223, 447 } do
		y.steps(-342.6, z, 8, 2, "east")
		y.steps(-277.4, z, 8, 2, "west")
	end
	y.steps(-310, 207.4, 8, 2, "south")
	y.steps(-310, 462.6, 8, 2, "north")
	y.pave("asphalt", -378, 185, -345, 480)
	y.pave("slabs", -620, 264, -380, 272)
	y.pave("slabs", -620, 364, -380, 372)
	-- North courtyard: playground. South courtyard: parking.
	y.put("play_tower", -540, 284, 0)
	y.put("swing_set", -500, 280, 0)
	y.put("sand_pit", -466, 284, 0)
	y.put("brick_wall", -420, 282, 0)
	y.put("brick_wall", -580, 280, 90)
	y.put("dumpster", -400, 288, 0)
	y.row("bench", -556, 269, -450, 269, 3, 180)
	y.put("car_saloon", -590, 388, 0)
	y.put("car_estate", -566, 390, 180)
	y.put("car_saloon", -520, 386, 6)
	y.put("car_estate", -474, 392, 90)
	y.put("garages_row", -434, 392, 0)
	y.put("dumpster", -492, 402, 0)
	y.put("jersey_barrier", -546, 376, 0)
	-- The lane between the slabs and the tower block.
	y.put("bus_wreck", -362, 250, 6)
	y.put("car_saloon", -364, 310, 176)
	y.put("jersey_barrier", -356, 342, 20)
	y.put("truck_box", -366, 390, 8)
	y.put("jersey_barrier", -360, 440, 90)
	y.put("army_tent", -350, 474, 90)
	y.put("medical_crate", -362, 476, 90, "medbox")
	y.put("wood_crate", -352, 280, 10, "crate")
	y.put("wood_crate", -600, 286, 40, "crate")
	y.put("wood_crate", -446, 380, 0, "crate")
	y.put("substation", -272, 330, -90)
	y.put("dumpster", -270, 260, 90)
	y.put("brick_wall", -270, 400, 90)
	y.put("brick_wall", -290, 194, 0)
	y.put("jersey_barrier", -352, 196, 20)
	y.put("container", -290, 478, 90)
	y.put("brick_wall", -626, 192, 0)
	y.put("garden_shed", -632, 474, 90, "tools")
	y.put("container", -632, 330, 0)
	y.put("brick_wall", -634, 250, 90)
	y.put("car_estate", -634, 420, 0)
	y.put("brick_wall", -500, 192, 0)
	y.put("brick_wall", -440, 192, 0)
	y.put("dumpster", -560, 190, 0)
	y.put("container", -520, 478, 90)
	y.put("dumpster", -586, 478, 0)
	y.put("brick_wall", -440, 478, 0)
	-- Trees, bushes and what grows in the cracks.
	for i, at in
		{
			{ -600, 280 },
			{ -556, 286 },
			{ -440, 288 },
			{ -392, 280 },
			{ -470, 372 },
			{ -606, 386 },
			{ -398, 382 },
			{ -640, 210 },
			{ -640, 300 },
			{ -640, 400 },
			{ -470, 484 },
			{ -540, 484 },
			{ -268, 230 },
			{ -262, 290 },
			{ -266, 430 },
		}
	do
		s:prop("birch_mid", at[1], -0.3, at[2], i * 67, 0.75 + 0.35 * Dress.roll(at[1], at[2], i))
	end
	for x = -612, -388, 13 do
		for i, z in { 197, 263, 297, 363, 407, 473 } do
			local r = Dress.roll(x, z, i)
			local door = math.abs(x + 607) < 8 or math.abs(x + 393) < 8
			if r < 0.5 and not door then
				s:prop(if r < 0.2 then "shrub" else "weed", x, -0.25, z, 720 * r, 0.7 + 0.5 * r)
			end
		end
	end
	for _, z in { 268, 368 } do
		for x = -596, -404, 48 do
			y.put("street_lamp", x, z + 6, 0)
		end
		for x = -610, -390, 24 do
			local r = Dress.roll(x, z, 3)
			s:overlay(if r < 0.5 then "leaves" else "dirt", x, 0.14, z, 9, 7, "up", 360 * r)
		end
	end
	for i, z in { 200, 236, 286, 330, 366, 420, 462 } do
		s:overlay(if i % 2 == 0 then "crack0" else "crack1", -361, 0.134, z, 18, 18, "up", i * 80)
		s:overlay(if i % 3 == 0 then "oil" else "dirt", -368 + i * 2, 0.137, z + 14, 9, 9, "up", i * 50)
	end
	for z = 226, 460, 60 do
		y.put("lamp_post", -342.6, z + 20, -90)
	end
	for i, at in { { -588, 270 }, { -424, 268 }, { -572, 368 }, { -430, 370 }, { -344, 300 } } do
		y.put("bin", at[1], at[2] + (if i < 5 then 5 else 0), 0)
	end
	y.put("tyre", -506, 392, 0)
	y.put("tyre_stack", -416, 379, 0)
	y.put("pallet", -404, 294, 8)
	y.put("carton_pile", -396, 292, 30)
	y.put("oil_drum", -500, 404, 0)
	s:fire(-493, -0.2, 398)
	s:overlay("skid", -363, 0.136, 330, 7, 50, "up", 5)
	y.patrol({
		{ -524, 268 },
		{ -592, 268 },
		{ -410, 270 },
		{ -500, 370 },
		{ -600, 374 },
		{ -362, 220 },
		{ -362, 360 },
		{ -362, 462 },
		{ -270, 300 },
		{ -632, 290 },
		{ -480, 188 },
		{ -470, 480 },
	})
	y.enemy(-520, 270, 0.4)
	y.enemy(-534, 367, 0.4)
	y.enemy(-362, 330, 0.35)
	y.enemy(-632, 380, 0.3)
end

local Apartments = {
	zone = ZONE,
	bounds = { x0 = -670, z0 = 166, x1 = -240, z1 = 500 },
	middle = { -455, 335 },
}

function Apartments.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local new = Shell.of(s, ZONE)
	local north = block(new, 1, {
		x = -620,
		z = 200,
		w = 240,
		d = 60,
		open = { "o-o-o -oo-o", "-oo-- o-o-o", "o--oo -oo--", "-o-o- oo--o" },
		broken = { "xxxx -x-x", "-x--  x-x-", "x--x -x--", "-xx- x---" },
	})
	-- The middle block is the rich one: flat 3B and the top floor.
	local middle = block(new, 2, {
		x = -620,
		z = 300,
		w = 240,
		d = 60,
		open = { "oo--o -o-oo", "o-oo- -oo-o", "-kk-o o--oo", "ooooo ooooo" },
		broken = { "x--- ---x", "--x- -x--", "-x-- ---x", "xx-x x-xx" },
	})
	local south = block(new, 3, {
		x = -620,
		z = 410,
		w = 240,
		d = 60,
		open = { "-oo-o o-o--", "oo-o- --ooo", "o-o-o -o--o", "--oo- o-oo-" },
		broken = { "-x-- xx--", "x--- --xx", "xx-- ----", "--x- --x-" },
	})
	local across = block(new, 4, {
		x = -340,
		z = 210,
		w = 60,
		d = 250,
		open = { "o-oo- -oo-o", "-o-oo oo-o-", "oo--o -o-oo", "-oo-o o-oo-" },
		broken = { "--x- -x--", "---x x---", "x--- ---x", "-x-- --x-" },
	})
	-- Looks up the road from the end of the corridor.
	across:enemy(4, 30, 3.5, 0.5, "lookout")
	-- Flat 3B, and what somebody hauled up to the top floor.
	middle:put(3, "gun_crate", 84.8, 3.4, 0, "gunbox")
	middle:put(3, "safe", 104.5, 22.5, 180, "safe")
	middle:put(3, "medical_crate", 65.4, 16, 90, "medbox")
	middle:put(4, "gun_crate", 110, 57.4, 180, "gunbox")
	middle:put(4, "weapon_rack", 148, 2, 0, "weapon")
	middle:put(4, "safe", 170, 57, 180, "safe")
	middle:quest(4, "apartments", 118, 0.2, 30)
	middle:enemy(4, 13, 47, 0.6)
	middle:enemy(1, 13, 47, 0.4)
	middle:enemy(4, 227, 13, 1, "brandt")
	north:enemy(3, 13, 47, 0.45)
	south:enemy(2, 13, 47, 0.45)
	courtyards(s)
	Stories.hang(s, ZONE)
	Lane.dress(s)
	return s
end

return Apartments
