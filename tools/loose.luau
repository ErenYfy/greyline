--!strict
-- What lies in the open: rolls a list of spots (from loose.py of the map) many
-- times and prints what is there and what it is worth, or writes down one raid.
--   lune run tools/loose <spots.json> [raids] [spots for each piece of furniture]
--   lune run tools/loose <spots.json> one <out.json> [seed]
-- With "full" for "one" something lies on every spot, to look at them all.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../tests/harness")
local street = require("../tests/street")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")

local spots: { any } = serde.decode("json", fs.readFile(process.args[1]))

local function roll(spot: any, random: () -> number): any
	return LootRoll.at(spot.kind, street.uid, random, harness.Vector3.new(table.unpack(spot.space)))
end

if process.args[2] == "one" or process.args[2] == "full" then
	local random = street.dice(tonumber(process.args[4]) or 1)
	for _, spot in spots do
		local item = roll(spot, random)
		while item == nil and process.args[2] == "full" do
			item = roll(spot, random)
		end
		spot.item, spot.count = item and item.id, item and item.count
		spot.stands = item ~= nil and fs.isFile(`assets/Items/{item.id}.rbxm`)
	end
	fs.writeFile(process.args[3], serde.encode("json", spots))
	return
end

local RAIDS = tonumber(process.args[2]) or 200
local random = street.dice(1)
local kinds: { [string]: { spots: number, there: number, worth: number, best: number } } = {}
local found: { [string]: number } = {}
local total, there = 0, 0
for _ = 1, RAIDS do
	for _, spot in spots do
		local kind = kinds[spot.kind] or { spots = 0, there = 0, worth = 0, best = 0 }
		kinds[spot.kind] = kind
		kind.spots += 1 / RAIDS
		local item = roll(spot, random)
		if item then
			local worth = street.worth(item)
			kind.there += 1 / RAIDS
			kind.worth += worth / RAIDS
			kind.best = math.max(kind.best, worth)
			found[item.id] = (found[item.id] or 0) + 1 / RAIDS
			total += worth / RAIDS
			there += 1 / RAIDS
		end
	end
end
print(string.format("%-10s %6s %6s %8s %8s", "sort", "spots", "there", "worth", "best"))
for name, kind in kinds do
	print(string.format("%-10s %6.0f %6.1f %8.0f %8.0f", name, kind.spots, kind.there, kind.worth, kind.best))
end
print(string.format("%d spots, %.0f things each raid, worth %.0f Marks", #spots, there, total))
print(`the cheap gear is worth {math.floor(street.price(street.gear.cheap))} Marks`)
-- What it changes for a raid: beside every place somebody searches they pass
-- some of these spots, about as many as there are for each piece of furniture.
local function raids(spotsEach: number, places: number, seconds: number): number
	local worth = {}
	for i = 1, 400 do
		local more = {}
		for _ = 1, math.floor(places * spotsEach + 0.5) do
			table.insert(more, (roll(spots[1 + math.floor(random() * #spots)], random)))
		end
		worth[i] = street.raid(street.station, random, 1, seconds, places, nil, { more })[1].worth
	end
	return street.at(worth, 0.5) / street.price(street.gear.cheap)
end
print("a raid brings, in cheap kits:   without   with")
for name, raid in { careful = { 12, 600 }, ["alone, 20 min"] = { 57, 1200 } } do
	local each = if process.args[3] then tonumber(process.args[3]) :: number else 2
	print(
		string.format("  %-28s %7.2f %6.2f", name, raids(0, raid[1], raid[2]), raids(each, raid[1], raid[2]))
	)
end
local names = {}
for id in found do
	table.insert(names, id)
end
table.sort(names, function(a, b)
	return found[a] > found[b]
end)
for i = 1, math.min(40, #names) do
	print(string.format("  %-28s %.2f a raid", (Items.get(names[i]) :: any).name, found[names[i]]))
end
