--!strict
-- Prints what lies in a street, how rare it is and what a raid through it is
-- worth. All worth is what the best trader pays.
--   lune run tools/loot [raids] [chest=9 weapon=2 ...]
-- The second part changes how many there are of a container or a loot point.
-- The street and the people are in tests/street.
local process = require("@lune/process")
local harness = require("../tests/harness")
local street = require("../tests/street")
local Items = harness.shared("Items")
local Parts = harness.shared("Gunsmith/Parts")
local LootRoll = harness.shared("Inventory/LootRoll")

local RAIDS = tonumber(process.args[1]) or 500
local CAREFUL = 12 -- places searched by someone who listens more than they search
local FEW = 400 -- raids for one find; what takes longer hardly exists

for i = 2, #process.args do
	local name, count = string.match(process.args[i], "^([%w_]+)=(%d+)$")
	assert(name and (street.kinds[name] or LootRoll.places[name]), `what is {process.args[i]}?`)
	street.station[name] = tonumber(count)
end

local random = street.dice(1)
local cheap, usual = street.price(street.gear.cheap), street.price(street.gear.usual)

local function column(width: number, value: any): string
	local text = if type(value) == "number" then string.format("%.0f", value) else tostring(value)
	return string.rep(" ", width - #text) .. text
end
local function row(name: string, ...: any)
	local line = name .. string.rep(" ", 26 - #name)
	for _, value in { ... } do
		line ..= column(10, value)
	end
	print(line)
end
local function percent(share: number): string
	return string.format("%.1f%%", share * 100)
end

print(`gear to lose: cheap {math.floor(cheap)}, usual {math.floor(usual)} Marks\n`)

row("container", "in street", "mean", "median", "best 10%", "empty", "no room", "seconds")
local names = {}
for name in street.station do
	table.insert(names, name)
end
table.sort(names)
for _, name in names do
	local worth, empty, time, there = {}, 0, 0, 0
	for _ = 1, math.max(1000, RAIDS) do
		local root, total = street.fill(name, random), 0
		local things = street.things(root)
		for _, item in things do
			total += street.worth(item)
		end
		time += street.time(name, root)
		there += #things
		empty += if #things == 0 then 1 else 0
		table.insert(worth, total)
	end
	row(
		name,
		street.station[name],
		street.mean(worth),
		street.at(worth, 0.5),
		street.at(worth, 0.9),
		percent(empty / #worth),
		percent(math.max(0, 1 - there / #worth / street.tries(name))),
		string.format("%.1f", time / #worth)
	)
end

-- Two people shot on the way, for the raids with a fight.
local function bodies(people: number): { { any } }
	local all = {}
	for i = 1, people do
		all[i] = {}
		for _ = 1, 2 do
			local things = street.body("drifter", 0.4, random)
			table.move(things, 1, #things, #all[i] + 1, all[i])
		end
	end
	return all
end

local middle = 0 -- of a careful raid
print()
row(
	"raid",
	"places",
	"minutes",
	"lies there",
	"carried",
	"median",
	"worst 10%",
	"best 10%",
	"kits",
	"great find"
)
local function raids(
	name: string,
	people: number,
	minutes: number,
	most: number?,
	gear: string,
	fight: boolean
)
	local worth, found, best, places, time = {}, {}, {}, {}, {}
	for _ = 1, math.ceil(RAIDS / people) do
		for _, one in
			street.raid(
				street.station,
				random,
				people,
				minutes * 60,
				most,
				street.gear[gear],
				if fight then bodies(people) else nil
			)
		do
			table.insert(worth, one.worth)
			table.insert(found, one.found)
			table.insert(best, one.best)
			table.insert(places, one.searched)
			table.insert(time, one.time / 60)
		end
	end
	local half = street.at(worth, 0.5)
	middle = if middle == 0 then half else middle
	local great = 0
	for _, value in best do
		great += if value > middle then 1 else 0
	end
	row(
		name,
		street.mean(places),
		string.format("%.1f", street.mean(time)),
		street.mean(found),
		street.mean(worth),
		half,
		street.at(worth, 0.1),
		street.at(worth, 0.9),
		string.format("%.2f", half / cheap),
		percent(great / #best)
	)
	return worth
end
local careful = raids("careful, no fight", 1, 60, CAREFUL, "cheap", false)
for _, people in { 1, 4 } do
	for _, minutes in { 10, 20, 30 } do
		raids(
			if people == 1 then `alone, {minutes} min` else `one of {people}, {minutes} min`,
			people,
			minutes,
			nil,
			"cheap",
			false
		)
	end
end
raids("one of 4 and two shot", 4, 20, nil, "cheap", true)
raids("alone and two shot", 1, 20, nil, "cheap", true)
raids("alone and two, usual gear", 1, 20, nil, "usual", true)
print(
	`  "kits": the median as a share of cheap gear. "great find": one thing that alone brings more than a whole careful raid`
)
for _, times in { 2, 3, 5 } do
	local many = 0
	for _, value in careful do
		many += if value > middle * times then 1 else 0
	end
	print(`  careful raids worth more than {times} times the median: {percent(many / #careful)}`)
end

print()
row("body", "mean", "median", "best 10%", "has a key", "seconds")
for _, who in { { "drifter", 0.1 }, { "drifter", 0.4 }, { "drifter", 0.8 }, { "cordon", 0.8 } } :: { any } do
	local worth, seconds, keys = {}, {}, 0
	for _ = 1, 400 do
		local things, time = street.body(who[1], who[2], random)
		local total = 0
		for _, item in things do
			total += street.worth(item)
			keys += if Items.get(item.id).key then 1 else 0
		end
		table.insert(worth, total)
		table.insert(seconds, time)
	end
	row(
		`{who[1]}, danger {who[2]}`,
		street.mean(worth),
		street.at(worth, 0.5),
		street.at(worth, 0.9),
		percent(keys / #worth),
		string.format("%.1f", street.mean(seconds))
	)
end

-- How rare things are.
local many, all = street.expected(street.station)
local part = CAREFUL / street.count(street.station)
-- One colour of a vest or one of thirty rare grips is as good as another: a
-- family is what somebody would call the same find.
local function family(def: any): string
	local heap = LootRoll.heap(def)
	if heap == "part" then
		return `{LootRoll.rarity(def)} {(Parts.get(def.part) or {}).kind}`
	end
	return if #def.slots > 0 then `{heap} {def.price} {def.size.w}x{def.size.h} {def.weight}` else def.id
end
local families: { [string]: number } = {}
type Line = { id: string, street: number, raids: number }
local lines: { Line } = {}
local classes: { [string]: { items: number, finds: number, few: number } } = {}
local heaps: { [string]: { items: number, finds: number, few: number } } = {}
local nowhere = {}
for _, def in Items.list do
	if def.price <= 0 or def.trophy then
		continue
	end
	local here = many[def.id]
	if here == nil then
		table.insert(nowhere, def.id)
		continue
	end
	families[family(def)] = (families[family(def)] or 0) + here
	table.insert(lines, { id = def.id, street = here, raids = 1 / (here * part) })
	for list, key in { [classes] = LootRoll.rarity(def), [heaps] = LootRoll.heap(def) } :: any do
		local one = list[key] or { items = 0, finds = 0, few = 0 }
		list[key] = one
		one.items += 1
		one.finds += here
		one.few += if 1 / (here * part) > FEW then 1 else 0
	end
end
table.sort(lines, function(a: Line, b: Line): boolean
	return if a.raids == b.raids then a.id < b.id else a.raids < b.raids
end)
print(`\n{string.format("%.0f", all)} things in the street. How many careful raids until one turns up:`)
row("rarity", "kinds", "in street", "share", "raids", `over {FEW}`)
for _, class in { "common", "uncommon", "rare", "very rare" } do
	local one = classes[class]
	row(
		class,
		one.items,
		string.format("%.1f", one.finds),
		percent(one.finds / all),
		string.format("%.1f", 1 / (one.finds * part)),
		one.few
	)
end
print()
local sorts = {}
for heap in heaps do
	table.insert(sorts, heap)
end
table.sort(sorts)
for _, heap in sorts do
	local one = heaps[heap]
	row(
		heap,
		one.items,
		string.format("%.1f", one.finds),
		percent(one.finds / all),
		string.format("%.1f", 1 / (one.finds * part)),
		one.few
	)
end
local seldom, count = {}, 0
for name, here in families do
	count += 1
	if 1 / (here * part) > FEW then
		table.insert(seldom, `{name} ({string.format("%.0f", 1 / (here * part))})`)
	end
end
table.sort(seldom)
print(`\n{count} families, over {FEW} raids each: {table.concat(seldom, ", ")}`)
for _, half in { { "commonest", 1, 12 }, { "rarest", #lines - 24, #lines } } :: { any } do
	print()
	row(half[1], "in street", "raids", "price")
	for i = half[2], half[3] do
		local line = lines[i]
		row(
			line.id,
			string.format("%.4f", line.street),
			string.format("%.1f", line.raids),
			Items.get(line.id).price
		)
	end
end
print()
row("keys", "in street", "raids", "price")
for _, line in lines do
	if Items.get(line.id).key then
		row(
			line.id,
			string.format("%.4f", line.street),
			string.format("%.1f", line.raids),
			Items.get(line.id).price
		)
	end
end
print(`\nnever in this street: {table.concat(nowhere, ", ")}`)
