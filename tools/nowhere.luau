--!strict
-- Which guns, bags and other things turn up nowhere, or hardly ever: rolls a
-- whole map many times, the furniture and what lies in the open (town.py and
-- loose.py of the map write the two lists).
--   lune run tools/nowhere <places.json> <loose.json> [raids]
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../tests/harness")
local street = require("../tests/street")
local Furniture = harness.shared("Map/Furniture")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Sizes = harness.shared("View/Sizes")

local places: any = serde.decode("json", fs.readFile(process.args[1]))
local spots: any = serde.decode("json", fs.readFile(process.args[2]))
local RAIDS = tonumber(process.args[3]) or 300
local random = street.dice(1)
local found: { [string]: number } = {}

local function count(root: any)
	Inventory.walk(root, function(item)
		found[item.id] = (found[item.id] or 0) + 1 / RAIDS
	end)
end
for _ = 1, RAIDS do
	for _, place in places.places do
		local kind = Furniture[place.game]
		count(LootRoll.furniture(kind.root, place.loot or kind.loot, street.uid, random))
	end
	for _, spot in spots do
		local item = LootRoll.at(spot.kind, street.uid, random, harness.Vector3.new(table.unpack(spot.space)))
		if item then
			count(item)
		end
	end
end

local all: { any } = {}
for _, def in Items.list do
	local heap = LootRoll.heap(def)
	if def.price > 0 and not def.trophy and (heap == "gun" or heap == "bag" or not found[def.id]) then
		table.insert(all, { def = def, heap = heap, each = found[def.id] or 0 })
	end
end
table.sort(all, function(a, b)
	return if a.heap == b.heap then a.each < b.each else a.heap < b.heap
end)
print("in how many raids of 100 one could find it, cells, studs, price")
for _, one in all do
	local size = Sizes[one.def.id]
	local studs = if size then table.concat(size, " x ") else "no model"
	print(
		string.format(
			"%-8s %-26s %6.1f  %dx%d  %-20s %7d",
			one.heap,
			one.def.id,
			one.each * 100,
			one.def.size.w,
			one.def.size.h,
			studs,
			one.def.price
		)
	)
end
