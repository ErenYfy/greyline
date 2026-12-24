--!strict
-- Things a player has never held show up as "?" until they take a look at one.
-- After that they know every other one of that kind, for good.
local Inventory = require("../Inventory")
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item
export type Known = { [string]: boolean } -- by item id

local Examine = {}

Examine.TIME = 1.2 -- seconds
Examine.XP = 10

local COMMON = 12000 -- Marks; everybody knows cheaper things

local function common(def: Types.Def): boolean
	return def.price < COMMON or def.ammo ~= nil or def.money == true
end

function Examine.unknown(known: Known, item: Item): boolean
	local def = Items.get(item.id)
	return def ~= nil and not common(def) and not known[item.id]
end

-- In the lobby only what came out of a raid can be new; the rest was bought,
-- built or given with a name on it.
function Examine.hidden(known: Known, item: Item, lobby: boolean): boolean
	return (item.found == true or not lobby) and Examine.unknown(known, item)
end

-- Remembers one thing and what is fitted to it. Returns how many were new.
function Examine.learn(known: Known, item: Item): number
	local new = 0
	local function add(one: Item)
		if Examine.unknown(known, one) then
			known[one.id] = true
			new += 1
		end
		for _, part in one.parts or {} do
			add(part)
		end
	end
	add(item)
	return new
end

-- Remembers everything that was bought or given.
function Examine.owned(known: Known, root: Item)
	Inventory.walk(root, function(item)
		if not item.found and Examine.unknown(known, item) then
			known[item.id] = true
		end
		return false
	end)
end

return Examine
