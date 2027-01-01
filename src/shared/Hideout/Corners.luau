--!strict
-- The small stations of the hideout, level by level, and how each of their
-- places looks before anybody has touched it (`bare`). They stand in the open,
-- so most of them have no walls of their own.
local Draw = require("./Draw")
local Pegs = require("./Pegs")
local Papers = require("./Papers")
local Spots = require("./Spots")

type Room = Draw.Room
type Colour = Draw.Colour

local put, slab, stain, lamp, lantern = Draw.put, Draw.slab, Draw.stain, Draw.lamp, Draw.lantern
local WARM, COOL, SOFT, FIRE, GOLD, STEEL = Draw.WARM, Draw.COOL, Draw.SOFT, Draw.FIRE, Draw.GOLD, Draw.STEEL
local HIGH, TOP, HALL, WING, BREACH = Spots.HIGH, Spots.TOP, Spots.HALL, Spots.WING, Spots.BREACH
local BEAM = TOP - 1.4 -- the hall's lamps hang from its beams

local levels: { [string]: { (room: Room) -> () } } = {}
local bare: { [string]: (room: Room) -> () } = {}

-- Paint, tiles and floors are `coat`: where the rooms come drawn, Cellar puts a
-- drawn one in their place.
local function lay(room: Room, surface: string, colour: Colour, from: { number }, to: { number })
	slab(room, surface, colour, from, to).coat = true
end

-- Paint or tiles behind a station and, with `sides`, left and right of it.
local function skin(room: Room, surface: string, colour: Colour, low: number, high: number, sides: boolean?)
	local wide, deep = Spots.size(room.spot)
	lay(room, surface, colour, { -wide, low, deep - 0.08 }, { wide, high, deep })
	if sides then
		lay(room, surface, colour, { -wide, low, 0 }, { -wide + 0.08, high, deep - 0.08 })
		lay(room, surface, colour, { wide - 0.08, low, 0 }, { wide, high, deep - 0.08 })
	end
end

-- One of the small scenes of Cellar.camp: turned to the room, with what lies there
-- while the game has no model of it.
local function camp(
	room: Room,
	id: string,
	x: number,
	deep: number,
	turn: number?,
	old: { { any } }?,
	scale: number?
)
	local px, pz = Spots.at(room.spot, x, deep)
	local layer = Draw.layer(room, pz)
	layer:prop(`cellar_thing_camp_{id}`, px, room.spot.y, pz, (turn or 0) + room.spot.turn, scale).camp = true
	for _, each in old or {} do
		local ox, oz = Spots.at(room.spot, each[2], each[3])
		layer:prop(each[1], ox, room.spot.y, oz, each[4] + room.spot.turn, each[5]).camp = false
	end
end

-- Two colours and a line between them.
local function coat(room: Room, below: Colour, above: Colour, line: Colour, sides: boolean?)
	skin(room, "paint", below, 0, 4.4, sides)
	skin(room, "paint", line, 4.4, 4.6, sides)
	skin(room, "plaster", above, 4.6, HIGH, sides)
end

local function ground(room: Room, surface: string, colour: Colour)
	local wide, deep = Spots.size(room.spot)
	lay(room, surface, colour, { -wide, -0.1, 0 }, { wide, 0.06, deep })
end

local function glow(
	room: Room,
	x: number,
	deep: number,
	y: number,
	range: number,
	bright: number,
	colour: Colour
)
	local px, pz = Spots.at(room.spot, x, deep)
	room.part.main:light(px, room.spot.y + y, pz, range, bright, colour)
end

-- Main door -------------------------------------------------------------------

local function gate(room: Room)
	room.part.main:prop("blast_door", -47.6, 0, 0, 90)
end

bare.door = function(room: Room)
	gate(room)
	room.part.main:prop("wood_crate", -45.8, 0, -4, 12)
	room.part.main:prop("wood_crate", -45.7, 2.8, -4, 30, 0.7)
	room.part.main:prop("oil_drum", -45.6, 0, 4.2, 70)
	-- It doesn't shut, so somebody nailed boards across.
	for i, tilt in { 7, -5, 4 } do
		local y = 0.6 + i * 2.5
		room.part.main:box(
			"planks",
			{ 84 + i * 8, 66 + i * 6, 48 + i * 4 },
			{ -46.5, y, -5.6 },
			{ -46.2, y + 0.8, 5.6 },
			{ turn = { tilt, 0, 0 } }
		)
	end
end

