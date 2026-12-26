--!strict
-- Decides what lies where. There is no list to keep up to date: every item with
-- a price can be found. The place decides which sort of thing (a medical shelf
-- has medicine), the price decides how rare it is.
local GunLoad = require("./GunLoad")
local Gunsmith = require("../Gunsmith")
local Guns = require("../Guns")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Roots = require("./Roots")
local Types = require("../Items/Types")

type Item = Types.Item
export type Sort =
	"gun"
	| "magazine"
	| "part"
	| "ammo"
	| "armor"
	| "worn"
	| "bag"
	| "medical"
	| "food"
	| "money"
	| "other"

export type Place = {
	empty: number, -- chance that there's nothing
	rolls: { number }?, -- containers: fewest and most things inside
	rarity: number, -- 1 is normal; lower finds dear things more often
	sorts: { [Sort]: number },
	also: { [string]: number }?, -- single things that belong there, by id
}

local LootRoll = {}

local CLOTHES: { [string]: number } = {
	hat_watchcap = 1.6,
	hat_bandana = 1.4,
	hat_ballcap = 1.2,
	hat_shemagh_wrap = 0.8,
	hat_beret = 0.8,
	hat_patrol = 0.8,
	hat_boonie = 0.6,
	hat_ushanka = 0.5,
	face_hollowmere_neoprene = 0.8,
	face_hollowmere_shemagh = 0.8,
	face_hollowmere_bala = 0.6,
	eyes_ostrin_roamer = 0.5,
}

local LUGGAGE = table.clone(CLOTHES)
LUGGAGE.brass_lighter = 1
LUGGAGE.silver_coin = 0.6
LUGGAGE.tea_tin = 0.6
LUGGAGE.old_watch = 0.4
LUGGAGE.pocket_compass = 0.3
LUGGAGE.gold_chain = 0.3

-- LootPoint's `Kind` attribute.
local places: { [string]: Place } = {
	shelf = {
		empty = 0.45,
		rarity = 1,
		sorts = { food = 5, other = 5, ammo = 2, medical = 1, magazine = 1, money = 1 },
	},
	kitchen = { empty = 0.35, rarity = 1, sorts = { food = 10, other = 2 } },
	medical = { empty = 0.35, rarity = 0.9, sorts = { medical = 10, other = 1 } },
	tools = { empty = 0.4, rarity = 1, sorts = { other = 9, ammo = 1, part = 1 } },
	clothes = { empty = 0.4, rarity = 1, sorts = { worn = 8, bag = 3, armor = 1, money = 2 } },
	weapon = {
		empty = 0.3,
		rarity = 0.8,
		sorts = { ammo = 5, magazine = 4, part = 4, gun = 2, armor = 1, bag = 1 },
	},
	crate = {
		empty = 0.15,
		rolls = { 1, 4 },
		rarity = 0.95,
		sorts = {
			other = 5,
			ammo = 4,
			food = 3,
			magazine = 2,
			medical = 2,
			worn = 1,
			money = 1,
			part = 1,
			gun = 0.4,
		},
	},
	medbox = { empty = 0.1, rolls = { 1, 3 }, rarity = 0.85, sorts = { medical = 1 } },
	gunbox = {
		empty = 0.05,
		rolls = { 2, 4 },
		rarity = 0.7,
		sorts = { ammo = 5, magazine = 5, part = 6, gun = 3, armor = 2 },
	},
	-- The crate from the plane (Raid/Supply).
	supply = {
		empty = 0,
		rolls = { 4, 7 },
		rarity = 0.7,
		sorts = { ammo = 5, magazine = 2, part = 3, gun = 3, armor = 3, bag = 1, medical = 4, other = 3 },
	},
	-- Behind the doors of a kitchen cupboard, and in its drawers.
	pantry = {
		empty = 0.1,
		rolls = { 1, 3 },
		rarity = 0.9,
		sorts = { food = 10 },
		also = { tea_tin = 1.6, lamp_fuel = 0.4 },
	},
	drawer = {
		empty = 0.35,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 3, ammo = 0.8 },
		also = {
			brass_lighter = 2.4,
			duct_tape = 1.6,
			cable_ties = 1.2,
			fuse_ceramic = 1.2,
			bandage = 1.2,
			pliers = 1,
			silver_coin = 0.6,
			multitool = 0.5,
			old_watch = 0.3,
			gold_chain = 0.15,
		},
	},
	-- Among folded clothes.
	linen = {
		empty = 0.3,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 1.5 },
		also = CLOTHES,
	},
	tools_chest = {
		empty = 0.12,
		rolls = { 1, 4 },
		rarity = 0.95,
		sorts = { ammo = 3, magazine = 1, medical = 1.5, part = 0.8, food = 1 },
		also = {
			duct_tape = 1.6,
			pliers = 1.4,
			bolts_box = 1.4,
			wrench_adjust = 1.2,
			cable_ties = 1,
			copper_wire = 1,
			spark_plugs = 1,
			lamp_fuel = 0.6,
			pressure_gauge = 0.5,
			soldering_iron = 0.4,
			multitool = 0.4,
		},
	},
	-- A long chest has room for a gun or a bag.
	trunk = {
		empty = 0.12,
		rolls = { 2, 4 },
		rarity = 0.85,
		sorts = {
			ammo = 4,
			magazine = 3,
			part = 2,
			gun = 0.8,
			armor = 0.8,
			bag = 1.2,
			medical = 1.5,
			worn = 1,
		},
		also = { duct_tape = 1, lamp_fuel = 0.8, fuel_canister = 0.4 },
	},
	parlour = {
		empty = 0.4,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 2, food = 1.5 },
		also = {
			tea_tin = 2.2,
			brass_lighter = 1.2,
			silver_coin = 0.8,
			old_watch = 0.4,
			pocket_compass = 0.3,
			field_camera = 0.3,
			gold_chain = 0.2,
			painkillers = 0.6,
		},
	},
	oven = {
		empty = 0.6,
		rolls = { 1, 1 },
		rarity = 1,
		sorts = {},
		also = { ration_can = 2, stew_can = 2, coffee_can = 1, tea_tin = 1 },
	},
	-- What somebody took along who had to leave.
	luggage = {
		empty = 0.35,
		rolls = { 1, 2 },
		rarity = 1,
		sorts = { money = 3, food = 1.5, medical = 1.2 },
		also = LUGGAGE,
	},
	safe = {
		empty = 0.2,
		rolls = { 1, 3 },
		rarity = 0.55,
		sorts = { other = 8, money = 6, magazine = 1, ammo = 1 },
	},
}
LootRoll.places = places

