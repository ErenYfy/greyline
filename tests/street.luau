--!strict
-- Searches a whole street without the game itself: fills its furniture with the
-- real loot and sends people through it, with the real search times. How fast
-- they are and how much they carry is a guess.
-- tools/loot.luau prints it, tests/loot.spec.luau keeps it in bounds.
local harness = require("./harness")
local AiKit = harness.shared("Ai/Kit")
local Containers = harness.shared("Map/Containers")
local Furniture = harness.shared("Map/Furniture")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Kinds = harness.shared("Ai/Kinds")
local LootRoll = harness.shared("Inventory/LootRoll")
local Roots = harness.shared("Inventory/Roots")
local Search = harness.shared("Inventory/Search")
local Traders = harness.shared("Traders")

local street = {}

export type Kind = { root: string, loot: { string }, ready: number? }

-- Furniture whose models are still being made. What Map/Furniture says comes first.
local coming: { [string]: Kind } = {
	gunbox = { root = "@gunbox", loot = { "gunbox" } },
	ammobox = { root = "@ammobox", loot = { "ammobox" } },
	medbox = { root = "@medbox", loot = { "medbox" } },
	medbag = { root = "@medbag", loot = { "medbox" } },
	toolbox = { root = "@toolbox", loot = { "toolbox" } },
	toolchest = { root = "@toolchest", loot = { "toolbox", "toolbox", "toolbox" } },
	desk = { root = "@desk", loot = { "drawer", "office" } },
	nightstand = { root = "@nightstand", loot = { "bedside" } },
	register = { root = "@register", loot = { "till" } },
	bin = { root = "@bin", loot = { "bin" } },
	safe = { root = "@safe", loot = { "safe", "safe" } },
	jacket = { root = "@jacket", loot = { "jacket", "jacket", "jacket" } },
	stash = { root = "@stash_ground", loot = { "stash" } },
}

-- Every kind there is, with those that are coming.
street.kinds = table.clone(coming) :: { [string]: Kind }
for name, kind in Furniture do
	street.kinds[name] = kind
end

-- Station Street: what stands there now, and a guess for what will.
street.station = {
	cupboard = 1,
	linen = 1,
	dresser = 2,
	chest = 7,
	longbox = 5,
	larder = 1,
	stove = 1,
	cabinet = 1,
	suitcase = 8,
	gunbox = 2,
	ammobox = 2,
	medbox = 1,
	medbag = 1,
	toolbox = 3,
	toolchest = 1,
	desk = 1,
	nightstand = 4,
	register = 1,
	bin = 6,
	safe = 1,
	jacket = 5,
	stash = 2,
} :: { [string]: number }

local LOOSE = { w = 8, h = 8 } -- what lies on the ground has any size

-- A list may have loot points in it too, by their sort of place ("weapon").
local function placesOf(name: string): { string }
	local kind = street.kinds[name]
	return if kind then kind.loot else { name }
end

street.WALK = 8 -- seconds from one to the next
local OPEN = 1.2
local LEAF = 0.6 -- each further door or drawer
local LOCKED = { safe = 0.2 } :: { [string]: number } -- how often somebody has the key
local HEAVIEST = 28 -- kg of finds
local KEPT = 14 -- cells taken by magazines, rounds and bandages

-- What somebody wears who doesn't want to lose much, and what most wear.
street.gear = {
	cheap = {
		ar556_sentry = 1,
		mag_ar556_30 = 4,
		ammo_556_fmj = 120,
		vest_soft = 1,
		helmet_steelpot = 1,
		rig_grimwald_t56 = 1,
		daypack = 1,
		bandage = 2,
	},
	usual = {
		kx556_vigil = 1,
		optic_holo_mini = 1,
		mag_ar_30p = 5,
		ammo_556_fmj = 120,
		ammo_556_ap = 60,
		armor_gatekeeper = 1,
		helmet_calder_railback = 1,
		rig_recce = 1,
		pack_patrol = 1,
		medkit_pocket = 1,
		bandage_elastic = 2,
		tourniquet = 1,
	},
} :: { [string]: { [string]: number } }