levels.door = {
	function(room: Room) -- the boards are gone, somebody keeps watch here
		gate(room)
		room.part.main:prop("wood_crate", -45.6, 0, -6.6, 8)
		room.part.fire:prop("lantern", -45.6, 2.82, -6.4, 30)
		room.part.fire:light(-45.4, 4.4, -6.2, 15, 0.7, FIRE)
		room.part.main:prop("stool", -43.4, 0, -4.6, 15)
		room.part.main:prop("fire_extinguisher", -47.9, 3, 5.4, 90)
	end,
	function(room: Room)
		local s = room.part.main
		gate(room)
		-- A bar across it.
		s:box("steel", { 120, 126, 126 }, { -46.6, 4.2, -5.4 }, { -46.2, 5, 5.4 })
		for _, z in { -5.2, 5.2 } do
			s:box("steel", STEEL, { -48, 3.8, z - 0.4 }, { -46, 5.4, z + 0.4 })
		end
		s:prop("fire_extinguisher", -47.9, 3, 6.4, 90)
		s:prop("sandbags", -40, 0, -6.4, 0, 0.6)
		s:box("paint", { 212, 164, 44 }, { -44.2, 0, -5 }, { -43.8, 0.05, 5 }, { solid = false })
	end,
	function(room: Room)
		local s = room.part.main
		gate(room)
		for _, z in { -5.9, 5.1 } do -- the motor's frame
			s:box("paint", GOLD, { -48, 0, z }, { -46.4, 11, z + 0.8 })
		end
		s:box("paint", GOLD, { -48, 10.6, -5.9 }, { -46.4, 11.4, 5.9 }, { solid = false })
		s:box("steel", STEEL, { -46.8, 4.4, -5.1 }, { -46.3, 5, 5.1 })
		for _, z in { -2.2, -0.6, 1 } do -- stand clear
			s:box(
				"paint",
				{ 212, 164, 44 },
				{ -44.6, 0, z - 0.45 },
				{ -43, 0.05, z + 0.45 },
				{ solid = false }
			)
		end
		-- Keypad and the pictures of the cameras outside.
		s:prop("signal_desk", -45.9, 0, -8.9, 90, 0.72)
		s:prop("switch_cabinet", -47, 0, 7.6, 90, 0.42)
		s:box("glow", { 126, 226, 132 }, { -46.42, 5.2, 5.3 }, { -46.36, 5.6, 5.7 }, { solid = false })
		s:prop("fire_extinguisher", -47.9, 3, 9.8, 90)
	end,
}

-- Lights: what hangs over the whole hall ------------------------------------------

bare.light = function(room: Room)
	local s, lid = room.part.main, room.part.lid
	s:prop("cable_reel", -42, 0, 4.4, 30, 0.6)
	s:prop("junk_heap", -39.4, 0, 4.2, 110, 0.5)
	for _, at in { { -14, 6 }, { 12, 17 } } do
		lid:prop("ceiling_light_dead", at[1], BEAM, at[2], 90)
	end
end

levels.light = {
	function(room: Room)
		local s, lid = room.part.main, room.part.lid
		s:prop("meter_box", -42, 3, 5.7, 180)
		s:prop("cable_reel", -39.6, 0, 4.4, 30, 0.5)
		for _, at in { { -34, 0 }, { -13, 4 }, { 13, 4 }, { 34, 0 }, { -13, 20 }, { 13, 20 } } do
			lid:prop("cord_lamp", at[1], BEAM, at[2])
			s:light(at[1], TOP - 5, at[2], 30, 0.75, WARM)
		end
	end,
	function(room: Room)
		local s, lid = room.part.main, room.part.lid
		s:prop("switch_cabinet", -42, 0, 4.8, 180, 0.6)
		s:prop("cable_reel", -38.6, 0, 4.4, 30, 0.5)
		for _, x in { -36, -13, 13, 36 } do
			for _, z in { 0, 20 } do
				if math.abs(x) < 30 or z < 10 then
					lid:prop("ceiling_light", x, BEAM, z, 90, 1.5)
					s:light(x, TOP - 3, z, 33, 1.35, COOL, 150)
				end
			end
		end
	end,
	function(room: Room)
		local s, lid = room.part.main, room.part.lid
		s:prop("switch_cabinet", -42, 0, 4.6, 180, 0.82)
		s:box("paint", GOLD, { -45.6, 0, 2.2 }, { -38.4, 0.05, 2.5 }, { solid = false })
		for _, x in { -36, -13, 13, 36 } do
			for _, z in { 0, 20 } do
				if math.abs(x) < 30 or z < 10 then
					lid:prop("bay_lamp", x, BEAM, z)
					s:light(x, TOP - 4, z, 36, 2.2, SOFT, 150)
				end
			end
		end
		lid:prop("bay_lamp", 0, BEAM, 11)
		s:light(0, TOP - 4, 11, 36, 2, SOFT, 150)
	end,
}

-- Runner ----------------------------------------------------------------------

bare.runner = function(room: Room)
	put(room, "rubble", 0.4, 2, 20)
	put(room, "carton_pile", -2, 3.2, 190, 0, 0.8)
end

levels.runner = {
	function(room: Room) -- packed and ready to go
		put(room, "desk", 1, 2.7, 0, 0, 0.8)
		lantern(room, 2.6, 2.9, 2.7)
		put(room, "luggage", -2.4, 2.6, 8, 0, 0.7)
		put(room, "wood_crate", -5, 3, 14)
		put(room, "ammo_boxes", -5, 3, 90, 2.82, 0.8)
	end,
}

-- Air shafts --------------------------------------------------------------------

bare.vents = function(room: Room)
	-- Shut with a plate for twenty years.
	slab(room, "rust", { 116, 88, 66 }, { -1.6, 0.6, 4.2 }, { 1.6, 4.4, 4.38 })
	put(room, "plank_loose", 0, 3.4, 86, 0, 0.5)
	put(room, "carton_pile", 1.6, 3, 80, 0, 0.7)
