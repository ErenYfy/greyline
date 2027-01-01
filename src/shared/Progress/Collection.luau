--!strict
-- The collection: which kinds of things somebody has found in a raid and brought
-- out alive at least once. The first time gives experience, once for each kind.
-- Features.collection turns all of it off.
local Features = require("../Features")
local Haul = require("../Raid/Haul")
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local There = require("../Items/There")
local Types = require("../Items/Types")

-- Saved with the player, by item id.
export type State = { [string]: boolean }

local Collection = {}

-- A whole pocket of new things is worth about one more kill, not a level.
Collection.XP = {
	common = 20,
	uncommon = 40,
	rare = 80,
	["very rare"] = 160,
} :: { [LootRoll.Rarity]: number }

-- If it lies around in raids, so that everybody can find it.
function Collection.counts(def: Types.Def): boolean
	return def.price > 0 and not def.trophy and not def.money and There.is(def)
end

-- What the first one gives. What only a boss carries counts as the rarest.
function Collection.xp(id: string): number
	local def = Items.get(id)
	if def == nil or def.money or def.price <= 0 then
		return 0
	end
	local rarity: LootRoll.Rarity = if def.trophy then "very rare" else LootRoll.rarity(def)
	return Collection.XP[rarity]
end

-- What is new of what they brought out. It is in the collection from now on.
function Collection.add(state: State, haul: { Haul.Find }): { string }
	local new: { string } = {}
	if Features.collection then
		for _, find in haul do
			if not state[find.id] and Collection.xp(find.id) > 0 then
				state[find.id] = true
				table.insert(new, find.id)
			end
		end
	end
	return new
end

function Collection.kinds(state: State): number
	local count = 0
	for _ in state do
		count += 1
	end
	return count
end

function Collection.worth(new: { string }): number
	local xp = 0
	for _, id in new do
		xp += Collection.xp(id)
	end
	return xp
end

-- How many of these they have, and how many there are to find.
function Collection.of(state: State, list: { Types.Def }): (number, number)
	local have, all = 0, 0
	for _, def in list do
		if Collection.counts(def) then
			all += 1
			have += if state[def.id] then 1 else 0
		end
	end
	return have, all
end

-- What is said of a thing somebody has never brought out.
function Collection.line(state: State, id: string): string?
	local xp = Collection.xp(id)
	if not Features.collection or xp == 0 or state[id] then
		return nil
	end
	return `New: +{xp} experience once it's out`
end

return Collection
