--!strict
-- Writes the map as JSON for the offline preview:
--   lune run tools/map/dump <out folder> [zone name]
--   lune run tools/map/dump <out folder> Open x0,z0,x1,z1   (a piece of the open land)
--   lune run tools/map/dump <out folder> Whole             (everything, for pictures from above)
-- Areas that aren't built yet are written too, with the woods and roads round them.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Ground = harness.shared("Map/Ground")
local Lamps = harness.shared("Map/Lamps")
local Map = harness.shared("Map")
local Plan = harness.shared("Map/Plan")
local Props = harness.shared("Map/Props")
local Scatter = harness.shared("Map/Scatter")
local Sketch = harness.shared("Map/Sketch")
local Surfaces = harness.shared("Map/Surfaces")

local folder = process.args[1] or "mapout"
local only = process.args[2]
local STEP = 4
local ROUND = 260 -- studs of the rest of the map drawn round an area

local all = table.clone(Map.areas)
table.move(Map.planned, 1, #Map.planned, #all + 1, all)
-- FIELD=x0,z0,x1,z1 with the zone "Field" writes a piece of the open land.
if process.env.FIELD then
	local n = string.split(process.env.FIELD, ",")
	local x0, z0, x1, z1 =
		tonumber(n[1]) :: number, tonumber(n[2]) :: number, tonumber(n[3]) :: number, tonumber(n[4]) :: number
	table.insert(all, {
		zone = "Field",
		bounds = { x0 = x0, z0 = z0, x1 = x1, z1 = z1 },
		middle = { (x0 + x1) / 2, (z0 + z1) / 2 },
		build = function()
			return Sketch.new(0, 0, 0)
		end,
	})
end
local nature: { any } = {}
for _, area in Map.between do
	table.move(area.build().pieces, 1, 100000, #nature + 1, nature)
end

if only == "Whole" then
	for _, area in Map.areas do
		table.move(area.build().pieces, 1, 100000, #nature + 1, nature)
	end
end
if only == "Open" or only == "Whole" then
	local half = Plan.HALF
	local v = string.split(process.args[3] or `{-half},{-half},{half},{half}`, ",")
	local x0, z0, x1, z1 =
		tonumber(v[1]) :: number, tonumber(v[2]) :: number, tonumber(v[3]) :: number, tonumber(v[4]) :: number
	all = {
		{
			zone = only,
			bounds = { x0 = x0, z0 = z0, x1 = x1, z1 = z1 },
			middle = { (x0 + x1) / 2, (z0 + z1) / 2 },
			build = function()
				local s = Sketch.new(0, 0, 0)
				for _, area in Map.between do
					table.move(area.build().lights, 1, 100, #s.lights + 1, s.lights)
				end
				return s
			end,
		},
	}
end

local open = only == "Open" or only == "Whole"
for _, area in all do
	local station = area.zone == "Gas station" -- it brings its own woods and road
	if only and area.zone ~= only then
		continue
	end
	local sketch = area.build()
	local near, b = {}, area.bounds
	if not station then
		b = { x0 = b.x0 - ROUND, z0 = b.z0 - ROUND, x1 = b.x1 + ROUND, z1 = b.z1 + ROUND }
		for _, piece in nature do
			local reach = math.max(piece.size[1], piece.size[3]) / 2
			if
				piece.at[1] + reach > b.x0
				and piece.at[1] - reach < b.x1
				and piece.at[3] + reach > b.z0
				and piece.at[3] - reach < b.z1
			then
				table.insert(near, piece)
			end
		end
	end
	local ground = {
		x0 = b.x0,
		z0 = b.z0,
		step = STEP,
		water = Ground.WATER,
		rows = {} :: { any },
		surfaces = {} :: { any },
	}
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
	b = area.bounds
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
			pieces = if open then near else sketch.pieces,
			near = if open then {} else near,
			origin = sketch.origin,
			marks = sketch.marks,
			lights = sketch.lights,
			lamps = Lamps.of(sketch),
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