end

-- The shaft goes on up through the hall's ceiling.
local function shaft(room: Room, deep: number, wide: number, low: number)
	local px, pz = Spots.at(room.spot, 0, deep)
	room.part.lid:box(
		"steel",
		{ 124, 134, 134 },
		{ px - wide / 2, low, pz - wide },
		{ px + wide / 2, TOP, pz + wide },
		{ solid = false }
	)
end

levels.vents = {
	function(room: Room)
		slab(room, "steel", { 124, 134, 134 }, { -1.6, 0.6, 4.2 }, { 1.6, 4.4, 4.38 })
		put(room, "ac_unit", 0, 3.4)
		put(room, "roof_vent", 0, 3.4, 0, 3, 0.9)
	end,
	function(room: Room)
		put(room, "fan_shaft", 0, 3.5, 0, 0, 0.94)
		shaft(room, 3.4, 1.1, 10.9)
	end,
	function(room: Room)
		put(room, "fan_shaft", 0, 3.4)
		shaft(room, 3.3, 1.2, 11.6)
		put(room, "air_unit", -3, 3.7)
		put(room, "air_unit", 3, 3.7)
		slab(room, "paint", GOLD, { -3, 0, 0 }, { 3, 0.05, 0.3 })
		for x = -32, 34, 12 do -- new ducts over the hall
			room.part.lid:prop("vent_duct", x, BEAM, 10)
		end
	end,
}

-- Stove -----------------------------------------------------------------------

bare.heat = function(room: Room)
	camp(room, "ashes", 0.4, 3.4, 0, { { "junk_heap", 1.4, 4, 60, 0.7 } }, 0.9)
end

levels.heat = {
	function(room: Room)
		local fire = room.part.fire
		fire:prop("fire_drum", 2, 0, 9, 20)
		fire:light(2, 5, 9, 26, 1.1, FIRE)
		put(room, "log_pile", 3.4, 4.4, 20, 0, 0.36)
	end,
	function(room: Room)
		local fire = room.part.fire
		fire:prop("stove", 2, 0, 9, 180)
		fire:light(2, 3.4, 12, 24, 1.1, FIRE)
		put(room, "log_pile", 3.4, 5, 20, 0, 0.5)
	end,
	function(room: Room)
		local fire = room.part.fire
		slab(room, "slabs", { 104, 98, 90 }, { -3, -0.1, 0.4 }, { 3, 0.1, 5.8 })
		fire:prop("stove", 2, 0.1, 9, 180, 1.12)
		fire:light(2, 3.6, 12, 28, 1.3, FIRE)
		put(room, "log_pile", 4.2, 5.6, 20, 0, 0.5)
		-- Hot water goes round to the walls.
		for _, x in { -44, -14.6, 16 } do
			room.part.near:prop("radiator", x, 0.4, 29.7, 180)
		end
		for _, x in { -38, -33 } do
			room.part.main:prop("radiator", x, 0.1, -7.7, 0, 0.9)
		end
	end,
}

-- Bunks -----------------------------------------------------------------------

bare.rest = function(room: Room) -- a camp between what others left behind
	local s, fire = room.part.main, room.part.fire
	s:prop("field_cot", -14, 0, 21.6, 68)
	s:prop("wood_crate", -8.4, 0, 20.4, 14)
	fire:prop("lantern", -8.4, 2.82, 20.4, 20)
	fire:light(-8.4, 4.6, 20.4, 22, 1, FIRE)
	s:prop("carton_pile", -19, 0, 24, 24)
	s:prop("luggage", -12.6, 0, 26.6, 170, 0.9)
	s:prop("stool", -4.6, 0, 18.6, 30)
	s:prop("rubble", 1.4, 0, 27.4, 80, 0.8)
end

levels.rest = {
	function(room: Room)
		local s = room.part.main
		s:prop("bunk_beds", -18.6, 0, 27.8, 180)
		s:prop("wood_crate", -12.4, 0, 28.2, 4)
		s:prop("field_cot", -8, 0, 26, 0)
		s:prop("rug", 0, 0.02, 16, 3, 1.1)
		s:prop("wood_crate", 0, 0, 20.6, 8, 0.8)
		s:prop("stool", -3.6, 0, 17.8, 40)
	end,
	function(room: Room)
		local s = room.part.main
		s:prop("bunk_beds", -18.6, 0, 27.8, 180)
		s:prop("wood_crate", -12.4, 0, 28.2, 4)
		s:prop("bunk_beds", -6.6, 0, 27.8, 180)
		s:prop("rug", 0, 0.02, 15.4, 3, 1.5)
		s:prop("sofa", 0, 0, 21, 180)
		s:prop("stool", -5, 0, 14.4, 40)
		room.part.near:prop("poster_shelter", -12.4, 7, 29.9, 180)
	end,
	function(room: Room)
		local s = room.part.main
		s:prop("bunk_beds", -18.6, 0, 27.8, 180)
		s:prop("wood_crate", -12.4, 0, 28.2, 4)
		s:prop("bunk_beds", -9, 0, 27.8, 180)
		s:prop("rug", 0, 0.02, 15.4, 3, 1.5)
		s:prop("sofa", 0, 0, 21, 180)
		s:prop("sofa", -7.8, 0, 15, 90)
		s:prop("armchair", 6.6, 0, 14.6, -68)
		s:prop("wood_crate", 0, 0.05, 15.4, 0, 0.62)
		s:prop("locker_row", -24.6, 0, 25.4, 90, 0.86)
		s:prop("wall_clock", -11, 7, 10)
		room.part.near:prop("poster_shelter", -12.4, 7, 29.9, 180)
		room.part.near:prop("poster_drill", -23, 7, 29.9, 180)
	end,
}

