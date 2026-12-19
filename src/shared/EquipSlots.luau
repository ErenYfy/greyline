--!strict
-- The player's equipment slots and the rules for what goes in each. Pure
-- module (runs under Lune): used by the server inventory, profile migration,
-- the raid death drop and the tests.
--
-- Two primary slots, genre-standard: "primary" is the long gun drawn on key 1,
-- "primary2" is the one slung on the back (key 2); the sidearm sits in
-- "holster" (key 3). Both primary slots take exactly the same items, and a
-- weapon can be swapped straight from one to the other.

local Types = require("./Types")

type EquipSlot = Types.EquipSlot
type ItemDef = Types.ItemDef
type ItemInstance = Types.ItemInstance

local EquipSlots = {}

-- Every equipment slot, in the order the server walks them (carried items,
-- death drops, lookups).
EquipSlots.LIST = table.freeze({
	"primary",
	"primary2",
	"holster",
	"helmet",
	"armor",
	"rig",
	"backpack",
} :: { EquipSlot })

-- Slots that hold a weapon the player can draw.
EquipSlots.WEAPONS = table.freeze({ "primary", "primary2", "holster" } :: { Types.WeaponSlot })

-- The item slot a weapon slot takes (an item's `def.slot`): both primary
-- slots take primaries.
function EquipSlots.weaponKind(slot: string): Types.WeaponSlot?
	if slot == "primary" or slot == "primary2" then
		return "primary"
	elseif slot == "holster" then
		return "holster"
	end
	return nil
end

function EquipSlots.isPrimary(slot: string): boolean
	return slot == "primary" or slot == "primary2"
end

-- May an item of this kind sit in this slot?
function EquipSlots.accepts(slot: EquipSlot, def: ItemDef): boolean
	if slot == "backpack" then
		return def.category == "Backpack"
	elseif slot == "rig" then
		return def.category == "Rig"
	elseif slot == "armor" then
		return def.category == "Armor"
	elseif slot == "helmet" then
		return def.category == "Helmet"
	end
	local kind = EquipSlots.weaponKind(slot)
	return kind ~= nil and def.category == "Weapon" and def.slot == kind
end

-- Two filled slots whose items can trade places in one move (dragging the
-- slung primary onto the one in hand, or back).
function EquipSlots.canSwap(a: string, b: string): boolean
	return a ~= b and EquipSlots.isPrimary(a) and EquipSlots.isPrimary(b)
end

-- Swaps the items of two primary slots after checking both still fit.
-- `getDef` resolves an item id (Items.get). Returns true when swapped.
function EquipSlots.swap(
	loadout: { [string]: any },
	a: string,
	b: string,
	getDef: (string) -> ItemDef?
): boolean
	if not EquipSlots.canSwap(a, b) then
		return false
	end
	local itemA: ItemInstance? = loadout[a]
	local itemB: ItemInstance? = loadout[b]
	if itemA == nil or itemB == nil then
		return false
	end
	local defA = getDef(itemA.defId)
	local defB = getDef(itemB.defId)
	if defA == nil or defB == nil then
		return false
	end
	if not EquipSlots.accepts(b :: EquipSlot, defA) or not EquipSlots.accepts(a :: EquipSlot, defB) then
		return false
	end
	loadout[a] = itemB
	loadout[b] = itemA
	return true
end

-- Items in the equipment slots, in LIST order.
function EquipSlots.items(loadout: { [string]: any }): { ItemInstance }
	local list: { ItemInstance } = {}
	for _, slot in EquipSlots.LIST do
		local item: ItemInstance? = loadout[slot]
		if item ~= nil then
			table.insert(list, item)
		end
	end
	return list
end

-- Empties every equipment slot and returns what was in them (death, MIA).
function EquipSlots.strip(loadout: { [string]: any }): { ItemInstance }
	local list = EquipSlots.items(loadout)
	for _, slot in EquipSlots.LIST do
		loadout[slot] = nil
	end
	return list
end

-- Profile migration / load-time check: takes out any slot item that the slot
-- does not accept (e.g. a pistol in "primary2" from a bad write) and returns
-- those items with the slot they came from, so the caller can put them in the
-- stash (or back, when there is no room). Items whose kind no
-- longer exists are left alone (other code handles retired items). Never
-- trusts what a saved profile claims.
function EquipSlots.sanitize(
	loadout: { [string]: any },
	getDef: (string) -> ItemDef?
): { { slot: EquipSlot, item: ItemInstance } }
	local evicted: { { slot: EquipSlot, item: ItemInstance } } = {}
	for _, slot in EquipSlots.LIST do
		local item = loadout[slot]
		if item ~= nil then
			if type(item) ~= "table" or type(item.defId) ~= "string" then
				loadout[slot] = nil
			else
				local def = getDef(item.defId)
				if def ~= nil and not EquipSlots.accepts(slot, def) then
					loadout[slot] = nil
					table.insert(evicted, { slot = slot, item = item })
				end
			end
		end
	end
	return evicted
end

return EquipSlots
