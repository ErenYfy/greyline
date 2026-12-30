--!strict
-- What can be insured, what it costs, and what comes back after a raid.
local Inventory = require("../Inventory")
local Items = require("../Items")

type Item = Items.Item

-- Things of one kind that are carried, for the list on the screen.
export type Row = { id: string, open: number, insured: number, price: number }

local Insurance = {}

Insurance.TAKES = 3 * 3600 -- seconds until lost gear is back
local SHARE = 0.12 -- of what the thing costs
local LEAST = 50

-- Anything that is worn or fitted, and magazines. Not the secure container:
-- it's never lost.
function Insurance.covers(id: string): boolean
	local def = Items.get(id)
	if def == nil or table.find(def.slots, "secure" :: Items.Slot) then
		return false
	end
	return #def.slots > 0 or def.magazine ~= nil
end

function Insurance.price(id: string): number
	local def = Items.get(id)
	return if def then math.max(LEAST, math.ceil(def.price * SHARE)) else 0
end

-- Things in the secure container and the special slots don't count, they come home anyway. Neither
-- does the free start gear.
local function each(person: Item, visit: (item: Item) -> ())
	local safe: { [string]: boolean } = {}
	local worn: { [string]: Item } = person.parts or {}
	for _, slot in Inventory.KEPT do
		if worn[slot] then
			Inventory.walk(worn[slot], function(item)
				safe[item.uid] = true
				return false
			end)
		end
	end
	Inventory.walk(person, function(item)
		if not safe[item.uid] and not item.issued and Insurance.covers(item.id) then
			visit(item)
		end
		return false
	end)
end

function Insurance.rows(person: Item, owner: number): { Row }
	local byId: { [string]: Row } = {}
	local rows: { Row } = {}
	each(person, function(item)
		local row = byId[item.id]
		if row == nil then
			row = { id = item.id, open = 0, insured = 0, price = 0 }
			byId[item.id] = row
			table.insert(rows, row)
		end
		if item.insured == owner then
			row.insured += 1
		else
			row.open += 1
			row.price += Insurance.price(item.id)
		end
	end)
	table.sort(rows, function(a: Row, b: Row): boolean
		local one, two = Insurance.price(a.id), Insurance.price(b.id)
		return if one == two then a.id < b.id else one > two
	end)
	return rows
end

-- The things that would be insured: these kinds, or everything without any.
function Insurance.open(person: Item, owner: number, ids: { string }?): ({ Item }, number)
	local list: { Item }, price = {}, 0
	each(person, function(item)
		if item.insured ~= owner and (ids == nil or table.find(ids, item.id)) then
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