-- Kitchen and still ---------------------------------------------------------------

bare.kitchen = function(room: Room)
	-- Against the south wall, the spot's own axes: see Spots.
	camp(room, "pantry", -2.4, 6.6, 0, { { "junk_heap", -3.8, 5, -20, 1.1 } })
	room.part.main:prop("tyre_stack", 6.4, 0, 27.8, 0)
end

levels.kitchen = {
	function(room: Room)
		local s = room.part.main
		s:prop("ice_chest", 15.4, 0, 28.4, 180)
		camp(room, "cooking", 1, 7.2, 0, { { "wood_crate", 0.2, 7.2, 186 }, { "carton_pile", 4.4, 7.8, 10 } })
		s:prop("campfire", 6.4, 0, 24.6, 0, 0.6)
		room.part.fire:light(6.4, 2, 24.6, 14, 0.9, FIRE)
		s:prop("stool", 11.8, 0, 23.6, 80)
	end,
	function(room: Room)
		local s = room.part.main
		s:prop("kitchen_counter", 13, 0, 28.4, 180)
		s:prop("ice_chest", 5, 0, 28.6, 180)
		s:prop("wood_crate", 11, 0, 21.8, 40)
		s:prop("stool", 14, 0, 21.4, 80)
		s:prop("stool", 8.4, 0, 22.6, 20)
		room.part.near:prop("poster_boil", 5, 7, 29.9, 180)
	end,
	function(room: Room)
		local s = room.part.main
		s:prop("coffee_corner", 4, 0, 28.6, 180)
		s:prop("kitchen_counter", 13.1, 0, 28.4, 180)
		s:prop("canteen_table", 13.6, 0, 19.6, 4)
		room.part.near:prop("poster_coffee", 1, 7, 29.9, 180)
		room.part.near:box("tiles", { 206, 214, 206 }, { 1, 0, 29.8 }, { 19.2, 6, 30 }, { solid = false })
	end,
}

bare.still = function(room: Room)
	room.part.main:prop("oil_drum", 23.4, 0, 27.6, 40)
	room.part.main:prop("oil_drum", 20.8, 0, 28.4, 90)
end

levels.still = {
	function(room: Room)
		room.part.main:prop("still", 22.3, 0, 27.6, 180, 0.95)
		room.part.fire:light(23.4, 1.4, 25.6, 9, 0.8, FIRE)
		glow(room, 0, 1, 6, 12, 0.6, WARM)
	end,
}

-- Bookshelf and map table ---------------------------------------------------------

bare.library = function(room: Room)
	camp(room, "reading", 0.6, 3, 0, { { "carton_pile", 4, 3, 170, 0.8 } })
end

levels.library = {
	function(room: Room)
		put(room, "bookshelf", -3.05, 3.75)
		put(room, "bookshelf", 3.05, 3.75)
		put(room, "armchair", -4, 0.4, 24, 0, 0.9)
		glow(room, -1.4, 2.2, 5.6, 13, 0.8, WARM)
	end,
}

local function chart(room: Room, x: number) -- the town, on the front of the deck
	room.part.main:prop("wall_map", x, 2.5, -7.9, 0, 0.64)
end

bare.intel = function(room: Room)
	camp(room, "sweeping", -3, 3, 0, { { "junk_heap", -4, 2.4, 30 } })
	put(room, "pallet", 4, 3, 8)
end

levels.intel = {
	function(room: Room)
		camp(room, "planning", 0, 3, 0, { { "desk", 0, 3.4, 0 }, { "stool", 0.4, 1, 30 } })
		chart(room, 19)
		put(room, "wood_crate", -5.4, 4, 10)
		lantern(room, -5.4, 4, 2.82)
	end,
	function(room: Room)
		put(room, "plan_table", 0, 3.4)
		put(room, "stool", -1, 0, 30)
		put(room, "filing_cabinet", -6, 4.2)
		put(room, "filing_cabinet", -7.8, 4.2)
		chart(room, 21)
		lantern(room, -3.2, 3, 3.32)
	end,
	function(room: Room)
		put(room, "plan_table", 1.8, 3.4)
		put(room, "stool", 0.6, 0, 30)
		put(room, "signal_desk", -6, 4, 0, 0, 0.8)
		put(room, "office_chair", -5.8, 1.2, 190)
		chart(room, 22)
		lantern(room, -1.4, 3, 3.32)
	end,
}

-- Roof panels: their batteries ------------------------------------------------------

