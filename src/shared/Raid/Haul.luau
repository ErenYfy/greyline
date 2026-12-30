--!strict
-- What somebody found in a raid and brought out, or lost and kept when they died,
-- most valuable first. A gun and what is built onto it are one thing, what lies
-- in a bag is counted by itself.
local Insurance = require("../Economy/Insurance")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Written = require("../Gunsmith/Written")

export type Find = {
	id: string,
	count: number,
	worth: number,
	look: string?, -- what a gun has on it (Gunsmith/Written)
}

-- After dying. Free gear is worth nothing: there is always more of it.
export type Loss = {
	gone: { Find },
	insured: { Find }, -- comes back in a parcel unless somebody else carries it out
	kept: { Find }, -- from the secure container and the special slots
}

local Haul = {}

-- Everything in and on these that `wanted` says yes to.
local function collect(from: { Items.Item }, wanted: (item: Items.Item) -> boolean): { Find }
	local byId: { [string]: Find } = {}
	local list: { Find } = {}
	local function visit(item: Items.Item, into: Find?)
		local find: Find? = into
		local def = Items.get(item.id)
		local counts = def ~= nil and wanted(item)
		if counts and find == nil then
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
		if find and counts and def and not item.issued then
			find.worth += def.price * Inventory.count(item)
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
	for _, item in from do
		visit(item, nil)
	end
	for _, find in list do
		find.worth = math.floor(find.worth)
	end
	table.sort(list, function(a: Find, b: Find): boolean
		return if a.worth == b.worth then a.id < b.id else a.worth > b.worth
	end)
	return list
end

function Haul.of(person: Items.Item): { Find }
	return collect({ person }, function(item)
		return item.found == true
	end)
end

-- What dying with all this means, asked before the body is made of it.
function Haul.loss(person: Items.Item, owner: number): Loss
	local worn: { [string]: Items.Item } = person.parts or {}
	local safe: { Items.Item } = {}
	local stays: { [string]: boolean } = {}
	for _, slot in Inventory.KEPT do
		local item = worn[slot]
		if item then
			table.insert(safe, item)
			Inventory.walk(item, function(inner)
				stays[inner.uid] = true
				return false
			end)
		end
	end
	local covered: { [string]: boolean } = {}
	for _, item in Insurance.covered(person, owner) do
		covered[item.uid] = true
	end
	return {
		gone = collect({ person }, function(item)
			return not stays[item.uid] and not covered[item.uid]
		end),
		insured = collect({ person }, function(item)
			return covered[item.uid] == true
		end),
		-- The container itself never leaves them, so it is no news.
		kept = collect(safe, function(item)
			return item ~= worn.secure
		end),
	}
end

function Haul.worth(list: { Find }): number
	local worth = 0
	for _, find in list do
		worth += find.worth
	end
	return worth
end

return Haul
