--!strict
-- Writes the map as JSON for the offline preview:
--   lune run tools/map/dump <out folder>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Ground = harness.shared("Map/Ground")
local Map = harness.shared("Map")
local Scatter = harness.shared("Map/Scatter")
local Surfaces = harness.shared("Map/Surfaces")

local folder = process.args[1] or "mapout"
local STEP = 4

for _, area in Map.areas do
	local sketch = area.build()
	local b = area.bounds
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