bare.solar = function(room: Room)
	put(room, "gun_crate", 0, 1.8)
	put(room, "carton_pile", -1, 1.8, 6, 2.45, 0.8)
end

levels.solar = {
	function(room: Room)
		put(room, "battery_bank", 0, 2.3, 0, 0, 0.98)
		local px, pz = Spots.at(room.spot, 2.6, 2.6)
		room.part.lid:box(
			"paint",
			{ 168, 172, 172 },
			{ px - 0.4, 11.5, pz - 0.14 },
			{ px + 0.4, TOP, pz + 0.14 },
			{ solid = false }
		)
		glow(room, 2.6, 1, 4.8, 9, 0.5, { 150, 240, 170 })
	end,
}

-- Shooting range --------------------------------------------------------------------

local RANGE = Spots.RANGE

bare.range = function(room: Room)
	local s, x = room.part.main, RANGE.from
	s:prop("crate_wall", x + 13, 0, 0, -90, 0.62)
	s:prop("crate_wall", x + 13.6, 6.1, 0.4, -90, 0.56)
	s:prop("junk_heap", x + 7.4, 0, -3.6, 40, 0.8)
	s:prop("rubble", x + 8, 0, 3.4, 90)
	room.part.fire:light(x + 5, 8, 0, 18, 0.45, { 196, 214, 236 })
	room.part.fire:prop("wall_lamp", x + 5, 8.6, -RANGE.z + 0.1, 0)
end

-- What a paper target hangs on (Papers, client/RangeTargets).
local function paperStand(room: Room, at: Papers.Paper)
	local s, x = room.part.main, at.x + 0.1
	local half, top = Papers.WIDE / 2, at.high + at.tall / 2
	for _, side in { -half + 0.1, half - 0.1 } do
		s:box(
			"planks",
			{ 128, 100, 66 },
			{ x, 0, at.z + side - 0.08 },
			{ x + 0.16, top + 0.1, at.z + side + 0.08 }
		)
		s:box(
			"planks",
			{ 112, 88, 60 },
			{ x - 0.7, 0, at.z + side - 0.1 },
			{ x + 0.9, 0.16, at.z + side + 0.1 }
		)
	end
	s:box(
		"card",
		{ 150, 122, 84 },
		{ x - 0.06, top - at.tall - 0.08, at.z - half - 0.06 },
		{ x, top + 0.06, at.z + half + 0.06 }
	)
end

-- What the screen with the hits hangs on.
local function screenRods(room: Room)
	local s, at = room.part.lid, Papers.SCREEN
	for _, side in { -0.9, 0.9 } do
		s:box(
			"steel",
			STEEL,
			{ at.x + 0.06, at.y + 0.5, at.z + side - 0.04 },
			{ at.x + 0.14, HIGH, at.z + side + 0.04 }
		)
	end
end

local function lane(room: Room, level: number, id: string, bright: number, colour: Colour)
	local s, x0 = room.part.main, RANGE.from
	s:prop("range_bench", x0 + 7, 0, -2.6, -90)
	if level > 1 then
		s:prop("range_bench", x0 + 7, 0, 3.2, -90)
	else
		s:prop("sandbags", x0 + 7, 0, 3.2, -90, 0.5)
	end
	for _, paper in Papers.list do
		if level >= paper.level then
			paperStand(room, paper)
		end
	end
	screenRods(room)
	s:prop("bullet_trap", RANGE.to - 2.4, 0, 0, -90, 0.74)
	for x = x0 + 19, RANGE.to - 11, 20 do
		room.part.lid:prop(id, x, HIGH, 0, 90)
		s:light(
			x,
			HIGH - (if id == "cord_lamp" then 3.4 else 1),
			0,
			24,
			bright,
			colour,
			if id == "cord_lamp" then nil else 150
		)
	end
	room.part.lid:prop(id, x0 + 5, HIGH, 0, 90)
	s:light(
		x0 + 5,
		HIGH - (if id == "cord_lamp" then 3.4 else 1),
		0,
		20,
		bright,
		WARM,
		if id == "cord_lamp" then nil else 150
	)
end

levels.range = {
	function(room: Room)
		lane(room, 1, "cord_lamp", 0.9, WARM)
		room.part.main:prop("wood_crate", RANGE.from + 3, 0, -4.2, 10)
	end,
	function(room: Room)
		lane(room, 2, "ceiling_light", 1, WARM)
		room.part.main:prop("ammo_boxes", RANGE.from + 2.6, 0, -4.4)
	end,
	function(room: Room)
		local s, x0 = room.part.main, RANGE.from
		lane(room, 3, "ceiling_light", 1.2, COOL)
		s:prop("ammo_boxes", x0 + 2.6, 0, -4.4)
		s:box(
			"paint",
			{ 212, 164, 44 },
			{ x0 + 9.4, 0, -RANGE.z },
			{ x0 + 9.8, 0.03, RANGE.z },
			{ solid = false }
		)
		for _, z in { -RANGE.z, RANGE.z - 0.06 } do -- quiet walls
			s:box("ribbed", { 74, 82, 92 }, { x0 + 7, 0, z }, { RANGE.to, 9, z + 0.06 }, { solid = false }).coat =
				true
		end
	end,
}

