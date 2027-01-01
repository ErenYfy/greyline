--!strict
-- What a player writes on their own things: a word on a case or a bag, so they
-- find what is in it, and a lock on what must not be sold, swapped or built with
-- by accident. Fixed words, so nothing has to be typed or filtered.
local Items = require("../Items")

type Item = Items.Item

local Labels = {}

Labels.WORDS = {
	"Guns",
	"Gun parts",
	"Magazines",
	"Ammo",
	"Medicine",
	"Food",
	"Gear",
	"Goods",
	"Hideout",
	"Next raid",
	"To sell",
	"To keep",
}

-- Only what has room in it gets a word.
function Labels.takes(item: Item): boolean
	local def = Items.get(item.id)
	return def ~= nil and def.grids ~= nil
end

function Labels.of(item: Item): string?
	return if item.label then Labels.WORDS[item.label] else nil
end

-- A stack is counted, not kept: part of it would be locked and part of it not.
function Labels.locks(item: Item): boolean
	local def = Items.get(item.id)
	return def ~= nil and not def.money and def.stack == 1 and not item.issued
end

-- Whether it or anything on it is locked.
function Labels.locked(item: Item): boolean
	if item.locked then
		return true
	end
	for _, part in item.parts or {} do
		if Labels.locked(part) then
			return true
		end
	end
	return false
end

-- Writes a word on it by number, 0 takes it off. False when that can't be.
function Labels.write(item: Item, word: unknown): boolean
	if type(word) ~= "number" or not Labels.takes(item) then
		return false
	elseif word ~= 0 and Labels.WORDS[word] == nil then
		return false
	end
	item.label = if word == 0 then nil else word
	return true
end

function Labels.lock(item: Item, on: unknown): boolean
	if type(on) ~= "boolean" or (on and not Labels.locks(item)) then
		return false
	end
	item.locked = if on then true else nil
	return true
end

-- For whoever gets it next it is a thing like any other.
function Labels.clear(item: Item)
	item.label, item.locked = nil, nil
	for _, part in item.parts or {} do
		Labels.clear(part)
	end
	for _, grid in item.grids or {} do
		for _, placed in grid do
			Labels.clear(placed.item)
		end
	end
end

return Labels
