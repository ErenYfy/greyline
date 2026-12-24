--!strict
-- Writes the whole map as boxes and marks, for fight.py to measure how it
-- plays: lune run tools/map/fight <out folder>
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local Walk = require("../../tests/walk")
local arena = require("../../tests/arena")
local harness = require("../../tests/harness")
local Ground = harness.shared("Map/Ground")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Map = harness.shared("Map")
local Inventory = harness.shared("Inventory")

-- Half as wide as the trunks in server/Map.
local TRUNKS =
	{ spruce_tall = 0.85, spruce_mid = 0.65, spruce_small = 0.4, birch_tall = 0.7, birch_mid = 0.5 }
local boxes: { any }, marks: { any }, lights: { any }, trees: { any } = {}, {}, {}, {}

local function add(sketch: any, zone: string)
	for _, b in Walk.blocks(sketch) do
		if b.solid then
			table.insert(boxes, { b.x, b.y, b.z, b.hx, b.hy, b.hz, b.c, b.s })
		end
	end
	for _, piece in sketch.pieces do
		if piece.kind == "prop" and TRUNKS[piece.id] then
			local r, h = TRUNKS[piece.id] * piece.size[1], 7 * piece.size[1]
			table.insert(boxes, { piece.at[1], piece.at[2] + h, piece.at[3], r, h, r, 1, 0 })
			table.insert(trees, { piece.at[1], piece.at[3], piece.id })
		end
	end
	for _, mark in sketch.marks do
		table.insert(marks, { tag = mark.tag, at = mark.at, zone = zone, about = mark.attributes })
	end
	for _, light in sketch.lights do
		table.insert(lights, { at = light.at, range = light.range, bright = light.bright, zone = zone })
	end
end

for _, list in { Map.areas, Map.planned, Map.between } do
	for _, area in list do
		add(area.build(), area.zone)
	end
end
add(Map.edges(), "edge")

-- What a place to search is worth on average.
local function worth(item: any): number
	local total = 0
	Inventory.walk(item, function(thing: any)
		local def = Items.get(thing.id)
		total += (def and def.price or 0) * Inventory.count(thing)
		return false
	end)
	return total
end
local loot: { [string]: number } = {}
for kind in LootRoll.places do
	local random, uid, total = arena.random(5), 0, 0
	for _ = 1, 300 do
		local item = LootRoll.at(kind, function()
			uid += 1
			return tostring(uid)
		end, random)
		if item then
			total += worth(item)
		end
	end
	loot[kind] = total / 300
end

local ground = {}
for z = -1000, 1000, 8 do
	local row = {}
	for x = -1000, 1000, 8 do
		table.insert(row, Ground.height(x, z))
	end
	table.insert(ground, row)
end
local bounds = {}
for _, list in { Map.areas, Map.planned } do
	for _, area in list do
		bounds[area.zone] = area.bounds
	end
end
local out = (process.args[1] or "mapout") .. "/fight.json"
fs.writeFile(
	out,
	serde.encode("json", {
		boxes = boxes,
		marks = marks,
		lights = lights,
		trees = trees,
		loot = loot,
		ground = ground,
		bounds = bounds,
	})
)
print(`{#boxes} boxes, {#marks} marks, {#lights} lights`)