local made = 0
local function uid(): string
	made += 1
	return `s{made}`
end
street.uid = uid

-- Small enough steps that numbers stay exact: the usual ones with bigger factors
-- lose digits here and soon go round in circles.
function street.dice(seed: number): () -> number
	local state = (seed * 7919 + 17) % 2147483646 + 1
	local function roll(): number
		state = state * 16807 % 2147483647
		return (state - 1) / 2147483646
	end
	for _ = 1, 4 do
		roll()
	end
	return roll
end

-- What the best trader gives for it, with everything in it.
function street.worth(item: any): number
	if item.id == "marks" then
		return item.count
	end
	local most = 0
	for _, trader in Traders.list do
		most = math.max(most, Traders.worth(trader, item) or 0)
	end
	return most
end

function street.price(gear: { [string]: number }): number
	local total = 0
	for id, count in gear do
		total += Traders.value(Traders.make(id, uid)) * count
	end
	return total
end

function street.fill(name: string, random: () -> number): any
	local kind = street.kinds[name]
	if kind == nil then
		local item = LootRoll.at(name, uid, random)
		if item and item.id == "@crate" then
			return item
		end
		return { id = "@ground", uid = uid(), grids = { if item then { { item = item } } else {} } }
	end
	return LootRoll.furniture(kind.root, kind.loot, uid, random)
end

function street.things(root: any): { any }
	local list = {}
	for _, grid in root.grids do
		for _, placed in grid do
			table.insert(list, placed.item)
		end
	end
	return list
end

