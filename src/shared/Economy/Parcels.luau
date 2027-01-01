--!strict
-- Things on their way to a player: insured gear, money from the market, what a
-- drifter run brought. They
-- wait to be collected into the stash, and are thrown away after a while.
local Inventory = require("../Inventory")
local Items = require("../Items")

type Item = Items.Item

export type From = "insurance" | "market" | "drifter" | "stash" | "mate"

export type Parcel = {
	id: string,
	from: From,
	at: number, -- Unix time it arrives
	till: number, -- and is gone again
	items: { Item },
	who: string?, -- the mate who sent it
}

local Parcels = {}

local WAITS = 3 * 86400 -- seconds a parcel can be collected
local OWN = 30 * 86400 -- and one with things from their own stash

function Parcels.new(from: From, items: { Item }, at: number, uid: string): Parcel
	return {
		id = uid,
		from = from,
		at = at,
		till = at + (if from == "stash" then OWN else WAITS),
		items = items,
	}
end

function Parcels.tidy(parcels: { Parcel }, now: number)
	for i = #parcels, 1, -1 do
		if #parcels[i].items == 0 or now >= parcels[i].till then
			table.remove(parcels, i)
		end
	end
end

-- Takes these things out of the insurance parcels, also when they sit on
-- another item: somebody carried them out of the raid. What was fitted to them
-- and wasn't taken still comes back.
function Parcels.without(parcels: { Parcel }, uids: { [string]: boolean })
	for _, parcel in parcels do
		if parcel.from ~= "insurance" then
			continue
		end
		local left: { Item } = {}
		local function keep(item: Item)
			local gone = uids[item.uid]
			if not gone then
				table.insert(left, item)
			end
			local function off(on: Item, taken: boolean?)
				for slot, part in table.clone(on.parts or {}) do
					if taken or uids[part.uid] then
						(on.parts :: { [string]: Item })[slot] = nil
						keep(part)
					else
						off(part)
					end
				end
			end
			off(item, gone)
		end
		for _, item in parcel.items do
			keep(item)
		end
		parcel.items = left
	end
end

-- Puts what fits into the stash. Returns how many things are left, or nil when
-- there is nothing to collect. Kinds this version of the game doesn't have go to
-- `unknown`, and what was in them is still there.
function Parcels.collect(
	parcels: { Parcel },
	id: string,
	stash: Item,
	now: number,
	newUid: () -> string,
	unknown: { Item }?
): number?
	for i, parcel in parcels do
		if parcel.id == id and now >= parcel.at and now < parcel.till then
			local left: { Item } = {}
			local all = table.clone(parcel.items)
			local at = 0
			while at < #all do
				at += 1
				local item = all[at]
				if Items.get(item.id) == nil then
					for _, inner in Inventory.within(item) do
						table.insert(all, inner)
					end
					item.parts, item.grids = nil, nil
					if unknown then
						table.insert(unknown, item)
					end
					continue
				end
				for _, loose in Inventory.repair(item, newUid) do
					table.insert(all, loose)
				end
				Inventory.walk(item, function(inner)
					inner.uid = newUid()
					return false
				end)
				local over = Inventory.add(stash, item)
				if over then
					table.insert(left, over)
				end
			end
			parcel.items = left
			if #left == 0 then
				table.remove(parcels, i)
			end
			return #left
		end
	end
	return nil
end

return Parcels
