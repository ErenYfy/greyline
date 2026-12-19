--!strict
-- How the body armor and chest rig slots share the torso. Pure module (runs
-- under Lune), used by the server inventory, damage code and the gear screen.
--
--   * A plain chest rig (category "Rig", no `armor`) sits over a separate
--     body armor: both slots can be filled.
--   * An armored rig / plate carrier (category "Rig" with `armor` stats) is
--     both: it goes in the rig slot, gives its grid AND its protection, and
--     blocks the body armor slot while worn. It can only be put on with the
--     armor slot empty, and nothing can go in the armor slot while it is on.
--
-- Protection for a torso hit comes from the armor slot item, or from an
-- armored rig when that is what the player wears.

local Items = require("./Items")
local Types = require("./Types")

type ItemDef = Types.ItemDef
type ItemInstance = Types.ItemInstance
type ArmorDef = Types.ArmorDef

-- The worn pieces that matter here (a profile loadout or an NPC loadout fits).
export type Worn = {
	helmet: ItemInstance?,
	armor: ItemInstance?,
	rig: ItemInstance?,
}

local ArmorSlots = {}

ArmorSlots.BLOCKED_REASON = "Remove the armored rig first: it already fills the body armor slot."
ArmorSlots.ARMOR_WORN_REASON = "Take off your body armor first: an armored rig replaces it."

-- An armored rig / plate carrier: a rig that also protects.
function ArmorSlots.isArmoredRig(def: ItemDef?): boolean
	return def ~= nil and def.category == "Rig" and def.armor ~= nil
end

local function defOf(item: ItemInstance?): ItemDef?
	if item == nil then
		return nil
	end
	return Items.get(item.defId)
end

-- Is the body armor slot taken up by the worn rig? (`rigDefId` may be nil.)
function ArmorSlots.armorBlockedBy(rigDefId: string?): boolean
	if rigDefId == nil then
		return false
	end
	return ArmorSlots.isArmoredRig(Items.get(rigDefId))
end

-- Is the body armor slot blocked for this set of worn gear?
function ArmorSlots.armorBlocked(worn: Worn): boolean
	local rig = worn.rig
	return rig ~= nil and ArmorSlots.armorBlockedBy(rig.defId)
end

-- May `def` go into the empty `slot` given what else is worn? Only the
-- armor/rig interplay is checked here (slot type rules live in Inventory).
-- Returns false and a reason the player can read when refused.
function ArmorSlots.canEquip(slot: Types.EquipSlot, def: ItemDef, worn: Worn): (boolean, string?)
	if slot == "armor" then
		if ArmorSlots.armorBlocked(worn) then
			return false, ArmorSlots.BLOCKED_REASON
		end
	elseif slot == "rig" then
		if ArmorSlots.isArmoredRig(def) and worn.armor ~= nil then
			return false, ArmorSlots.ARMOR_WORN_REASON
		end
	end
	return true, nil
end

-- The worn item that protects `part`, and its armor stats, or nil.
-- Head: the helmet. Torso: the body armor, else an armored rig.
-- Limbs: nothing (no piece lists limbs today, but zones decide anyway).
function ArmorSlots.protector(worn: Worn, part: Types.BodyPart): (ItemInstance?, ArmorDef?)
	local candidates: { ItemInstance? } = if part == "head" then { worn.helmet } else { worn.armor, worn.rig }
	for i = 1, 2 do
		local item = candidates[i]
		local def = defOf(item)
		local armor = def and def.armor
		if item ~= nil and armor ~= nil and table.find(armor.zones, part) ~= nil then
			return item, armor
		end
	end
	return nil, nil
end

-- Every worn item that carries armor stats (for speed penalties and such).
function ArmorSlots.armoredPieces(worn: Worn): { ItemInstance }
	local list: { ItemInstance } = {}
	for _, item in { worn.helmet, worn.armor, worn.rig } do
		local def = defOf(item)
		if item ~= nil and def ~= nil and def.armor ~= nil then
			table.insert(list, item)
		end
	end
	return list
end

-- Move speed multiplier from all worn armor (1 = no penalty).
function ArmorSlots.speedFactor(worn: Worn): number
	local factor = 1
	for _, item in ArmorSlots.armoredPieces(worn) do
		local def = Items.get(item.defId)
		local penalty = def and def.armor and def.armor.speedPenalty
		if penalty ~= nil then
			factor *= 1 - math.clamp(penalty, 0, 0.9)
		end
	end
	return factor
end

return table.freeze(ArmorSlots)