-- Seconds until everything in it is found.
function street.time(name: string, root: any): number
	local kind = street.kinds[name]
	if kind == nil and root.id == "@ground" then
		return 0 -- it's there to see
	end
	local time = ((kind or {}).ready or OPEN) + Containers.LOOK + (#root.grids - 1) * (LEAF + Containers.LOOK)
	for _, item in street.things(root) do
		time += Search.time(item)
	end
	return time
end

local function cells(item: any): number
	local def = Items.get(item.id)
	return def.size.w * def.size.h
end

local function room(gear: { [string]: number }): number
	local total = 4 - KEPT -- the pockets
	for id in gear do
		local def = Items.get(id)
		for _, grid in def.grids or {} do
			total += grid.w * grid.h
		end
	end
	return total
end

-- The best of what was found, as much as they can carry: one gun over the
-- shoulder, the rest in the bags.
function street.pack(finds: { any }, gear: { [string]: number }): ({ any }, number)
	local ranked, worth = table.clone(finds), {}
	for _, item in finds do
		worth[item] = street.worth(item)
	end
	table.sort(ranked, function(a: any, b: any): boolean
		local x, y = worth[a] / cells(a), worth[b] / cells(b)
		return if x == y then a.uid < b.uid else x > y
	end)
	local slung: any = nil
	for _, item in finds do
		if Items.get(item.id).gun and (slung == nil or worth[item] > worth[slung]) then
			slung = item
		end
	end
	local taken, total = {}, 0
	local free, kilos = room(gear), 0
	for _, item in ranked do
		local needs = if item == slung then 0 else cells(item)
		local weight = Inventory.weight(item)
		if needs <= free and kilos + weight <= HEAVIEST then
			free, kilos, total = free - needs, kilos + weight, total + worth[item]
			table.insert(taken, item)
		end
	end
	return taken, total
end

export type Raid = {
	searched: number,
	time: number,
	finds: { any },
	taken: { any },
	found: number, -- worth of everything they found
	worth: number, -- of what they carry out
	best: number, -- the dearest single thing of it
}

-- People share a street: each goes to the next place nobody has been to, until
-- the time is up, everything is empty, or they've searched `most`.
function street.raid(
	list: { [string]: number },
	random: () -> number,
	people: number,
	seconds: number,
	most: number?,
	gear: { [string]: number }?,
	bodies: { any }? -- what each of them took from people they shot
): { Raid }
	local left, names = {}, {}
	for name in list do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		for _ = 1, list[name] do
			if random() < (LOCKED[name] or 1) then
				table.insert(left, name)
			end
		end
	end
	local raids: { Raid } = {}
	for i = 1, people do
		raids[i] = { searched = 0, time = 0, finds = {}, taken = {}, found = 0, worth = 0, best = 0 }
	end
	while #left > 0 do
		local next: Raid? = nil
		for _, one in raids do
			if one.time < seconds and one.searched < (most or math.huge) then
				next = if next == nil or one.time < next.time then one else next
			end
		end
		if next == nil then
			break
		end
		local name = table.remove(left, 1 + math.floor(random() * #left)) :: string
		local root = street.fill(name, random)
		next.searched += 1
		next.time += street.WALK + street.time(name, root)
		table.move(street.things(root), 1, #street.things(root), #next.finds + 1, next.finds)
	end
	for i, one in raids do
		local more = (bodies or {})[i] or {}
		table.move(more, 1, #more, #one.finds + 1, one.finds)
		one.taken, one.worth = street.pack(one.finds, gear or street.gear.cheap)
		for _, item in one.finds do
			one.found += street.worth(item)
		end
		for _, item in one.taken do
			one.best = math.max(one.best, street.worth(item))
		end
	end
	return raids
end

-- How many things are looked for in one of these on average.
function street.tries(name: string): number
	local total = 0
	for _, id in placesOf(name) do
		local place = LootRoll.places[id]
		local rolls = place.rolls or { 1, 1 }
		total += (1 - place.empty) * (rolls[1] + rolls[2]) / 2
	end
	return total
end

-- How many of each thing there are in the whole street on average, by id, before
-- anybody takes something. Worked out, not counted: dice are no good for things
-- that turn up once in a thousand raids. Second, how many things in all.
function street.expected(list: { [string]: number }): ({ [string]: number }, number)
	local many: { [string]: number }, all = {}, 0
	for name, count in list do
		local kind = street.kinds[name]
		all += count * street.tries(name)
		for grid, id in placesOf(name) do
			local place = LootRoll.places[id]
			local rolls = place.rolls or { 1, 1 }
			local tries = count * (1 - place.empty) * (rolls[1] + rolls[2]) / 2
			local room = if kind
				then Roots[kind.root].grids[grid]
				elseif place.rolls then Roots["@crate"].grids[1]
				else LOOSE
			for item, chance in LootRoll.chances(place, room) do
				many[item] = (many[item] or 0) + tries * chance
			end
		end
	end
	return many, all
end

-- What someone has on them who was shot, and how long it takes to find it all.
function street.body(kind: string, danger: number, random: () -> number): ({ any }, number)
	local person = AiKit.make(Kinds.get(kind), danger, random, uid)
	local list, time = {}, OPEN
	local function empty(holder: any)
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				table.insert(list, placed.item)
				time += Search.time(placed.item)
			end
			table.clear(grid)
		end
	end
	empty(person)
	for _, worn in person.parts do
		empty(worn)
		table.insert(list, worn)
		time += Search.time(worn, true)
	end
	return list, time
end

function street.mean(values: { number }): number
	local total = 0
	for _, value in values do
		total += value
	end
	return total / math.max(1, #values)
end

function street.count(list: { [string]: number }): number
	local total = 0
	for _, count in list do
		total += count
	end
	return total
end

-- The value that this share of them stays under.
function street.at(values: { number }, share: number): number
	local sorted = table.clone(values)
	table.sort(sorted)
	return sorted[math.clamp(math.ceil(#sorted * share), 1, #sorted)]
end

return street
