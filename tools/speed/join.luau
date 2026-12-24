--!strict
-- Works out how long joining takes and what a full raid needs in memory:
--
--   lune run tools/speed/join.luau <out>/manifest.json
--
-- Estimates, from the models of tools/upload and the numbers right below. What
-- Roblox really does only a test in the game can say.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Hideout = harness.shared("Hideout")
local Items = harness.shared("Items")
local Map = harness.shared("Map")
local Place = harness.shared("Hideout/Place")

assert(process.args[1], "usage: lune run tools/speed/join.luau <manifest.json>")
local manifest = serde.decode("json", fs.readFile(process.args[1]))

local MB = 1e6
local LINE = 5 * MB -- bytes a second that really arrive on 50 Mbit/s
local START, TRAVEL = 6, 4 -- seconds of Roblox's own work: starting up, changing the place
local THING, THING_HELD = 120, 1500 -- bytes to send one part or model, and to keep it
local TRIANGLE, TRIANGLE_HELD = 15, 36
local PIXEL, PIXEL_HELD = 0.9, 1.33 -- of a model's picture, with its smaller copies
local ICON, ICON_HELD = 1.1, 4 -- of a picture on the screen, which isn't packed
local SURFACES = 105 * 1024 * 1024 -- pixels of the map's surfaces, see the upload pack
local NEAR, FAR = 100, 768 -- studs: what has to be there first, and what is sent at all
local STASH = 120 -- pictures shown right away
local ENGINE = 900 * MB -- Roblox itself with an empty place, scripts and sounds
local SOLDIERS_HELD = 834 * MB -- pictures of 40 soldiers, from count.luau

type Load = { things: number, triangles: number, pixels: number, icons: number }

local function model(load: Load, met: { [string]: boolean }, shelf: string, id: string)
	for _, mesh in (manifest.models[shelf] or {})[id] or {} do
		load.things += 2
		load.triangles += mesh.triangles
		for _, mark in mesh.textures do
			if not met[mark] then -- one picture can be on many meshes
				met[mark] = true
				load.pixels += manifest.pictures[mark].pixels ^ 2
			end
		end
	end
	load.things += 1
end

-- The pieces of a sketch near a spot. The same prop many times is one download.
local function sketch(load: Load, seen: { [string]: boolean }, it: any, x: number, z: number, reach: number)
	for _, piece in it.pieces do
		if math.sqrt((piece.at[1] - x) ^ 2 + (piece.at[3] - z) ^ 2) > reach then
			continue
		end
		local prop = if piece.kind == "prop" then manifest.props[piece.id] else nil
		load.things += if prop then #prop.parts + 1 else 1
		if prop and not seen[piece.id] then
			seen[piece.id] = true
			load.triangles += prop.triangles
		end
	end
end

local function bytes(load: Load, held: boolean): number
	return load.things * (if held then THING_HELD else THING)
		+ load.triangles * (if held then TRIANGLE_HELD else TRIANGLE)
		+ load.pixels * (if held then PIXEL_HELD else PIXEL)
		+ load.icons * (if held then ICON_HELD else ICON)
end

local function new(): Load
	return { things = 0, triangles = 0, pixels = 0, icons = 0 }
end

local function say(name: string, first: Load, own: number)
	-- Pictures on models get sharp while one already plays (Texture Streaming).
	local later = first.pixels * PIXEL
	local need = bytes(first, false) - later
	print(
		string.format(
			"%-44s %5.1f MB, about %3.0f s, then %3.0f MB while playing",
			name,
			need / MB,
			own + need / LINE,
			later / MB
		)
	)
end

-- All models, as they were sent to everyone before server/Shelf.
local library = new()
for shelf, models in manifest.models do
	for id in models do
		model(library, {}, shelf, id)
	end
end
for _, prop in manifest.props do
	library.things += #prop.parts * 2 + 1
end

-- What somebody carries: a dressed soldier with two guns and what goes on them.
local gear, worn = new(), {}
for _, one in
	{
		{ "Wear", "uniform_167" },
		{ "Wear", "helmet_clearholt_warden" },
		{ "Wear", "carrier_strake_op6" },
		{ "Wear", "pack_grimwald_trizip" },
		{ "Guns", "ar556_sentry" },
		{ "Guns", "k45p_thorn" },
		{ "GunParts", "mag_ar556_30" },
		{ "GunParts", "optic_dot_micro" },
		{ "Items", "medkit_field" },
	}
do
	model(gear, worn, one[1], one[2])
end

-- `old`: the pictures as they were drawn, 512 long. `new`: 96 for each cell.
local function icons(small: boolean): number
	local all, count = 0, 0
	for _, def in Items.list do
		if string.sub(def.id, 1, 1) ~= "@" then
			local long, short = math.max(def.size.w, def.size.h), math.min(def.size.w, def.size.h)
			local side = if small then math.max(192, 96 * long) else 512
			all += side * side * short / long
			count += 1
		end
	end
	return all / count
end

local home = new()
local levels: { [string]: number } = {}
for _, room in Hideout.list do
	levels[room.id] = 1
end
local seen: { [string]: boolean } = {}
local rooms = { Place.shell(Place.stage(levels)) }
for _, room in Hideout.list do
	table.insert(rooms, Place.room(room.id, 1))
end
for _, room in rooms do
	for _, layer in room do
		sketch(home, seen, layer, 0, 0, math.huge)
	end
end

local function both(...: Load): Load
	local sum: any = new()
	for _, load in { ... } do
		for key, value in load :: any do
			sum[key] += value
		end
	end
	return sum
end

for _, now in { false, true } do
	print(if now then "NOW" else "BEFORE")
	local base = if now then new() else { things = library.things, triangles = 0, pixels = 0, icons = 0 }
	local stash = new()
	stash.icons = STASH * icons(now)
	local lobby = both(base, home, gear, stash)
	say("first join, to the hideout", lobby, START)
	say("from a raid back to the hideout", lobby, TRAVEL)
	-- Raids start at the edge; the worst place to load is the middle of an area.
	local worst, name = new(), ""
	for _, area in Map.areas do
		local load = new()
		sketch(load, {}, area.build(), area.middle[1], area.middle[2], NEAR)
		if bytes(load, false) > bytes(worst, false) then
			worst, name = load, area.zone
		end
	end
	say(`into a raid, at worst ({name})`, both(base, worst, gear), TRAVEL)
	-- A raid in full swing, seen from the busiest place.
	local most, where = new(), ""
	for _, spot in Map.areas do
		local load, met = new(), {}
		for _, list in { Map.areas, Map.between } do
			for _, area in list do
				sketch(load, met, area.build(), spot.middle[1], spot.middle[2], FAR)
			end
		end
		if load.things > most.things then
			most, where = load, spot.zone
		end
	end
	local shown = new()
	shown.icons = STASH * icons(now)
	local parts = {
		{ "Roblox, scripts and sounds", ENGINE },
		{ "models nobody sees", bytes(base, true) },
		{ `the map round {where}`, bytes(most, true) },
		{ "its surfaces", SURFACES * PIXEL_HELD },
		{ "40 soldiers", SOLDIERS_HELD },
		{ "pictures of an open inventory", bytes(shown, true) },
	}
	local sum = 0
	for _, part in parts :: { any } do
		sum += part[2]
		print(string.format("  %-42s %6.0f MB", part[1], part[2] / MB))
	end
	print(string.format("  %-42s %6.0f MB", "a full raid in memory", sum / MB))
end