-- The walled up tunnel ------------------------------------------------------------------

-- What stands for the wing seen from above, as long as nobody knows of it.
local function buried(room: Room)
	room.part.main:box(
		"soil",
		{ 24, 22, 20 },
		{ WING.from, 13.1, HALL.north - 1 },
		{ WING.to + 1, 17, WING.north },
		{ solid = false }
	)
end

-- The bricks somebody closed it with. `gone` is how far they are out already: a hole with a
-- ragged edge, a little above the middle, that grows.
local COURSE = 0.5 -- studs a row is high
local function bricks(room: Room, gone: number)
	local s, w = room.part.main, HALL.x
	local wide = BREACH.to - BREACH.from
	for row = 0, math.ceil(BREACH.high / COURSE) - 1 do
		local low = row * COURSE
		local top = math.min(low + COURSE, BREACH.high)
		local shade = (row * 5) % 3 * 6
		local function course(from: number, to: number)
			if to - from > 0.1 then
				s:box(
					"brick",
					{ 150 + shade, 96 + shade, 76 + shade },
					{ w + 0.15, low, BREACH.from + from },
					{ w + 0.85, top, BREACH.from + to }
				)
			end
		end
		local across = 1 - ((low + COURSE / 2 - 4.5) / (1 + 3.6 * gone)) ^ 2
		if gone >= 0.9 then
			continue
		elseif gone == 0 or across <= 0 then
			course(0, wide)
			continue
		end
		local half = (0.5 + 2.7 * gone) * math.sqrt(across)
		-- Whole and half bricks stick out of the edge, never the same on both sides.
		course(0, math.max(0, wide / 2 - half - 0.3 + (row * 7 % 4) * 0.2))
		course(math.min(wide, wide / 2 + half + 0.3 - (row * 5 % 3) * 0.3), wide)
	end
	if gone < 0.9 then -- dark behind it, and nobody gets through
		s:box(
			"soil",
			{ 24, 22, 20 },
			{ w + 0.9, 0, BREACH.from },
			{ w + 1, BREACH.high, BREACH.to },
			{ solid = true }
		)
	end
end

local function digging(gone: number, more: (room: Room) -> ())
	return function(room: Room)
		buried(room)
		bricks(room, gone)
		more(room)
	end
end

bare.wall = digging(0, function(room: Room)
	put(room, "rubble", 0.4, 1.6, 90)
	put(room, "junk_heap", -1.4, 2.6, 30, 0, 0.6)
end)

levels.wall = {
	digging(0.24, function(room: Room) -- a hole to look through
		put(room, "tool_cabinet", -2.6, 3, 90, 0, 0.8)
		put(room, "rubble", 0.6, 2.4, 60)
	end),
	digging(0.5, function(room: Room)
		put(room, "tool_cabinet", -2.6, 3, 90, 0, 0.8)
		put(room, "hand_cart", 1, 1.6, 100, 0, 0.5)
		put(room, "rubble", 0, 3, 200, 0, 0.8)
	end),
	digging(0.62, function(room: Room) -- props hold what is above
		local s = room.part.main
		for _, z in { BREACH.from + 0.3, BREACH.to - 0.3 } do
			s:box("planks", { 150, 116, 78 }, { HALL.x - 0.6, 0, z - 0.3 }, { HALL.x, 8, z + 0.3 })
		end
		s:box(
			"planks",
			{ 150, 116, 78 },
			{ HALL.x - 0.7, 8, BREACH.from - 0.4 },
			{ HALL.x + 0.1, 8.7, BREACH.to + 0.4 }
		)
		put(room, "hand_cart", 1, 1.6, 100, 0, 0.5)
	end),
	function(room: Room) -- open, with a steel frame
		local s, w = room.part.main, HALL.x
		for _, z in { BREACH.from, BREACH.to - 0.5 } do
			s:box("paint", GOLD, { w - 0.3, 0, z }, { w + 1.3, BREACH.high, z + 0.5 })
		end
		s:box(
			"paint",
			GOLD,
			{ w - 0.3, BREACH.high - 0.5, BREACH.from },
			{ w + 1.3, BREACH.high + 0.3, BREACH.to }
		)
		s:box(
			"glow",
			{ 255, 226, 170 },
			{ w - 0.36, BREACH.high - 0.3, BREACH.from + 1 },
			{ w - 0.3, BREACH.high, BREACH.to - 1 },
			{ solid = false }
		)
		s:light(w - 1.4, 7, -10.5, 12, 0.8, WARM)
		-- Lamps in the tunnel itself.
		for _, x in { 57, 70 } do
			room.part.lid:prop("ceiling_light", x, HIGH, -14)
			s:light(x, HIGH - 0.9, -14, 24, 1.2, WARM, 150)
		end
		s:overlay("dirt", 58, 0.03, -12, 14, 9, "up", 40)
	end,
}

-- Washroom ------------------------------------------------------------------------