-- How fast things get rare as they cost more.
local STEEPNESS = 0.75

function LootRoll.sort(def: Types.Def): Sort
	if def.gun then
		return "gun"
	elseif def.magazine then
		return "magazine"
	elseif def.part then
		return "part"
	elseif def.ammo or def.pack then
		return "ammo"
	elseif def.medical then
		return "medical"
	elseif def.food then
		return "food"
	elseif def.money then
		return "money"
	elseif def.armor then
		return "armor"
	elseif def.grids then
		return "bag"
	elseif #def.slots > 0 then
		return "worn"
	end
	return "other"
end

local bySort: { [Sort]: { Types.Def } }? = nil

local function sorted(): { [Sort]: { Types.Def } }
	if bySort then
		return bySort
	end
	local made: { [Sort]: { Types.Def } } = {}
	for _, def in Items.list do
		if def.price > 0 and not def.trophy then
			-- Storage cases lie among tools and valuables, not with the backpacks.
			local sort: Sort = if def.keeps then "other" else LootRoll.sort(def)
			made[sort] = made[sort] or {}
			table.insert(made[sort], def)
		end
	end
	bySort = made
	return made
end

export type Random = () -> number -- 0 up to 1

local function pick<T>(choices: { T }, weight: (T) -> number, random: Random): T?
	local total = 0
	for _, choice in choices do
		total += weight(choice)
	end
	local left = random() * total
	for _, choice in choices do
		left -= weight(choice)
		if left < 0 then
			return choice
		end
	end
	return choices[#choices]
end

local function between(low: number, high: number, random: Random): number
	return math.min(high, low + math.floor(random() * (high - low + 1)))
end

-- The commonest round that fits, so a found gun is never a surprise full of
-- the best ammo.
function LootRoll.roundFor(caliber: string): Types.Def?
	local cheapest: Types.Def? = nil
	for _, def in Items.list do
		if def.ammo and def.ammo.caliber == caliber and (cheapest == nil or def.price < cheapest.price) then
			cheapest = def
		end
	end
	return cheapest
end

-- The cheapest magazine of the size a gun comes with.
function LootRoll.magazineFor(gunId: string): Types.Def?
	local gun = Guns.get(gunId)
	local best: Types.Def? = nil
	for _, def in Items.list do
		local mag = def.magazine
		if gun and mag and mag.size == gun.magSize and table.find(mag.fits, gunId) then
			if best == nil or def.price < best.price then
				best = def
			end
		end
	end
	return best
end

local function fillMagazine(item: Item, def: Types.Def, random: Random)
	local magazine = def.magazine :: { caliber: string, size: number, fits: { string } }
	local round = LootRoll.roundFor(magazine.caliber)
	if round then
		item.rounds = table.create(between(0, magazine.size, random), round.id)
	end
end

-- One found item of this sort.
function LootRoll.make(def: Types.Def, newUid: Inventory.NewUid, random: Random): Item
	local item = Inventory.new(def.id, newUid())
	item.found = true
	if def.ammo then
		item.count = between(math.ceil(def.stack / 6), math.ceil(def.stack / 2), random)
	elseif def.money then
		-- Mostly pocket money, now and then a thick roll.
		item.count = math.ceil(100 * between(2, 2 + math.floor(78 * random() ^ 2), random) / def.price)
	elseif def.magazine then
		fillMagazine(item, def, random)
	elseif def.gun then
		item.durability = math.ceil(100 * (0.4 + 0.6 * random()))
		Gunsmith.factory(item, newUid)
		local other = LootRoll.magazineFor(def.id)
		local round = if def.holds then LootRoll.roundFor(def.holds.caliber) else nil
		if round then
			GunLoad.fill(item, round.id, random())
		elseif other then
			local mag = Inventory.new(other.id, newUid())
			fillMagazine(mag, other, random)
			local parts: { [string]: Item } = item.parts or {}
			parts.magazine = mag
			item.parts = parts
		end
		Inventory.walk(item, function(part)
			part.found = true
			return false
		end)
	end
	if def.armor then
		item.durability = math.ceil(def.armor.durability * (0.45 + 0.55 * random()))
	end
	return item
end

function LootRoll.one(place: Place, newUid: Inventory.NewUid, random: Random): Item?
	local there = sorted()
	local sorts: { Sort } = {}
	for sort in place.sorts do
		if there[sort] then
			table.insert(sorts, sort)
		end
	end
	table.sort(sorts) -- so one seed always gives the same loot
	local also: { [string]: number } = place.also or {}
	local names: { string } = {}
	for id in also do
		table.insert(names, id)
	end
	table.sort(names)
	local all: { string } = table.clone(sorts) :: any
	table.move(names, 1, #names, #all + 1, all)
	local sort = pick(all, function(s: string)
		return place.sorts[s :: Sort] or also[s]
	end, random) :: any
	if sort == nil then
		return nil
	end
	local single = if also[sort] then Items.get(sort) else nil
	if single then
		return LootRoll.make(single, newUid, random)
	end
	local def = pick(there[sort], function(d: Types.Def)
		return d.price ^ -(STEEPNESS * place.rarity)
	end, random)
	return if def then LootRoll.make(def, newUid, random) else nil
end

-- What is at a loot point this raid: a loose item, a container with things in
-- it, or nothing.
function LootRoll.at(kind: string, newUid: Inventory.NewUid, random: Random): Item?
	local place = places[kind] or places.shelf
	local rolls = place.rolls
	if rolls == nil then
		return if random() < place.empty then nil else LootRoll.one(place, newUid, random)
	end
	-- An empty container is still there to be searched.
	local crate = Inventory.new("@crate", newUid())
	if random() >= place.empty then
		for _ = 1, between(rolls[1], rolls[2], random) do
			local item = LootRoll.one(place, newUid, random)
			if item then
				Inventory.add(crate, item) -- what doesn't fit was never there
			end
		end
	end
	return crate
end

-- Puts an item into one grid, somewhere it fits.
local function strew(root: Item, grid: number, item: Item, random: Random)
	local shape = Roots[root.id].grids[grid]
	local from = math.floor(random() * shape.w * shape.h)
	for i = 0, shape.w * shape.h - 1 do
		local cell = (from + i) % (shape.w * shape.h)
		local target =
			{ holder = root.uid, grid = grid, x = cell % shape.w, y = cell // shape.w, turned = false }
		if Inventory.put(root, item, target) == nil then
			return
		end
	end
end

-- Furniture with several spaces, each with its own sort of things.
function LootRoll.furniture(id: string, kinds: { string }, newUid: Inventory.NewUid, random: Random): Item
	local root = Inventory.new(id, newUid())
	for grid, kind in kinds do
		local place = places[kind]
		local rolls = place.rolls or { 1, 1 }
		if random() >= place.empty then
			for _ = 1, between(rolls[1], rolls[2], random) do
				local item = LootRoll.one(place, newUid, random)
				if item then
					strew(root, grid, item, random)
				end
			end
		end
	end
	return root
end

return LootRoll
