--!strict
-- What somebody has in their pockets and on their back, by who they were: food
-- and odds and ends on a drifter, bandages and rounds on a soldier. The lists are
-- in Kinds. Most of what they name is a sort of thing, not one item: what is new
-- in the game turns up by itself.
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local There = require("../Items/There")

-- How often each is there, against the others: the id of an item, "round" (loose
-- ones for their own gun) or a sort of thing. The sorts are LootRoll's, with
-- "other" split up into "key", "tool", "valuable" and the rest.
export type Weights = { [string]: number }

export type Pockets = {
	many: { number }, -- fewest and most things
	what: Weights,
	cash: { number }, -- Marks' worth of money when there is some, least and most
	haul: { number }?, -- how many things they picked up, if there's a backpack for them
	spoils: Weights?, -- and which
}

type Random = () -> number

local Pockets = {}

local SMALL = 2 -- cells; more doesn't go in a pocket
local LEAST = 5000 -- Marks: even the poorest carry a bandage or a tin
local TRIES = 6 -- for something that fits and isn't there yet

-- Where each sort is put first. Everything else goes in the pockets.
local ON_THE_BACK = { food = true, tool = true, part = true, worn = true, other = true }

local function sortOf(def: Items.Def): string
	local sort: string = LootRoll.sort(def)
	if sort ~= "other" then
		return sort
	end
	return if def.key then "key" else def.goods or "other"
end

local bySort: { [string]: { Items.Def } } = {}
for _, def in Items.list do
	-- Grenades are counted on their own (Kinds), and nobody carries a storage case.
	if def.price > 0 and not def.trophy and not def.grenade and not def.keeps then
		local sort = sortOf(def)
		bySort[sort] = bySort[sort] or {}
		table.insert(bySort[sort], def)
	end
end

-- Something around this price. Cheaper is common, dearer is rare.
function Pockets.byPrice(choices: { Items.Def }, price: number, random: Random): Items.Def?
	local total, weights = 0, {}
	for i, def in choices do
		local ratio = math.max(def.price, 1) / price
		weights[i] = if not There.is(def) then 0 elseif ratio > 1 then ratio ^ -3 else 0.3 + 0.7 * ratio
		total += weights[i]
	end
	local roll = random() * total
	for i, def in choices do
		roll -= weights[i]
		if roll <= 0 and weights[i] > 0 then
			return def
		end
	end
	return choices[#choices]
end

local function pick(weights: Weights, round: Items.Def?, random: Random): string?
	local names: { string }, total = {}, 0
	for name, weight in weights do
		if name ~= "round" or round then
			table.insert(names, name)
			total += weight
		end
	end
	table.sort(names) -- so one seed always gives the same
	local roll = random() * total
	for _, name in names do
		roll -= weights[name]
		if roll <= 0 then
			return name
		end
	end
	return names[#names]
end

local function room(def: Items.Def): number
	return def.size.w * def.size.h
end

local function stow(person: Items.Item, item: Items.Item, sort: string)
	local pack = person.parts and person.parts.backpack
	if pack == nil or not ON_THE_BACK[sort] or Inventory.add(pack, item) then
		local left = if ON_THE_BACK[sort] then item else Inventory.add(person, item)
		if left then
			Inventory.stow(person, left) -- what fits nowhere was never there
		end
	end
end

-- Fills pockets and backpack. `price` is what they can afford for one thing,
-- `round` the ammo of their gun and `worst` the least that is left of something used.
function Pockets.fill(
	person: Items.Item,
	pockets: Pockets,
	price: number,
	round: Items.Def?,
	worst: number,
	random: Random,
	newUid: Inventory.NewUid
)
	price = math.max(price, LEAST)
	local had: { [string]: boolean } = {}
	Inventory.walk(person, function(item)
		had[item.id] = true
		return false
	end)
	local function one(weights: Weights, most: number)
		for _ = 1, TRIES do
			local name = pick(weights, round, random)
			if name == nil then
				return
			end
			local def = if name == "round" then round else Items.get(name)
			if def == nil and bySort[name] then
				local choices = bySort[name]
				if name == "key" then
					choices = {}
					for _, key in bySort.key do
						if LootRoll.fits(key) then
							table.insert(choices, key)
						end
					end
				end
				def = Pockets.byPrice(choices, price, random)
			end
			if def == nil or had[def.id] or room(def) > most then
				continue
			end
			had[def.id] = true
			local item = Inventory.new(def.id, newUid())
			if def.money then
				local worth = pockets.cash[1] + (pockets.cash[2] - pockets.cash[1]) * random() ^ 2
				item.count = math.max(1, math.floor(worth / def.price + 0.5))
			elseif def.stack > 1 then
				item.count = math.ceil(def.stack * (0.1 + 0.4 * random()))
			elseif def.medical and item.uses and item.uses > 1 then
				item.uses = math.ceil(item.uses * (worst + (1 - worst) * random()))
			end
			stow(person, item, sortOf(def))
			return
		end
	end
	local function several(range: { number }, weights: Weights, most: number)
		for _ = 1, range[1] + math.floor(random() * (range[2] - range[1] + 1)) do
			one(weights, most)
		end
	end
	several(pockets.many, pockets.what, SMALL)
	if pockets.haul and pockets.spoils and person.parts and person.parts.backpack then
		several(pockets.haul, pockets.spoils, math.huge)
	end
end

return Pockets