bare.washroom = function(room: Room)
	camp(room, "washing", -2.6, 8.4, 8, { { "junk_heap", -5.4, 8.6, 30 } })
	put(room, "toilet", 4.6, 9.2, 24)
	stain(room, "dirt", 0, 6, 14, 10)
	Draw.onWall(room, "leak", "hall", -2, 10.95, 6, 7, 7)
	room.part.fire:prop("wall_lamp", 60, 8.6, WING.south + 0.1, 0)
	room.part.fire:light(60, 8, 9, 24, 0.5, { 196, 214, 236 })
end

levels.washroom = {
	function(room: Room)
		skin(room, "paint", { 88, 108, 112 }, 0, 4.4, true)
		put(room, "toilet", 4.8, 9.2)
		put(room, "sink", -5, 10)
		put(room, "water_drums", -5.4, 3.4, 80, 0, 0.7)
		put(room, "bucket", -2.8, 9.8)
		stain(room, "dirt", 0, 6, 13, 9)
		lamp(room, "cord_lamp", 0, 6, 1.1, WARM)
	end,
	function(room: Room)
		coat(room, { 70, 98, 106 }, { 210, 212, 204 }, { 42, 62, 76 }, true)
		put(room, "toilet", 5.6, 9.2)
		put(room, "toilet", 2, 9.2)
		for _, x in { 0.2, 3.8 } do
			slab(room, "paint", { 92, 116, 122 }, { x - 0.1, 0.6, 7 }, { x + 0.1, 6.6, 10.9 }, true)
		end
		put(room, "wash_trough", -6.6, 5.6, 90)
		put(room, "bucket", -1.2, 9.8)
		lamp(room, "ceiling_light", 0, 6, 1.4, COOL)
	end,
	function(room: Room)
		ground(room, "tiles", { 150, 168, 176 })
		skin(room, "tiles", { 196, 214, 216 }, 0, 7, true)
		skin(room, "paint", GOLD, 7, 7.25, true)
		skin(room, "plaster", { 224, 224, 216 }, 7.25, HIGH, true)
		put(room, "toilet", 5.6, 9.2)
		put(room, "toilet", 2, 9.2)
		for _, x in { 0.2, 3.8 } do
			slab(room, "paint", { 44, 62, 72 }, { x - 0.1, 0.6, 7 }, { x + 0.1, 7, 10.9 }, true)
		end
		-- A shower in the corner, behind glass.
		slab(room, "glass", { 190, 220, 226 }, { -3.2, 0, 7 }, { -3.1, 7.6, 10.9 }, true)
		put(room, "wall_pipes", -5.6, 10.8, 0, 7.4, 0.16)
		put(room, "wash_trough", -6.6, 3, 90, 0, 0.6)
		put(room, "washing_machines", 6.7, 3.4, -90, 0, 0.55)
		lamp(room, "ceiling_light", -3, 6, 1.5, COOL)
		lamp(room, "ceiling_light", 4, 6, 1.5, COOL)
	end,
}

-- Air scrubber and hatch --------------------------------------------------------------

bare.filter = function(room: Room)
	camp(room, "drips", 3.4, 7.4, 0, { { "junk_heap", 4, 8, 200 } })
	Draw.plan(room, -1.4, 6, 5, 4)
	put(room, "oil_drum", -4.2, 8, 20)
	stain(room, "dirt", 0, 5, 12, 10)
end

levels.filter = {
	function(room: Room)
		coat(room, { 52, 66, 66 }, { 214, 210, 196 }, GOLD)
		ground(room, "concrete", { 128, 132, 128 })
		put(room, "air_scrubber", 0.6, 7.8)
		put(room, "gas_cage", -4.6, 3.4, 90, 0, 0.6)
		put(room, "fire_extinguisher", -5, 9.9, 0, 3.4)
		slab(room, "paint", { 212, 164, 44 }, { -3.6, 0.06, 4.8 }, { 4.8, 0.1, 5.2 })
		lamp(room, "ceiling_light", 0, 4, 1.4, COOL)
	end,
}

bare.hatch = function(room: Room)
	put(room, "junk_heap", 0, 6, 70, 0, 1.1)
	put(room, "wood_crate", 2.4, 8, 30)
	stain(room, "dirt", 0, 5, 9, 9)
end

levels.hatch = {
	function(room: Room)
		skin(room, "paint", { 46, 42, 42 }, 0, HIGH)
		put(room, "hatch_lid", 0, 5.8)
		put(room, "rug", 0, 1.4, 90, 0.02, 0.5)
		local s, spot = room.part.fire, room.spot
		for i, at in { { -3.6, 8.6 }, { 3.6, 8.8 }, { -3.7, 3 }, { 3.7, 3.4 }, { 0, 9.4 } } do
			local x, z = Spots.at(spot, at[1], at[2])
			s:prop("candles", x, 0, z, i * 70)
		end
		for _, at in { { 0, 8.4 }, { 0, 3.4 } } do
			local x, z = Spots.at(spot, at[1], at[2])
			s:light(x, 2.4, z, 13, 0.9, { 255, 140, 70 })
		end
	end,
}

-- In the tunnel ---------------------------------------------------------------------------

