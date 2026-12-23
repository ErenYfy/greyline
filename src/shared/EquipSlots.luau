--!strict
-- The player's equipment slots and the rules for what goes in each. Pure
-- module (runs under Lune): used by the server inventory, profile migration,
-- the raid death drop and the tests.
--
-- Two primary slots, genre-standard: "primary" is the long gun drawn on key 1,
-- "primary2" is the one slung on the back (key 2); the sidearm sits in
-- "holster" (key 3). Both primary slots take exactly the same items, and a
-- weapon can be swapped straight from one to the other.
--
-- Worn gear beyond weapons and the armor/rig/backpack trio: "headset",
-- "faceCover", "eyewear", "armband" and "melee" each take one item of their
-- own category. A helmet with a built-in face piece can block the face cover
-- or eyewear slot (`blocksFaceCover` / `blocksEyewear` on the helmet def);
-- Ear pro fitted on the worn helmet (GearMods) counts as the headset: it
-- closes the headset slot, and a helmet with ear pro can't go on over a
-- worn headset. Those are the cross-slot rules here (armor/rig lives in
-- ArmorSlots).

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
	"melee",
	"helmet",
	"headset",
	"faceCover",
	"eyewear",
	"armor",
	"armband",
	"rig",
	"backpack",
} :: { EquipSlot })

-- Slots that take exactly one item category.
local CATEGORY: { [string]: Types.ItemCategory } = {
	backpack = "Backpack",
	rig = "Rig",
	armor = "Armor",
	helmet = "Helmet",
	headset = "Headset",
	faceCover = "FaceCover",
	eyewear = "Eyewear",
	armband = "Armband",
	melee = "Melee",
}

-- Slots a helmet flag can close, and the readable refusal for each.
EquipSlots.FACE_BLOCKED_REASON = "Your helmet's face piece leaves no room for a face cover."
EquipSlots.EYES_BLOCKED_REASON = "Your helmet's face piece leaves no room for eyewear."
EquipSlots.MASK_BLOCKED_REASON = "Your mask leaves no room for eyewear."
EquipSlots.MASK_WORN_REASON = "Take off your eyewear first: this mask covers the eyes."
EquipSlots.FACE_WORN_REASON = "Take off your face cover first: this helmet covers the face."
EquipSlots.EYES_WORN_REASON = "Take off your eyewear first: this helmet covers the eyes."
EquipSlots.EARS_BLOCKED_REASON = "Your helmet's ear pro already covers your ears."
EquipSlots.EARS_WORN_REASON = "Take off your headset first: this helmet's ear pro replaces it."

-- The helmet slot whose fitted part counts as a headset (GearParts).
EquipSlots.EARPRO_SLOT = "EarPro"

-- Does this helmet instance have ear pro fitted?
function EquipSlots.hasEarPro(helmet: ItemInstance?): boolean
	local mods = if helmet ~= nil then helmet.mods else nil
	return mods ~= nil and mods[EquipSlots.EARPRO_SLOT] ~= nil
end

-- The helmet slot whose fitted part covers the lower face: jaw armour leaves
-- no room for a face cover.
EquipSlots.MANDIBLE_SLOT = "Mandible"

-- Does this helmet instance have jaw armour fitted?
function EquipSlots.hasMandible(helmet: ItemInstance?): boolean
	local mods = if helmet ~= nil then helmet.mods else nil
	return mods ~= nil and mods[EquipSlots.MANDIBLE_SLOT] ~= nil
end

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
	local category = CATEGORY[slot]
	if category ~= nil then
		return def.category == category
	end
	local kind = EquipSlots.weaponKind(slot)
	return kind ~= nil and def.category == "Weapon" and def.slot == kind
end

-- Is `slot` closed by the worn helmet? (`helmetDef` may be nil.)
function EquipSlots.blockedBy(slot: string, helmetDef: ItemDef?): boolean
	if helmetDef == nil then
		return false
	end
	if slot == "faceCover" then
		return helmetDef.blocksFaceCover == true
	elseif slot == "eyewear" then
		return helmetDef.blocksEyewear == true
	end
	return false
end

-- Is `slot` closed by this worn helmet instance? Like blockedBy, plus the
-- headset slot under helmet ear pro and the face slot under jaw armour.
function EquipSlots.blockedByItem(slot: string, helmet: ItemInstance?, getDef: (string) -> ItemDef?): boolean
	if helmet == nil then
		return false
	end
	if slot == "headset" then
		return EquipSlots.hasEarPro(helmet)
	elseif slot == "faceCover" and EquipSlots.hasMandible(helmet) then
		return true
	end
	return EquipSlots.blockedBy(slot, getDef(helmet.defId))
