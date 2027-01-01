--!strict
-- Gear of a squad mate who died, carried out by somebody else of the squad. It is
-- theirs to keep or sell, but one press sends it back to where it belongs. Pure
-- rules; server/RaidInsurance writes the list, hideout/server/InsuranceDesk sends.
local Inventory = require("../Inventory")
local Items = require("../Items")

type Item = Items.Item

-- What of a mate's gear somebody has, by the uids it had in that raid.
export type Theirs = { owner: number, name: string, uids: { string } }

-- On its way: kept in the save until the other one's save has it.
export type Sending = { to: number, items: { Item }, id: string }

local Belongings = {}

-- What a thing is fitted to or lies in comes before the thing itself.
local function each(root: Item, visit: (item: Item) -> boolean)
	local function look(item: Item)
		if visit(item) then
			return
		end
		for _, part in item.parts or {} do
			look(part)
		end
		for _, grid in item.grids or {} do
			for _, placed in grid do
				look(placed.item)
			end
		end
	end
	look(root)
end

local function set(uids: { string }): { [string]: boolean }
	local is: { [string]: boolean } = {}
	for _, uid in uids do
		is[uid] = true
	end
	return is
end

-- The things of this mate that are still there, each with what belongs to it.
function Belongings.find(theirs: Theirs, roots: { Item }): { Item }
	local is = set(theirs.uids)
	local list: { Item } = {}
	for _, root in roots do
		each(root, function(item)
			if is[item.uid] then
				table.insert(list, item)
			end
			return is[item.uid] == true
		end)
	end
	return list
end

-- Adds what came out of a raid just now, and forgets what is gone from both roots.
function Belongings.note(list: { Theirs }, new: { Theirs }, roots: { Item }): { Theirs }
	local all: { Theirs } = {}
	local here: { [string]: boolean } = {}
	for _, root in roots do
		Inventory.walk(root, function(item)
			here[item.uid] = true
			return false
		end)
	end
	for _, from in { new, list } do
		for _, theirs in from do
			local entry: Theirs? = nil
			for _, other in all do
				entry = if other.owner == theirs.owner then other else entry
			end
			local into: Theirs = entry or { owner = theirs.owner, name = theirs.name, uids = {} }
			for _, uid in theirs.uids do
				if here[uid] and table.find(into.uids, uid) == nil then
					table.insert(into.uids, uid)
				end
			end
			if entry == nil and #into.uids > 0 then
				table.insert(all, into)
			end
		end
	end
	return all
end

-- Takes a mate's things out of these roots. What the others put into or onto them
-- stays: it comes back as the second list.
function Belongings.take(theirs: Theirs, roots: { Item }): ({ Item }, { Item })
	local is = set(theirs.uids)
	local mine: { Item } = {}
	local function empty(item: Item)
		for slot, part in item.parts or {} do
			if is[part.uid] then
				empty(part)
			else
				(item.parts :: { [string]: Item })[slot] = nil
				table.insert(mine, part)
			end
		end
		for _, grid in item.grids or {} do
			for i = #grid, 1, -1 do
				if is[grid[i].item.uid] then
					empty(grid[i].item)
				else
					table.insert(mine, grid[i].item)
					table.remove(grid, i)
				end
			end
		end
	end
	local taken: { Item } = {}
	for _, item in Belongings.find(theirs, roots) do
		for _, root in roots do
			local out = Inventory.remove(root, item.uid)
			if out then
				empty(out)
				table.insert(taken, out)
				break
			end
		end
	end
	-- Something of theirs may have been on a thing of mine that was on a thing of theirs.
	for _, item in table.clone(mine) do
		if is[item.uid] then
			continue
		end
		for _, inner in Belongings.find(theirs, { item }) do
			local out = Inventory.remove(item, inner.uid)
			if out then
				empty(out)
				table.insert(taken, out)
			end
		end
	end
	return taken, mine
end

return Belongings
