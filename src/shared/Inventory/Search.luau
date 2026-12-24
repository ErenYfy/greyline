--!strict
-- Searching a crate or a body: things turn up one after another. Everyone
-- searches for themselves, so each player has their own list of what they saw.
local Types = require("../Items/Types")

type Item = Types.Item
export type Seen = { [string]: boolean } -- by uid

local Search = {}

Search.TIME = 0.45 -- seconds until the next thing turns up

local function contents(item: Item): { Item }
	local list: { Item } = {}
	local placed: { Types.Placed } = {}
	for _, grid in item.grids or {} do
		local from = #placed
		for _, entry in grid do
			table.insert(placed, entry)
		end
		-- Row by row, like reading. Each grid after the one before.
		local part = table.move(placed, from + 1, #placed, 1, {})
		table.sort(part, function(a: Types.Placed, b: Types.Placed)
			return if a.y == b.y then a.x < b.x else a.y < b.y
		end)
		table.move(part, 1, #part, from + 1, placed)
	end
	for _, entry in placed do
		table.insert(list, entry.item)
	end
	return list
end

local function worn(root: Item): { Item }
	local slots: { string } = {}
	for slot in root.parts or {} do
		table.insert(slots, slot)
	end
	table.sort(slots)
	local list: { Item } = {}
	for _, slot in slots do
		table.insert(list, (root.parts :: { [string]: Item })[slot])
	end
	return list
end

-- What turns up next: first everything on the outside, then what is in it.
function Search.next(root: Item, seen: Seen): Item?
	local layer = worn(root)
	table.move(contents(root), 1, #contents(root), #layer + 1, layer)
	while #layer > 0 do
		local deeper: { Item } = {}
		for _, item in layer do
			if not seen[item.uid] then
				return item
			end
			for _, inner in contents(item) do
				table.insert(deeper, inner)
			end
		end
		layer = deeper
	end
	return nil
end

local function strip(item: Item, seen: Seen, outer: boolean): Item
	local copy = table.clone(item)
	if outer and item.parts then
		-- What is fitted to a thing is seen with it; what a body wears isn't.
		local parts: { [string]: Item } = {}
		for slot, part in item.parts do
			if seen[part.uid] then
				parts[slot] = strip(part, seen, false)
			else
				copy.searching = true
			end
		end
		copy.parts = parts
	end
	if item.grids then
		local grids: { { Types.Placed } } = {}
		for i, grid in item.grids do
			grids[i] = {}
			for _, entry in grid do
				if seen[entry.item.uid] then
					local shown = table.clone(entry)
					shown.item = strip(entry.item, seen, false)
					table.insert(grids[i], shown)
				else
					copy.searching = true
				end
			end
		end
		copy.grids = grids
	end
	return copy
end

-- The root as this player knows it. Holders with more in them are marked.
function Search.view(root: Item, seen: Seen): Item
	return strip(root, seen, true)
end

return Search
