--!strict
-- What can be insured, what it costs, and what comes back after a raid.
local Inventory = require("../Inventory")
local Items = require("../Items")
local Shown = require("../Inventory/Shown")

type Item = Items.Item

-- Things of one kind that are carried, for the list on the screen. What is
-- fitted to a thing belongs to it: a gun is one line with all its parts.
export type Row = {
	id: string,
	look: string?, -- the first gun of them, for its picture (Inventory/Shown)
	open: number, -- how many aren't insured, or only partly
	insured: number,
	price: number, -- to insure the rest
	worth: number, -- new, all of them
}

local Insurance = {}

Insurance.TAKES = 3 * 3600 -- seconds until lost gear is back
local SHARE = 0.12 -- of what the thing costs
local LEAST = 50

-- Anything that is worn, the parts of guns, and magazines. Not the secure container:
-- it's never lost.
function Insurance.covers(id: string): boolean
	local def = Items.get(id)
	if def == nil or table.find(def.slots, "secure" :: Items.Slot) then
		return false
	end
	return #def.slots > 0 or def.magazine ~= nil or def.part ~= nil
end

function Insurance.price(id: string): number
	local def = Items.get(id)
	return if def then math.max(LEAST, math.ceil(def.price * SHARE)) else 0
end

-- Things in the secure container and the special slots don't count, they come home anyway. Neither
-- does the free start gear, unless it's asked for with `free`. `whole` is what a thing is fitted to, or the thing itself.
local function each(person: Item, visit: (item: Item, whole: Item) -> (), free: boolean?)
	local function look(item: Item, whole: Item)
		if (item.issued == true) == (free == true) and Insurance.covers(item.id) then
			visit(item, whole)
		end
		for _, part in item.parts or {} do
			look(part, whole)
		end
		for _, grid in item.grids or {} do
			for _, placed in grid do
				look(placed.item, placed.item)
			end
		end
	end
	for slot, item in person.parts or {} do
		if not table.find(Inventory.KEPT, slot) then
			look(item, item)
		end
	end
	for _, grid in person.grids or {} do
		for _, placed in grid do
			look(placed.item, placed.item)
		end
	end
end

function Insurance.rows(person: Item, owner: number): { Row }
	local byId: { [string]: Row } = {}
	local rows: { Row } = {}
	local seen: { [Item]: "open" | "insured" } = {}
	each(person, function(item, whole)
		local row = byId[whole.id]
		if row == nil then
			row = { id = whole.id, open = 0, insured = 0, price = 0, worth = 0, look = Shown.of(whole) }
			byId[whole.id] = row
			table.insert(rows, row)
		end
		local def = Items.get(item.id)
		row.worth += if def then def.price else 0
		local open = item.insured ~= owner
		if open then
			row.price += Insurance.price(item.id)
		end
		if seen[whole] == nil then
			seen[whole] = if open then "open" else "insured"
			row[if open then "open" else "insured"] += 1
		elseif open and seen[whole] == "insured" then
			seen[whole] = "open"
			row.insured -= 1
			row.open += 1
		end
	end)
	table.sort(rows, function(a: Row, b: Row): boolean
		return if a.worth == b.worth then a.id < b.id else a.worth > b.worth
	end)
	return rows
end

-- What is carried of the free gear, each kind once: nobody insures that.
function Insurance.free(person: Item): { { id: string, look: string?, count: number } }
	local list: { { id: string, look: string?, count: number } } = {}
	local byId: { [string]: { id: string, look: string?, count: number } } = {}
	each(person, function(item, whole)
		if item ~= whole then
			return
		elseif byId[item.id] then
			byId[item.id].count += 1
			return
		end
		byId[item.id] = { id = item.id, look = Shown.of(item), count = 1 }
		table.insert(list, byId[item.id])
	end, true)
	return list
end

-- The things that would be insured: these lines of the list, or everything without any.
function Insurance.open(person: Item, owner: number, ids: { string }?): ({ Item }, number)
	local list: { Item }, price = {}, 0
	each(person, function(item, whole)
		if item.insured ~= owner and (ids == nil or table.find(ids, whole.id)) then
			table.insert(list, item)
			price += Insurance.price(item.id)
		end
	end)
	return list, price
end

-- Everything of this owner that is insured on a person going into a raid.
function Insurance.covered(person: Item, owner: number): { Item }
	local list: { Item } = {}
	each(person, function(item)
		if item.insured == owner then
			table.insert(list, item)
		end
	end)
	return list
end

-- What comes back for the things that weren't brought home. Bags and magazines
-- come back empty, and a gun with only the insured parts on it.
function Insurance.lost(covered: { Item }, kept: Item, gone: { [string]: boolean }): { Item }
	local coming: { [string]: Item } = {}
	for _, item in covered do
		if not gone[item.uid] and not Inventory.contains(kept, item.uid) then
			coming[item.uid] = item
		end
	end
	local fitted: { [string]: boolean } = {}
	local function empty(item: Item): Item
		local copy = Inventory.copy(item)
		copy.insured, copy.found, copy.chamber = nil, nil, nil
		copy.rounds = if copy.rounds then {} else nil
		copy.freeRounds = nil
		for i in copy.grids or {} do
			(copy.grids :: any)[i] = {}
		end
		local parts: { [string]: Item } = {}
		for slot, part in item.parts or {} do
			if coming[part.uid] then
				fitted[part.uid] = true
				parts[slot] = empty(part)
			end
		end
		copy.parts = if item.parts then parts else nil
		return copy
	end
	local made: { { uid: string, item: Item } } = {}
	for _, item in covered do
		if coming[item.uid] then
			table.insert(made, { uid = item.uid, item = empty(item) })
		end
	end
	local list: { Item } = {}
	for _, one in made do
		if not fitted[one.uid] then
			table.insert(list, one.item)
		end
	end
	return list
end

-- Someone brought these out: insured things of others, by owner. They belong
-- to the finder now.
function Insurance.takeOver(person: Item, finder: number): { [number]: { string } }
	local owners: { [number]: { string } } = {}
	Inventory.walk(person, function(item)
		local owner = item.insured
		if owner and owner ~= finder then
			owners[owner] = owners[owner] or {}
			table.insert(owners[owner], item.uid)
			item.insured = nil
		end
		return false
	end)
	return owners
end

return Insurance
