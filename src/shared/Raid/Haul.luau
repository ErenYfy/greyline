--!strict
-- What somebody found in a raid and brought out, most valuable first. A gun and
-- what is built onto it are one thing, what lies in a bag is counted by itself.
local Inventory = require("../Inventory")
local Items = require("../Items")
local Written = require("../Gunsmith/Written")

export type Find = {
	id: string,
	count: number,
	worth: number,
	look: string?, -- what a gun has on it (Gunsmith/Written)
}

local Haul = {}

local function value(item: Items.Item): number
	local def = Items.get(item.id)
	return if item.found and def then def.price * Inventory.count(item) else 0
end

function Haul.of(person: Items.Item): { Find }
	local byId: { [string]: Find } = {}
	local list: { Find } = {}
	local function visit(item: Items.Item, into: Find?)
		local find: Find? = into
		if item.found and find == nil and Items.get(item.id) then
			find = byId[item.id]
			if find == nil then
				local new: Find = { id = item.id, count = 0, worth = 0 }
				if item.parts then
					new.look = Written.write(item)
				end
				byId[item.id], find = new, new
				table.insert(list, new)
			end
			(find :: Find).count += Inventory.count(item)
		end
		if find then
			find.worth += value(item)
		end
		for _, part in item.parts or {} do
			visit(part, find)
		end
		for _, grid in item.grids or {} do
			for _, placed in grid do
				visit(placed.item, nil)
			end
		end
	end
	visit(person, nil)
	for _, find in list do
		find.worth = math.floor(find.worth)
	end
	table.sort(list, function(a: Find, b: Find): boolean
		return if a.worth == b.worth then a.id < b.id else a.worth > b.worth
	end)
	return list
end

-- For a table that would stay empty: what somebody carries in pockets, rig and
-- bag, most valuable first, each kind once.
function Haul.carried(person: Items.Item): { Find }
	local list: { Find } = {}
	local seen: { [string]: boolean } = {}
	Inventory.walk(person, function(item)
		for _, grid in item.grids or {} do
			for _, placed in grid do
				local def = Items.get(placed.item.id)
				if def and not seen[def.id] then
					seen[def.id] = true
					local look = if placed.item.parts then Written.write(placed.item) else nil
					table.insert(list, { id = def.id, count = 1, worth = def.price, look = look })
				end
			end
		end
		return false
	end)
	table.sort(list, function(a: Find, b: Find): boolean
		return if a.worth == b.worth then a.id < b.id else a.worth > b.worth
	end)
	return list
end

function Haul.worth(list: { Find }): number
	local worth = 0
	for _, find in list do
		worth += find.worth
	end
	return worth
end

return Haul
