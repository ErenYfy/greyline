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
-- another item: somebody carried them out of the raid.
function Parcels.without(parcels: { Parcel }, uids: { [string]: boolean })
	local function strip(item: Item)
		for slot, part in item.parts or {} do
			if uids[part.uid] then
				(item.parts :: { [string]: Item })[slot] = nil
			else
				strip(part)
			end
		end
	end
	for _, parcel in parcels do
		if parcel.from == "insurance" then
			for i = #parcel.items, 1, -1 do
				if uids[parcel.items[i].uid] then
					-- What was on it may still come back.
					local gone = table.remove(parcel.items, i) :: Item
					for _, part in gone.parts or {} do
						table.insert(parcel.items, part)
					end
				end
			end
			for i = #parcel.items, 1, -1 do
				if uids[parcel.items[i].uid] then
					table.remove(parcel.items, i)
				else
					strip(parcel.items[i])
				end
			end
		end
	end
end

-- Puts what fits into the stash. Returns how many things are left, or nil when
-- there is nothing to collect.
function Parcels.collect(
	parcels: { Parcel },
	id: string,
	stash: Item,
	now: number,
	newUid: () -> string
): number?
	for i, parcel in parcels do
		if parcel.id == id and now >= parcel.at and now < parcel.till then
			local left: { Item } = {}
			for _, item in parcel.items do
				if Items.get(item.id) == nil then
					continue -- it isn't in the game any more
				end
				for _, loose in Inventory.repair(item) do
					if Items.get(loose.id) then
						table.insert(left, loose)
					end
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
