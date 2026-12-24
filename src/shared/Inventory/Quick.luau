--!strict
-- The keys 4 to 9: which kind of item each one uses. A key remembers the kind,
-- not the one item, so it goes on working with the next bandage you find.
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item
export type Keys = { [string]: string } -- "4" to "9" to an item id

local Quick = {}

Quick.KEYS = { "4", "5", "6", "7", "8", "9" }

function Quick.can(id: string): boolean
	local def = Items.get(id)
	return def ~= nil and (def.medical ~= nil or def.food ~= nil or def.grenade ~= nil)
end

-- Puts a kind on a key, or takes it off the key it's already on.
function Quick.set(keys: Keys, key: string, id: string)
	local same = keys[key] == id
	for other, there in keys do
		if there == id then
			keys[other] = nil
		end
	end
	keys[key] = if same then nil else id
end

function Quick.keyOf(keys: Keys, id: string): string?
	for key, there in keys do
		if there == id then
			return key
		end
	end
	return nil
end

-- The one to use: the most used up first. Only what is at hand counts, in
-- the pockets and the rig; a backpack takes the inventory screen.
function Quick.find(person: Item, id: string): Item?
	local best: Item? = nil
	for _, holder in { person, (person.parts and person.parts.rig) :: any } do
		for _, grid in holder.grids or {} do
			for _, placed in grid :: { Types.Placed } do
				local item = placed.item
				if item.id == id and (best == nil or (item.uses or math.huge) < (best.uses or math.huge)) then
					best = item
				end
			end
		end
	end
	return best
end

return Quick
