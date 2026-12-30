--!strict
-- Puts everything in a stash in order: guns first, then gear, then the small
-- things, the big ones of each kind before the small ones, with no holes left.
-- Nothing is added, merged or lost; when it can't all be placed, nothing moves.
local Inventory = require("../Inventory")
local Items = require("../Items")
local LootRoll = require("./LootRoll")
local Roots = require("./Roots")
local Types = require("../Items/Types")

type Item = Types.Item
type Placed = Types.Placed

local KINDS: { LootRoll.Sort } =
	{ "gun", "armor", "bag", "worn", "magazine", "ammo", "part", "medical", "food", "other", "money" }

type Thing = { item: Item, kind: number, w: number, h: number }

local function packed(things: { Thing }, wide: number, high: number): { Placed }?
	local taken: { [number]: boolean } = {}
	local list: { Placed } = {}
	local full = 0 -- rows above this have no free cell

	local function free(x: number, y: number, w: number, h: number): boolean
		for row = y, y + h - 1 do
			for column = x, x + w - 1 do
				if taken[row * wide + column] then
					return false
				end
			end
		end
		return true
	end
	local function whole(row: number): boolean
		for column = 0, wide - 1 do
			if not taken[row * wide + column] then
				return false
			end
		end
		return true
	end
	local function find(w: number, h: number): (number?, number)
		for y = full, high - h do
			for x = 0, wide - w do
				if free(x, y, w, h) then
					return x, y
				end
			end
		end
		return nil, 0
	end

	for _, thing in things do
		local w, h, turned = thing.w, thing.h, false
		local x, y = find(w, h)
		if x == nil then
			w, h, turned = h, w, true
			x, y = find(w, h)
		end
		if x == nil then
			return nil
		end
		for row = y, y + h - 1 do
			for column = x, x + w - 1 do
				taken[row * wide + column] = true
			end
		end
		while full < high and whole(full) do
			full += 1
		end
		table.insert(list, { item = thing.item, x = x, y = y, turned = turned })
	end
	return list
end

-- Why it didn't work, or nil.
return function(root: Item): string?
	local space, grids = Roots[root.id], root.grids
	if space == nil or grids == nil then
		return "gone"
	end
	local new: { { Placed } } = {}
	for g, shape in space.grids do
		local things: { Thing } = {}
		for _, placed in grids[g] or {} do
			local def = Items.get(placed.item.id)
			local w, h = Inventory.size(placed.item, false)
			local kind = if def then table.find(KINDS, LootRoll.sort(def)) else nil
			table.insert(things, { item = placed.item, kind = kind or #KINDS + 1, w = w, h = h })
		end
		local function before(a: Thing, b: Thing, kinds: boolean): boolean
			if kinds and a.kind ~= b.kind then
				return a.kind < b.kind
			elseif a.w * a.h ~= b.w * b.h then
				return a.w * a.h > b.w * b.h
			elseif a.item.id ~= b.item.id then
				return a.item.id < b.item.id
			elseif Inventory.count(a.item) ~= Inventory.count(b.item) then
				return Inventory.count(a.item) > Inventory.count(b.item)
			end
			return a.item.uid < b.item.uid
		end
		-- A very full one may only work with all the big things first.
		local list: { Placed }? = nil
		for _, kinds in { true, false } do
			table.sort(things, function(a: Thing, b: Thing)
				return before(a, b, kinds)
			end)
			list = list or packed(things, shape.w, shape.h)
		end
		if list == nil then
			return "tidy"
		end
		new[g] = list
	end
	root.grids = new
	return nil
end
