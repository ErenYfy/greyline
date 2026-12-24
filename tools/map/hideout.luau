--!strict
-- Writes the hideout as JSON for the offline preview (tools/map/render.py):
--   lune run tools/map/hideout <out folder> <name> [room=level ...] [off] [open]
-- "off" is without power, "open" without the ceiling. Stations not named are not built;
-- "start", "half" and "full" name them all.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Place = harness.shared("Hideout/Place")
local Surfaces = harness.shared("Map/Surfaces")

local folder, name = process.args[1], process.args[2]
local level: { [string]: number } = {}
local off, open = false, false
local SETS: { [string]: { [string]: number } } = { start = { stash = 1 }, half = {}, full = {} }
for _, spot in Place.spots do -- all of them half way, but for what lies behind the wall
	local most = #Place.levels[spot.id]
	SETS.full[spot.id] = most
	SETS.half[spot.id] = if spot.behind
			or spot.id == "solar"
			or spot.id == "still"
		then 0
		elseif spot.id == "wall" then 3
		elseif spot.id == "medical" or spot.id == "server" or spot.id == "washroom" then 1
		else math.ceil(most / 2)
end
for i = 3, #process.args do
	local word = process.args[i]
	local id, number = string.match(word, "^(%w+)=(%d)$")
	if id then
		level[id] = tonumber(number) :: number
	elseif SETS[word] then
		level = table.clone(SETS[word])
	elseif word == "off" then
		off = true
	else
		open = open or word == "open"
	end
end

local pieces: { any }, lights: { any } = {}, {}
local function add(part: any)
	for kind, sketch in part do
		if not (open and (kind == "lid" or kind == "near")) then
			table.move(sketch.pieces, 1, #sketch.pieces, #pieces + 1, pieces)
		end
		if kind == "fire" or not off then -- the light stays when its lamp is cut away
			table.move(sketch.lights, 1, #sketch.lights, #lights + 1, lights)
		end
	end
end
add(Place.shell(Place.stage(level)))
for _, spot in Place.spots do
	add(Place.room(spot.id, level[spot.id] or 0, { true, false, true }))
end
fs.writeFile(
	`{folder}/{name}.json`,
	serde.encode("json", {
		pieces = pieces,
		origin = { 0, 0, 0 },
		marks = {},
		lights = lights,
		middle = { 0, 0 },
		surfaces = Surfaces,
		inside = true, -- no sky, ground or trees
		dark = off,
	})
)
print(`{name}: {#pieces} pieces, {#lights} lights`)