end

-- May `def` go into the empty `slot` given what else is worn? Checks only the
-- helmet/face/ears rules (slot type: `accepts`; armor/rig: ArmorSlots). Returns
-- false and a reason the player can read when refused. `item` is the instance
-- being equipped, when known (a helmet's fitted ear pro lives on it).
function EquipSlots.canEquip(
	slot: EquipSlot,
	def: ItemDef,
	loadout: { [string]: any },
	getDef: (string) -> ItemDef?,
	item: ItemInstance?
): (boolean, string?)
	if slot == "headset" then
		if EquipSlots.hasEarPro(loadout.helmet) then
			return false, EquipSlots.EARS_BLOCKED_REASON
		end
	elseif slot == "helmet" and EquipSlots.hasEarPro(item) and loadout.headset ~= nil then
		return false, EquipSlots.EARS_WORN_REASON
	end
	if slot == "faceCover" or slot == "eyewear" then
		local helmet: ItemInstance? = loadout.helmet
		if EquipSlots.blockedByItem(slot, helmet, getDef) then
			return false,
				if slot == "faceCover" then EquipSlots.FACE_BLOCKED_REASON else EquipSlots.EYES_BLOCKED_REASON
		end
		-- A full mask has its own eye pieces.
		local mask: ItemInstance? = loadout.faceCover
		local maskDef = if mask ~= nil then getDef(mask.defId) else nil
		if slot == "eyewear" and maskDef ~= nil and maskDef.blocksEyewear then
			return false, EquipSlots.MASK_BLOCKED_REASON
		elseif slot == "faceCover" and def.blocksEyewear and loadout.eyewear ~= nil then
			return false, EquipSlots.MASK_WORN_REASON
		end
	elseif slot == "helmet" then
		if (def.blocksFaceCover or EquipSlots.hasMandible(item)) and loadout.faceCover ~= nil then
			return false, EquipSlots.FACE_WORN_REASON
		end
		if def.blocksEyewear and loadout.eyewear ~= nil then
			return false, EquipSlots.EYES_WORN_REASON
		end
	end
	return true, nil
end

-- Worn-kit slots drawn on the body as GearLook cosmetic layers.
EquipSlots.LOOK_SLOTS =
	table.freeze({ "headset", "faceCover", "eyewear", "armband", "melee" } :: { EquipSlot })

-- GearLook ids for the worn-kit slots. An equipped item shows its own `look`
-- (it overrides the operator preset); an empty slot shows `fallback[slot]`
-- (the preset's cosmetic, so operators keep their look with nothing on).
-- Face cover and eyewear show nothing under a helmet that blocks them, and
-- the headset nothing under helmet ear pro (the ear pro is drawn instead).
function EquipSlots.wornLooks(
	loadout: { [string]: any },
	fallback: { [string]: string? },
	getDef: (string) -> ItemDef?
): { [string]: string }
	local looks: { [string]: string } = {}
	local helmet: ItemInstance? = loadout.helmet
	for _, slot in EquipSlots.LOOK_SLOTS do
		local item: ItemInstance? = loadout[slot]
		local look: string? = fallback[slot]
		if item ~= nil then
			local def = getDef(item.defId)
			look = if def ~= nil then def.look else nil
		end
		if look ~= nil and not EquipSlots.blockedByItem(slot, helmet, getDef) then
			looks[slot] = look
		end
	end
	return looks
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
-- does not accept (e.g. a pistol in "primary2" from a bad write, or a face
-- cover under a helmet that blocks it) and returns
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
	-- A face cover or eyewear under a helmet that closes that slot.
	local helmet = loadout.helmet
	for _, slot in { "faceCover", "eyewear" } :: { EquipSlot } do
		local item = loadout[slot]
		if item ~= nil and EquipSlots.blockedByItem(slot, helmet, getDef) then
			loadout[slot] = nil
			table.insert(evicted, { slot = slot, item = item })
		end
	end
	-- A headset under a helmet with ear pro fitted.
	local headset = loadout.headset
	if headset ~= nil and EquipSlots.hasEarPro(helmet) then
		loadout.headset = nil
		table.insert(evicted, { slot = "headset" :: EquipSlot, item = headset })
	end
	return evicted
end

return EquipSlots
