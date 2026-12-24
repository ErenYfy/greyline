--!strict
-- Writes the map as JSON for the offline preview:
--   lune run tools/map/dump <out folder> [zone]
-- Without a zone it writes every finished area. Roads, track and trees around
-- an area come along, up to MARGIN studs away.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Ground = harness.shared("Map/Ground")
local Map = harness.shared("Map")
local Props = harness.shared("Map/Props")
local Scatter = harness.shared("Map/Scatter")
local Surfaces = harness.shared("Map/Surfaces")

local folder = process.args[1] or "mapout"
local only = process.args[2]
local STEP, MARGIN = 4, 130

local around: { any } = {}
for _, area in Map.between do
	for _, piece in area.build().pieces do
		table.insert(around, piece)
	end
end

local list = table.clone(Map.areas)
for _, area in Map.planned do
	if area.zone == only then
		table.insert(list, area)
	end
end

for _, area in list do
	if only and area.zone ~= only then
		continue
	end
	local sketch = area.build()
	-- The gas station brings its own surroundings.
	local alone = area.zone == "Gas station"
	local m = if alone then 0 else MARGIN
	local b = {
		x0 = area.bounds.x0 - m,
		z0 = area.bounds.z0 - m,
		x1 = area.bounds.x1 + m,
		z1 = area.bounds.z1 + m,
	}
	for _, piece in if alone then {} else around do
		local x, z = piece.at[1], piece.at[3]
		local far = if piece.kind == "box" then math.max(piece.size[1], piece.size[3]) / 2 else 0
		if x + far > b.x0 and x - far < b.x1 and z + far > b.z0 and z - far < b.z1 then
			if piece.kind ~= "prop" or Props[piece.id] then
				table.insert(sketch.pieces, piece)
			end
		end
	end
	local ground = { x0 = b.x0, z0 = b.z0, step = STEP, rows = {} :: { any }, surfaces = {} :: { any } }
	for z = b.z0, b.z1, STEP do
		local heights, kinds = {}, {}
		for x = b.x0, b.x1, STEP do
			table.insert(heights, Ground.height(x, z))
			table.insert(kinds, Ground.surface(x, z))
		end
		table.insert(ground.rows, heights)
		table.insert(ground.surfaces, kinds)
	end
	local grass = {}
	for cx = math.floor(b.x0 / Scatter.CELL), math.floor(b.x1 / Scatter.CELL) do
		for cz = math.floor(b.z0 / Scatter.CELL), math.floor(b.z1 / Scatter.CELL) do
			local plant = Scatter.grass(cx, cz)
			if plant then
				table.insert(
					grass,
					{ plant.id, plant.x, Ground.height(plant.x, plant.z), plant.z, plant.turn, plant.scale }
				)
			end
		end
	end
	local name = string.gsub(area.zone, "%W", "")
	fs.writeFile(
		`{folder}/{name}.json`,
		serde.encode("json", {
			pieces = sketch.pieces,
			marks = sketch.marks,
			lights = sketch.lights,
			ground = ground,
			grass = grass,
			middle = area.middle,
			surfaces = Surfaces,
		})
	)
	print(
		`{area.zone}: {#sketch.pieces} pieces, {#sketch.marks} marks, {#sketch.lights} lights, {#grass} grass`
	)
end
