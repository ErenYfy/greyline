--!strict
-- What an item is held next to when you look at it closely: the one you wear
-- or hold in its place, or the round your gun fires now.
local Items = require("../Items")
local Types = require("../Items/Types")

type Item = Types.Item

export type Other = { item: Item, words: string }

local GUNS = { "primary", "secondary", "holster" }

return function(person: Item?, item: Item): Other?
	local def = Items.get(item.id)
	local worn: { [string]: Item } = (person and person.parts) or {}
	if def == nil then
		return nil
	end
	for _, slot in def.slots do
		if worn[slot] == item then
			return nil -- it's on you already
		end
	end
	if def.armor and table.find(def.slots, "helmet" :: Types.Slot) == nil then
		-- Armor is held next to armor, whichever of the two places it is in.
		for _, slot in { "armor", "rig" } do
			local other = worn[slot]
			local otherDef = other and Items.get(other.id)
			if other and otherDef and otherDef.armor then
				return { item = other, words = "The one you wear" }
			end
		end
	end
	for _, slot in def.slots do
		local other = worn[slot]
		if other and other.uid ~= item.uid then
			return { item = other, words = if def.gun then "The one you carry" else "The one you wear" }
		end
	end
	for _, slot in GUNS do
		local gun = worn[slot]
		local magazine = gun and gun.parts and gun.parts.magazine
		if def.ammo and gun then
			local rounds: { string } = (magazine or gun).rounds or {}
			local id = gun.chamber or rounds[#rounds]
			local round = id and Items.get(id)
			if round and round.ammo and round.ammo.caliber == def.ammo.caliber and round.id ~= def.id then
				return { item = { uid = "", id = round.id }, words = "In your gun now" }
			end
		elseif def.magazine and gun and magazine and magazine.uid ~= item.uid then
			if table.find(def.magazine.fits, gun.id) then
				return { item = magazine, words = "In your gun now" }
			end
		end
	end
	return nil
end
