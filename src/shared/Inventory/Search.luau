--!strict
-- Searching a crate or a body: things turn up one after another. Everyone
-- searches for themselves, so each player has their own list of what they saw.
-- What a body wears is there to see; its pockets, rig and bags are gone through
-- one by one, and the player may say which comes first.
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("./LootRoll")
local Types = require("../Items/Types")

type Item = Types.Item
export type Seen = { [string]: boolean } -- by uid

local Search = {}

-- Seconds until a thing is found. What is small and flat hides best, what is big
-- takes both hands.
local TIMES: { [LootRoll.Sort]: number } = {
	food = 0.55,
	ammo = 0.65,
	magazine = 0.6,
	medical = 0.7,
	money = 0.85,
	other = 0.8,
	part = 0.8,
	gun = 0.9,
	worn = 0.75,
	bag = 0.8,
	armor = 1,
}
local KEY = 1.2
local CELL, MOST = 0.07, 0.45 -- more for each cell after the first, and the most of that
local DEAR = 0.45 -- the most that something precious takes longer
local COSTS = 80000 -- Marks for that much
local LUCK = 0.15 -- share it is quicker or slower by, for each thing its own

-- Always the same for one thing, and nobody can tell from it what it is.
function Search.time(item: Item): number
	local def = assert(Items.get(item.id), `no item {item.id}`)
	local cells = def.size.w * def.size.h
	local time = (if def.key then KEY else TIMES[LootRoll.sort(def)])
		+ math.min(MOST, CELL * (cells - 1))
		+ DEAR * math.min(1, def.price / COSTS)
	local luck = 0
	for i = 1, #item.uid do
		luck = (luck * 31 + string.byte(item.uid, i)) % 1009
	end
	return time * (1 + LUCK * (luck / 1008 * 2 - 1))
end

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

-- What nobody has to look for: what a body wears, and what lies on the ground.
-- What is in it is another matter.
function Search.plain(root: Item): { Item }
	return if root.id == "@ground" then contents(root) else worn(root)
end

-- The next thing in one holder, with the bags in it once everything else is found.
function Search.inside(holder: Item, seen: Seen): Item?
	local layer = contents(holder)
	while #layer > 0 do
		local deeper: { Item } = {}
		for _, item in layer do
			if not seen[item.uid] then
				return item
			end
			table.move(contents(item), 1, #contents(item), #deeper + 1, deeper)
		end
		layer = deeper
	end
	return nil
end

-- What turns up next: what is worn, then what is in the holder `first`, then
-- pockets, rig, backpack and whatever else holds things.
function Search.next(root: Item, seen: Seen, first: string?): Item?
	local on = worn(root)
	for _, item in on do
		if not seen[item.uid] then
			return item
		end
	end
	local parts: { [string]: Item } = root.parts or {}
	local wanted = if first then Inventory.holder(root, first) else nil
	local item = if wanted then Search.inside(wanted, seen) else nil
	for _, name in { "", "rig", "backpack" } do
		local holder = if name == "" then root else parts[name]
		item = item or (if holder then Search.inside(holder, seen) else nil)
	end
	for _, holder in on do
		item = item or Search.inside(holder, seen)
	end
	return item
end

-- What in this thing somebody who knows `seen` hasn't found yet. What is fitted
-- to a thing is seen with it.
function Search.unknown(item: Item, seen: Seen): { string }
	local list: { string } = {}
	local function visit(holder: Item)
		for _, inner in contents(holder) do
			if not seen[inner.uid] then
				table.insert(list, inner.uid)
			end
			visit(inner)
		end
	end
	visit(item)
	return list
end

-- Furniture is searched one space after the other. Gives what turns up next, or
-- the next space nobody of them has looked into yet.
function Search.within(
	root: Item,
	seen: Seen,
	order: { number },
	been: { [number]: boolean }
): (Item?, number?)
	for _, grid in order do
		if not been[grid] then
			return nil, grid
		end
		local only: Item = table.clone(root)
		only.grids, only.parts = { (root.grids :: { { Types.Placed } })[grid] }, nil
		local item = Search.next(only, seen)
		if item then
			return item, grid
		end
	end
	return nil, nil
end

-- What a player may know of a thing before it's found.
function Search.finding(root: Item, item: Item, time: number, now: number): Types.Finding?
	local place = Inventory.find(root, item.uid)
	if place == nil then
		return nil
	end
	local finding: Types.Finding = {
		holder = place.holder.uid,
		slot = place.slot :: any,
		grid = place.grid,
		x = 0,
		y = 0,
		w = 1,
		h = 1,
		time = time,
		till = now + time,
	}
	if place.grid then
		local placed = (place.holder.grids :: { { Types.Placed } })[place.grid][place.index :: number]
		finding.x, finding.y = placed.x, placed.y
		finding.w, finding.h = Inventory.size(item, placed.turned)
	end
	return finding
end

-- Whether a thing isn't any more where somebody is just getting it out.
function Search.gone(root: Item, uid: string, finding: Types.Finding): boolean
	local place = Inventory.find(root, uid)
	local now = place and Search.finding(root, place.item, 0, 0)
	return now == nil
		or now.holder ~= finding.holder
		or now.slot ~= finding.slot
		or now.grid ~= finding.grid
		or now.x ~= finding.x
		or now.y ~= finding.y
end

-- What turned up between two views of the same thing. Nil when nothing did, or
-- it was gone before.
function Search.found(before: Item, after: Item): Item?
	local finding = before.finding
	if finding == nil then
		return nil
	end
	local new: Item? = nil
	Inventory.walk(after, function(holder)
		if holder.uid ~= finding.holder then
			return false
		end
		if finding.slot then
			new = (holder.parts or {})[finding.slot]
		end
		local grids: { { Types.Placed } } = holder.grids or {}
		for _, placed in grids[finding.grid or 0] or {} do
			if placed.x == finding.x and placed.y == finding.y then
				new = placed.item
			end
		end
		return true
	end)
	return new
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
function Search.view(root: Item, seen: Seen, finding: Types.Finding?): Item
	local view = strip(root, seen, true)
	view.finding = finding
	return view
end

return Search
