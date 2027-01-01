--!strict
-- Why something can't be done with an item, in words that say what would help.
local Items = require("../Items")
local Types = require("../Items/Types")
local WearRules = require("../Wear/Rules")

type Item = Types.Item

local WHY: { [string]: string } = {
	space = "No room there",
	packed = "No room in your bags",
	rest = "Not all of it fits in the stash",
	grow = "The gun gets bigger with it, make room around it first",
	clash = "Something you wear is in the way",
	slot = "Doesn't go there",
	kind = "This case is for other things",
	home = "A case with something in it stays in the stash",
	inside = "A bag can't go inside itself",
	armor = "Doesn't fit over the armor you're wearing",
	caliber = "Wrong caliber",
	full = "Already full",
	gone = "It's gone",
	class = "Too big for this gun",
	covered = "Another part covers that place",
	blocked = "Another part is in the way",
	room = "No room left on that rail",
	needs = "Needs another part first",
	remedy = "Nothing you carry helps there",
	bench = "Only at the workbench in the hideout",
	back = "No room for what is there",
	worn = "Something is there already",
	busy = "Your hands are busy",
	lost = "The connection is slow, that didn't get through",
	mate = "Nobody of your squad is close enough",
	theirs = "They have no room for it",
}

local PLACES: { [string]: string } = {
	primary = "in one of the two gun places",
	secondary = "in one of the two gun places",
	holster = "in the sidearm place",
	melee = "in the melee place",
	helmet = "on your head",
	headset = "in the headset place",
	eyes = "over your eyes",
	face = "over your face",
	armor = "in the armor place",
	rig = "in the rig place",
	backpack = "on your back",
	armband = "around your arm",
	secure = "in the secure box place",
}

local function short(item: Item): string
	local def = Items.get(item.id)
	return if def then def.short else "that"
end

-- "AR-556, SR-308 and 2 more"
local function guns(ids: { string }): string
	local names = {}
	for _, id in ids do
		local def = Items.get(id)
		if def and table.find(names, def.short) == nil then
			table.insert(names, def.short)
		end
	end
	local more = #names - 3
	local text = table.concat(names, ", ", 1, math.min(3, #names))
	return if more > 0 then `{text} and {more} more` else text
end

-- `item` is what should be moved, `onto` what it was held over, `person` who.
return function(problem: string, item: Item?, onto: Item?, person: Item?): string
	local def = item and Items.get(item.id)
	local other = onto and Items.get(onto.id)
	if item == nil or def == nil then
		return WHY[problem] or "That didn't work"
	end
	if problem == "caliber" and def.ammo and other then
		local takes: { caliber: string, size: number }? = other.magazine or other.holds
		if takes then
			return `{other.short} takes {Items.caliber(takes.caliber)}, this is {Items.caliber(
				def.ammo.caliber
			)}`
		end
	elseif problem == "packed" then
		return `No room in your bags: {def.short} needs {def.size.w} × {def.size.h}`
	elseif problem == "full" and onto and other then
		return `{other.short} is full already`
	elseif problem == "worn" and def.magazine then
		return "Take the magazine out first"
	elseif problem == "back" and onto then
		return `No room for your {short(onto)}`
	elseif problem == "worn" and onto then
		return `Take off your {short(onto)} first`
	elseif problem == "slot" and def.magazine then
		return `Fits only: {guns(def.magazine.fits)}`
	elseif problem == "slot" and not def.part and #def.slots > 0 and PLACES[def.slots[1]] then
		return `Goes {PLACES[def.slots[1]]}`
	elseif problem == "slot" then
		return `{def.short} can't be worn`
	elseif problem == "armor" and person and person.parts then
		local armor = if table.find(def.slots, "rig" :: Types.Slot)
			then person.parts.armor
			else person.parts.rig
		if armor and armor.uid ~= item.uid then
			return `Take off your {short(armor)} first, one armor is enough`
		end
	elseif problem == "clash" and person then
		for _, worn in person.parts or {} do
			if worn.uid ~= item.uid and WearRules.clash({ worn.id }, item.id) then
				return `Take off your {short(worn)} first`
			end
		end
	end
	return WHY[problem] or "That didn't work"
end
