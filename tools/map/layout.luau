--!strict
-- Writes the whole map as flat shapes for tools/map/floorplan.py:
--   lune run tools/map/layout <out folder>
-- and prints what every planned area has and which models it still needs.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Ground = harness.shared("Map/Ground")
local Map = harness.shared("Map")
local Plan = harness.shared("Map/Plan")
local Props = harness.shared("Map/Props")
local Wanted = harness.shared("Map/Wanted")

local folder = process.args[1] or "mapout"
local STEP = 8

local out = { areas = {} :: { any }, ground = {} :: { any }, canal = Plan.canal, edges = Map.edges().marks }
for z = -Plan.HALF, Plan.HALF, STEP do
	local row = {}
	for x = -Plan.HALF, Plan.HALF, STEP do
		table.insert(row, math.round(Ground.height(x, z) * 10) / 10)
	end
	table.insert(out.ground, row)
end

for stage, list in { finished = Map.areas, planned = Map.planned, between = Map.between } do
	for _, area in list do
		local sketch = area.build()
		local shapes, count, wanted = {}, {}, {}
		for _, piece in sketch.pieces do
			if piece.kind == "overlay" or piece.kind == "climb" then
				continue
			end
			local low, high
			local at, turn = piece.at, piece.turn[2]
			if piece.kind == "box" then
				local s = piece.size
				low, high = { -s[1] / 2, -s[2] / 2, -s[3] / 2 }, { s[1] / 2, s[2] / 2, s[3] / 2 }
			elseif Props[piece.id] then
				low, high = Props[piece.id].low, Props[piece.id].high
			else
				local w = Wanted[piece.id]
				low, high = { -w.w / 2, 0, -w.d / 2 }, { w.w / 2, w.h, w.d / 2 }
				wanted[piece.id] = (wanted[piece.id] or 0) + 1
			end
			table.insert(shapes, {
				piece.kind,
				piece.id,
				at[1],
				at[2],
				at[3],
				turn,
				low[1],
				low[2],
				low[3],
				high[1],
				high[2],
				high[3],
				piece.clear,
			})
		end
		for _, mark in sketch.marks do
			count[mark.tag] = (count[mark.tag] or 0) + 1
		end
		table.insert(
			out.areas,
			{ zone = area.zone, stage = stage, bounds = area.bounds, shapes = shapes, marks = sketch.marks }
		)
		if stage ~= "finished" then
			local names = {}
			for id, n in wanted do
				table.insert(names, `{id} x{n}`)
			end
			table.sort(names)
			print(`{area.zone}: {#sketch.pieces} pieces, {serde.encode("json", count)}`)
			print(`  models to make: {table.concat(names, ", ")}`)
		end
	end
end
fs.writeDir(folder)
fs.writeFile(`{folder}/layout.json`, serde.encode("json", out))
