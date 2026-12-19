--!strict
-- Locks and the keys that open them. Pure module (runs under Lune tests).
-- A lock id names one door or stash in the raid; each lock needs one key kind.
-- Keys wear out: every unlock spends one use, and a key with no uses left is gone.

local Items = require("./Items")
local Types = require("./Types")

type GridState = Types.GridState
type ItemInstance = Types.ItemInstance

export type LockDef = {
	key: string, -- item id of the key that opens it
	name: string, -- shown on the prompt and in messages
}

local LOCKS: { [string]: LockDef } = {
	-- Doors
	factory_lab = { key = "key_factory_lab", name = "Factory lab room" },
	yard_office = { key = "key_yard_office", name = "Yard office" },
	apartment_3b = { key = "key_apartment_3b", name = "Apartment 3B" },
	-- Stashes (each opened by the key of the area it is hidden in)
	stash_factory_stores = { key = "key_factory_lab", name = "Locked stash" },
	stash_warehouse_c = { key = "key_yard_office", name = "Locked stash" },
	stash_block_5 = { key = "key_apartment_3b", name = "Locked stash" },
	-- Town stashes: one per key, each in the building its key is named for.
	stash_pharmacy = { key = "key_pharmacy_back", name = "Pharmacy back room cabinet" },
	stash_depot_desk = { key = "key_depot_desk", name = "Depot foreman's desk" },
	stash_town_archive = { key = "key_town_archive", name = "Town hall archive safe" },
	stash_garage_locker = { key = "key_garage_locker", name = "Garage tool locker" },
	stash_sawmill_shed = { key = "key_sawmill_shed", name = "Sawmill shed chest" },
	stash_dock_cage = { key = "key_dock_cage", name = "Dock storage cage" },
}
for _, def in LOCKS do
	table.freeze(def)
end
table.freeze(LOCKS)

local Keys = {}

function Keys.get(lockId: string): LockDef?
	return LOCKS[lockId]
end

function Keys.all(): { [string]: LockDef }
	return LOCKS
end

-- Unlocks left on a key item (nil = unlimited).
function Keys.usesLeft(item: ItemInstance): number?
	local def = Items.get(item.defId)
	if def == nil or def.keyUses == nil then
		return nil
	end
	return item.usesLeft or def.keyUses
end

-- Spend one use. Returns true when the key is used up and must be removed.
function Keys.spend(item: ItemInstance): boolean
	local left = Keys.usesLeft(item)
	if left == nil then
		return false
	end
	left -= 1
	item.usesLeft = math.max(0, left)
	return left <= 0
end

-- First item of `defId` in the given grids (in order), with the grid it sits in.
function Keys.find(grids: { GridState }, defId: string): (ItemInstance?, GridState?)
	for _, grid in grids do
		-- Lowest uses first, so a worn copy is spent before a fresh one.
		local best: ItemInstance? = nil
		for _, entry in grid.entries do
			local item = entry.item
			if item.defId == defId then
				if best == nil or (Keys.usesLeft(item) or math.huge) < (Keys.usesLeft(best) or math.huge) then
					best = item
				end
			end
		end
		if best ~= nil then
			return best, grid
		end
	end
	return nil, nil
end

return table.freeze(Keys)