bare.gym = function(room: Room)
	camp(room, "lifting", 1.6, 7.4, 6, { { "junk_heap", 5.4, 9.6, 100, 1.2 } })
	put(room, "pallet", -4.6, 9.6, 5)
	lantern(room, -4.6, 9.4, 0.62)
	stain(room, "dirt", 0, 6, 15, 11)
end

levels.gym = {
	function(room: Room)
		coat(room, { 52, 62, 66 }, { 214, 210, 196 }, GOLD)
		put(room, "gym_mat", 0, 6.2, 0, 0, 1.3)
		put(room, "barbell_bench", -4.2, 6.4)
		put(room, "punch_bag", 3, 5.6)
		put(room, "dumbbell_rack", 1.4, 10.9)
		-- A mirror along the back.
		slab(room, "glass", { 150, 166, 170 }, { -7, 1, 11.8 }, { 7, 8, 11.9 })
		slab(room, "paint", GOLD, { -7.1, 7.98, 11.76 }, { 7.1, 8.1, 11.92 })
		put(room, "bench", 6.9, 4.4, -90, 0, 0.8)
		put(room, "wall_clock", 0, 11.8, 0, 9.6)
		lamp(room, "ceiling_light", -4, 6, 1.6, COOL)
		lamp(room, "ceiling_light", 4, 6, 1.6, COOL)
		lantern(room, -6.5, 10.9, 0) -- burns without power too, like those below
	end,
}

bare.trophies = function(room: Room)
	camp(room, "keepsakes", -0.8, 5.2, 0, { { "carton_pile", -1, 4.6, 8 } })
	put(room, "rubble", 2.8, 3, 60, 0, 0.8)
end

local function boards(count: number): (room: Room) -> ()
	return function(room: Room)
		skin(room, "paint", { 58, 46, 40 }, 0, HIGH)
		for _, wall in Pegs.boards(count) do
			put(room, "trophy_board", wall.x, wall.deep, wall.turn, wall.y, wall.scale)
		end
		if count > 2 then
			slab(room, "paint", GOLD, { -4.5, 0, 5.8 }, { 4.5, 0.4, 5.92 })
			put(room, "armchair", 3, 1, 160, 0, 0.9)
		end
		glow(room, 0, 3.6, 6.4, 12, 0.9, WARM)
		lantern(room, -3.8, 4.6, 0)
	end
end

levels.trophies = { boards(1), boards(2), boards(3) }

bare.guns = function(room: Room)
	put(room, "wood_crate", -4, 5.6, 20)
	lantern(room, -4, 5.6, 2.82)
	camp(room, "cleaning", 1.4, 6, -4, { { "junk_heap", 2.4, 5, 70 } })
	stain(room, "dirt", 0, 4, 13, 8)
end

local function racks(count: number): (room: Room) -> ()
	return function(room: Room)
		coat(room, { 44, 50, 52 }, { 206, 202, 190 }, GOLD)
		ground(room, "rubber", { 76, 78, 78 })
		for _, wall in Pegs.racks(count) do
			put(room, "gun_wall", wall.x, wall.deep, wall.turn, wall.y, wall.scale)
		end
		if count > 2 then
			put(room, "gun_crate", 0, 2.6)
			put(room, "ammo_boxes", 0, 2.6, 0, 2.45, 0.8)
			lantern(room, -1.8, 2.6, 2.45)
		else
			put(room, "ammo_boxes", -5.4, 6.4, 20)
			lantern(room, 5.4, 6.4, 0)
		end
		lamp(room, "ceiling_light", 0, 3.6, 1.6, WARM)
		glow(room, 0, 6, 7.6, 12, 0.8, WARM)
	end
end

levels.guns = { racks(1), racks(2), racks(3) }

bare.gear = function(room: Room)
	camp(room, "clothes", 1.8, 5.2, 0, { { "carton_pile", 2, 5.4, 160 } })
	put(room, "pallet", -3.8, 4.6, 80)
end

local function stands(count: number): (room: Room) -> ()
	return function(room: Room)
		coat(room, { 52, 56, 48 }, { 208, 204, 190 }, GOLD)
		for i = 1, 3 do
			local x = (i - 2) * 2.7 + 1.6
			if i <= count then
				-- A step of its own under each.
				slab(room, "planks", { 104, 74, 50 }, { x - 1.2, 0, 4 }, { x + 1.2, 0.4, 6.6 }, true)
				put(room, if room.worn and room.worn[i] then "kit_stand" else "gear_stand", x, 5.3, 0, 0.4)
			end
		end
		put(room, "sewing_table", -4, 5.6, 0, 0, 0.94)
		if count > 1 then
			slab(room, "glass", { 150, 166, 170 }, { -0.4, 1, 6.86 }, { 5.8, 7.6, 6.92 })
			slab(room, "paint", GOLD, { -0.5, 7.6, 6.84 }, { 5.9, 7.8, 6.92 })
		end
		glow(room, 1.6, 2.4, 8, 14, 1.1, WARM)
		lantern(room, -2, 6, 0)
		lamp(room, if count > 2 then "ceiling_light" else "cord_lamp", 0, 3, 1.1, WARM)
	end
end

levels.gear = { stands(1), stands(2), stands(3) }

return { levels = levels, bare = bare }
