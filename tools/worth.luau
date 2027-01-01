--!strict
-- Is it worth the risk? Whole raids through the town as it really stands, by day
-- and at night, alone and as three:
--   lune run tools/worth <ways.json> [raids] [out.json] [seed]
-- ways.json comes from greyline-pack, loot-test/tools/ways.py. What it guesses is
-- in tests/worth. The file at the end is for a picture of the map.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local harness = require("../tests/harness")
local street = require("../tests/street")
local worth = require("../tests/worth")
local Items = harness.shared("Items")
local Here = harness.shared("Map/Here")
local Hideout = harness.shared("Hideout/Rooms")

local town: worth.Town = serde.decode("json", fs.readFile(assert(process.args[1], "which ways.json?")))
local RAIDS = tonumber(process.args[2]) or 300
Here.set(function(name)
	return if name == "Places" then "station_street,miners_flats,station" else nil
end)

local random = street.dice(tonumber(process.args[4]) or 3)
local stock, mean, seconds = worth.stock(town, random)
local cheap, usual = street.price(street.gear.cheap), street.price(street.gear.usual)

local function column(width: number, value: any): string
	local text = if type(value) == "number" then string.format("%.0f", value) else tostring(value)
	return string.rep(" ", math.max(1, width - #text)) .. text
end
local function row(name: string, ...: any)
	local line = name .. string.rep(" ", math.max(1, 30 - #name))
	for _, value in { ... } do
		line ..= column(10, value)
	end
	print(line)
end
local function percent(share: number): string
	return string.format("%.0f%%", share * 100)
end

print(
	`gear to lose: cheap {math.floor(cheap)}, usual {math.floor(usual)} Marks; room for finds: {worth.room(
		street.gear.cheap
	)} and {worth.room(street.gear.usual)} cells`
)

local WAYS: { { name: string, way: worth.Way } } = {
	{ name = "in and out, 12 places", way = { minutes = 12, knows = 0.3, most = 12 } },
	{ name = "new, takes what is near", way = { minutes = 20, knows = 0.1 } },
	{ name = "knows the town", way = { minutes = 20, knows = 1 } },
	{ name = "stays to the end", way = { minutes = 31, knows = 0.8 } },
}
local visits, raids = table.create(#town.spots, 0), 0
-- Where somebody who knows the town goes when it is all still there, in ten minutes.
local first = table.create(#town.spots, 0)
for _ = 1, RAIDS * 2 do
	worth.raid(
		town,
		stock,
		mean,
		seconds,
		random,
		1,
		1,
		false,
		{ minutes = 10, knows = 1 },
		street.gear.cheap,
		first
	)
end
local byStart: { [string]: { number } } = {}
local carried: { [string]: number } = {}
local seen: { [string]: number }, trips = {}, 0 -- of the one we follow: what they had in hand and came out with
local outs, people, all = {}, 0, 0
row(
	"\nalone / three, day / night",
	"out",
	"carries",
	"half",
	"best 10%",
	"must live",
	"gain cheap",
	"gain usual",
	"killed",
	"places",
	"minutes"
)
for _, night in { false, true } do
	for _, many in { 1, 3 } do
		print(
			`{if many == 1 then "alone, 8 groups" else "three, 5 groups"}, {if night then "night" else "day"}`
		)
		for _, entry in WAYS do
			local bags, lived, count, killed, searched, time = {}, 0, 0, 0, 0, 0
			for _ = 1, RAIDS do
				local list = worth.raid(
					town,
					stock,
					mean,
					seconds,
					random,
					if many == 1 then 8 else 5,
					many,
					night,
					-- The others are of all sorts.
					function(i)
						return if i == 1 then entry.way else WAYS[1 + math.floor(random() * #WAYS)].way
					end,
					street.gear.cheap,
					visits
				)
				raids += 1
				for i, group in list do
					byStart[group.start] = byStart[group.start] or {}
					table.insert(byStart[group.start], if group.out then group.worth else 0)
					all += 1
					people += many
					local id = group.out or group.why or "?"
					outs[id] = (outs[id] or 0) + 1
					for _, find in group.taken do
						carried[find.id] = (carried[find.id] or 0) + find.count
					end
					if i == 1 then
						count += 1
						trips += many
						for _, find in if group.out then group.finds else {} do
							seen[find.id] = (seen[find.id] or 0) + find.count
						end
						killed += group.killed
						searched += group.searched
						if group.out then
							lived += 1
							time += group.time
							table.insert(bags, group.worth)
						end
					end
				end
			end
			local share, bag = lived / count, street.mean(bags)
			row(
				`  {entry.name}`,
				percent(share),
				bag,
				street.at(bags, 0.5),
				street.at(bags, 0.9),
				percent(cheap / (cheap + bag)),
				share * bag - (1 - share) * cheap,
				share * bag - (1 - share) * usual,
				string.format("%.1f", killed / count),
				searched / count,
				time / math.max(1, lived) / 60
			)
		end
	end
end
local ends = {}
for id, count in outs do
	table.insert(ends, `{id} {percent(count / all)}`)
end
table.sort(ends)
print(`\nhow it ends: {table.concat(ends, ", ")}`)
print("\nwhere they start: what they bring home on average, the dead with nothing")
for _, start in town.starts do
	row(start.id, street.mean(byStart[start.id]))
end

-- By house: how rich, how long, how often somebody comes.
type House = {
	spots: number,
	worth: number,
	seconds: number,
	visits: number,
	best: number,
	x: number,
	z: number,
}
local houses: { [string]: House } = {}
for i, spot in town.spots do
	local name = string.match(spot.room, "^[^,]+") :: string
	local house = houses[name]
		or { spots = 0, worth = 0, seconds = 0, visits = 0, early = 0, best = 0, x = 0, z = 0 }
	houses[name] = house
	house.spots += 1
	house.worth += mean[i]
	house.seconds += seconds[i] + 4
	house.visits += visits[i] / raids
	house.early += first[i] / RAIDS / 2
	house.best = math.max(house.best, mean[i])
end
local order = {}
for name in houses do
	table.insert(order, name)
end
table.sort(order, function(a: string, b: string): boolean
	return houses[a].worth > houses[b].worth
end)
print("")
row("house", "places", "worth", "a minute", "searched", "first go", "best place")
for _, name in order do
	local h = houses[name]
	row(
		name,
		h.spots,
		h.worth,
		h.worth / h.seconds * 60,
		percent(h.visits / h.spots),
		percent(h.early / h.spots),
		h.best
	)
end

-- Rare things and what the hideout asks for.
local many: { [string]: number } = {}
for i in town.spots do
	for _, lot in stock[i] do
		for _, find in lot.finds do
			many[find.id] = (many[find.id] or 0) + find.count / #stock[i]
		end
	end
end
local asked: { [string]: number }, early: { [string]: number } = {}, {}
for _, room in Hideout.list do
	for level, step in room.steps do
		for _, need in step.goods do
			asked[need.id] = (asked[need.id] or 0) + need.count
			early[need.id] = (early[need.id] or 0) + (if level == 1 then need.count else 0)
		end
	end
end
-- Where they come from.
local from: { [string]: { [string]: number } } = {}
for i, spot in town.spots do
	for _, lot in stock[i] do
		for _, find in lot.finds do
			from[find.id] = from[find.id] or {}
			from[find.id][spot.kind] = (from[find.id][spot.kind] or 0) + find.count / #stock[i]
		end
	end
end
local function where(id: string): string
	local kinds = {}
	for kind in from[id] or {} do
		table.insert(kinds, kind)
	end
	table.sort(kinds, function(a: string, b: string): boolean
		return from[id][a] > from[id][b]
	end)
	local words = {}
	for i = 1, math.min(4, #kinds) do
		words[i] = `{kinds[i]} {string.format("%.2f", from[id][kinds[i]])}`
	end
	return table.concat(words, ", ")
end
local goods = {}
for id in asked do
	table.insert(goods, id)
end
table.sort(goods, function(a: string, b: string): boolean
	return (many[a] or 0) / asked[a] < (many[b] or 0) / asked[b]
end)
print(
	"\nwhat the hideout asks for: in the town each raid, found a raid by one who may die, asked in all, for the first levels, raids for those"
)
for _, id in goods do
	local out = (seen[id] or 0) / trips
	print(
		string.format(
			"%-20s %7.2f %7.3f %5d %5d %7.0f  %6d  %s",
			id,
			many[id] or 0,
			out,
			asked[id],
			early[id],
			early[id] / math.max(out, 1e-6),
			Items.get(id).price,
			where(id)
		)
	)
end
local dear = {}
for id, count in many do
	if Items.get(id).price >= 60000 then
		table.insert(dear, id)
	end
end
table.sort(dear, function(a: string, b: string): boolean
	return many[a] > many[b]
end)
print("\ndear things (60,000 and more), how many lie in the town each raid")
local sum = 0
for i, id in dear do
	sum += many[id]
	if i <= 25 then
		print(
			string.format(
				"%-28s %6.3f  1 in %5.0f raids %8d  %s",
				id,
				many[id],
				1 / many[id],
				Items.get(id).price,
				where(id)
			)
		)
	end
end
print(`all of them: {string.format("%.2f", sum)} a raid`)
if process.args[3] then
	local list = {}
	for i, spot in town.spots do
		table.insert(list, {
			at = spot.at,
			kind = spot.kind,
			room = spot.room,
			worth = mean[i],
			seconds = seconds[i],
			visits = visits[i] / raids,
		})
	end
	fs.writeFile(
		process.args[3],
		serde.encode("json", { spots = list, starts = town.starts, ends = town.ends, foes = town.foes })
	)
end
