--!strict
-- Finds things in a stash by what somebody types: part of a name, a caliber or
-- what kind of thing it is. A bag with it inside counts too.
local Guns = require("../Guns")
local Items = require("../Items")
local LootRoll = require("./LootRoll")
local Types = require("../Items/Types")

type Item = Types.Item

local Seek = {}

local KINDS: { [string]: string } = {
	gun = "gun weapon",
	armor = "armor vest",
	bag = "bag backpack rig case",
	worn = "gear clothes",
	magazine = "magazine mag",
	ammo = "ammo rounds bullets",
	part = "part attachment",
	medical = "medical medicine meds",
	food = "food drink",
	money = "money",
	other = "",
}

local all: { [string]: string } = {}

local function words(id: string): string
	local known = all[id]
	if known then
		return known
	end
	local def = Items.get(id)
	if def == nil then
		return ""
	end
	local list = { def.name, def.short, KINDS[LootRoll.sort(def)] or "" }
	local takes: { caliber: string }? = def.ammo or def.magazine or (def.gun and Guns.get(def.gun)) :: any
	if takes then
		table.insert(list, Items.caliber(takes.caliber))
	end
	local made = string.lower(table.concat(list, " "))
	all[id] = made
	return made
end

local function named(typed: string, id: string): boolean
	local text = words(id)
	for word in string.gmatch(string.lower(typed), "%S+") do
		if string.find(text, word, 1, true) == nil then
			return false
		end
	end
	return text ~= ""
end

-- Every word that was typed has to be there somewhere. What is fitted to a gun
-- doesn't count, or every gun would be a magazine.
function Seek.fits(typed: string, item: Item): boolean
	if named(typed, item.id) then
		return true
	end
	for _, grid in item.grids or {} do
		for _, placed in grid do
			if Seek.fits(typed, placed.item) then
				return true
			end
		end
	end
	return false
end

return Seek
