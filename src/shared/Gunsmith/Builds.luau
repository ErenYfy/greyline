--!strict
-- Saved builds: how somebody had a gun, to put all of it on again with one click.
-- A build only remembers kinds of parts. They still have to be in the stash, on the
-- gun already, or bought. The magazine isn't part of it and stays as it is.
local Fit = require("./Fit")
local Inventory = require("../Inventory")
local Items = require("../Items")
local PartShop = require("../Traders/PartShop")
local Types = require("../Items/Types")

type Item = Types.Item

export type Node = { id: string, parts: { [string]: Node }? }
export type Build = Node -- the gun, with what is on it

export type Plan = {
	same: boolean, -- the gun is like that already
	lacking: { string }, -- parts that are nowhere
	price: number, -- for all of them, from the traders
	why: string?, -- one that can't be bought: what has to happen first
}

local Builds = {}

Builds.MOST = 12
local MAGAZINE = "magazine"

local function node(item: Item, top: boolean): Node
	local parts: { [string]: Node }? = nil
	for slot, part in item.parts or {} do
		if not (top and slot == MAGAZINE) then
			local list: { [string]: Node } = parts or {}
			list[slot] = node(part, false)
			parts = list
		end
	end
	return { id = item.id, parts = parts }
end

function Builds.of(gun: Item): Build
	return node(gun, true)
end

function Builds.same(a: Node, b: Node): boolean
	if a.id ~= b.id then
		return false
	end
	local mine, other = a.parts or {}, b.parts or {}
	for slot, part in mine do
		if other[slot] == nil or not Builds.same(part, other[slot]) then
			return false
		end
	end
	for slot in other do
		if mine[slot] == nil then
			return false
		end
	end
	return true
end

-- An item that looks like it, for its picture, with this one's magazine.
function Builds.make(build: Build, magazine: Item?): Item
	local count = 0
	local function item(from: Node): Item
		count += 1
		local made: Item = { uid = `build_{count}`, id = from.id }
		for slot, part in from.parts or {} do
			local parts: { [string]: Item } = made.parts or {}
			parts[slot] = item(part)
			made.parts = parts
		end
		return made
	end
	local gun = item(build)
	if magazine then
		local parts: { [string]: Item } = gun.parts or {}
		parts[MAGAZINE] = magazine
		gun.parts = parts
	end
	return gun
end

-- How many of each part it takes, without the gun itself.
local function needs(build: Build): { [string]: number }
	local list: { [string]: number } = {}
	local function visit(from: Node)
		for _, part in from.parts or {} do
			list[part.id] = (list[part.id] or 0) + 1
			visit(part)
		end
	end
	visit(build)
	return list
end

-- Parts lying around in there by themselves, not on a gun and with nothing on.
local function lying(stash: Item): { Item }
	local list: { Item } = {}
	Inventory.walk(stash, function(holder)
		for _, grid in holder.grids or {} do
			for _, placed in grid do
				local def = Items.get(placed.item.id)
				if def and def.part and next(placed.item.parts or {}) == nil then
					table.insert(list, placed.item)
				end
			end
		end
		return false
	end)
	return list
end

function Builds.plan(gun: Item, stash: Item, build: Build, shop: { [string]: PartShop.Sold }): Plan
	local now = Builds.of(gun)
	local plan: Plan = { same = Builds.same(now, build), lacking = {}, price = 0 }
	local have = needs(now)
	for _, part in lying(stash) do
		have[part.id] = (have[part.id] or 0) + 1
	end
	for id, count in needs(build) do
		for _ = (have[id] or 0) + 1, count do
			table.insert(plan.lacking, id)
			local sold = shop[id]
			if sold and sold.can then
				plan.price += sold.price
			else
				plan.why = plan.why or (if sold then sold.why else "A part only found in raids")
			end
		end
	end
	table.sort(plan.lacking)
	return plan
end

-- Puts it all on. What was on the gun and isn't needed goes into the stash. `root`
-- is where the gun is: the stash as well, or the person.
function Builds.put(stash: Item, root: Item, uid: string, build: Build): Inventory.Problem?
	local function go(from: Item, to: Item): Inventory.Problem?
		local gun: Item? = nil
		Inventory.walk(to, function(item)
			gun = if item.uid == uid then item else gun
			return gun ~= nil
		end)
		if gun == nil or gun.id ~= build.id then
			return "gone"
		end
		-- Everything off, and what lies in the stash after it.
		local free: { [string]: { Item } } = {}
		local function offer(item: Item)
			local list = free[item.id] or {}
			table.insert(list, item)
			free[item.id] = list
		end
		local old: { Item } = {}
		local function strip(item: Item)
			for slot, part in item.parts or {} do
				if not (item == gun and slot == MAGAZINE) then
					(item.parts :: { [string]: Item })[slot] = nil
					strip(part)
					offer(part)
					table.insert(old, part)
				end
			end
		end
		strip(gun)
		-- A copy goes through its slots in another order. In a stash that is nearly
		-- full it would then find room for all of it where the real one doesn't.
		table.sort(old, function(x: Item, y: Item): boolean
			return x.id < y.id
		end)
		local own = {}
		for _, part in old do
			own[part] = true
		end
		for _, part in lying(from) do
			offer(part)
		end
		local used: { [Item]: boolean } = {}
		local function fill(item: Item, like: Node): boolean
			for slot, wanted in like.parts or {} do
				local list = free[wanted.id]
				local part = if list then table.remove(list, 1) else nil
				if part == nil then
					return false
				end
				if not own[part] then
					Inventory.remove(from, part.uid)
				end
				used[part] = true
				local parts: { [string]: Item } = item.parts or {}
				parts[slot] = part
				item.parts = parts
				if not fill(part, wanted) then
					return false
				end
			end
			return true
		end
		if not fill(gun, build) then
			return "gone"
		end
		local problem = Fit.fault(gun)
		if problem then
			return problem
		elseif Inventory.tooBig(to, gun) then
			return "grow"
		end
		for _, part in old do
			if not used[part] and Inventory.add(from, part) then
				return "space"
			end
		end
		return nil
	end
	-- Tried on a copy first, so nothing is half done.
	local trial = Inventory.copy(stash)
	local problem = go(trial, if stash == root then trial else Inventory.copy(root))
	return problem or go(stash, root)
end

return Builds
