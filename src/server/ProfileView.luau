--!strict
-- Builds the copies of profile data that are sent to their owner.
-- Remote events serialize at send time, so the client never holds live tables.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Types = require(ReplicatedStorage.Shared.Types)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local ProfileTemplate = require(script.Parent.ProfileTemplate)

export type ContainerView = { id: string, title: string, grid: Types.GridState }

export type InventoryView = {
	marks: number,
	level: number,
	-- Keyed by equip slot name. Bags and rigs are sent without contents; their
	-- grids come as the "backpack" and "rig" containers instead.
	slots: { [string]: Types.ItemInstance },
	quickSlots: { [string]: string },
	-- How many quick keys (from "4") are open: always all of them (GearMods).
	quickSlotCount: number,
	containers: { ContainerView },
}

local ProfileView = {}

-- Weapons are sent as copies with their condition filled in for the client:
-- `durability` (0-100, rounded to 0.1, nil = 100 in storage), the selected
-- `fireMode` (default = the weapon's first mode), `malfunction`, and `mods`
-- (the part tree: slot name -> part item, each part with its own `mods`;
-- serialized whole at send time). `heat` is server-only and left out. Anything holding a
-- weapon (a grid, a bag's contents) is copied too; everything else is sent as is.
local viewGrid: (grid: Types.GridState) -> Types.GridState

local function viewItem(item: Types.ItemInstance): Types.ItemInstance
	local stats = Weapons.get(item.defId)
	local contents = item.contents
	if stats == nil and contents == nil then
		return item
	end
	local copy = table.clone(item)
	if contents ~= nil then
		copy.contents = viewGrid(contents)
	end
	if stats ~= nil then
		copy.durability = math.floor((item.durability or 100) * 10 + 0.5) / 10
		copy.fireMode = if item.fireMode ~= nil and table.find(stats.fireModes, item.fireMode) ~= nil
			then item.fireMode
			else stats.fireModes[1]
		copy.heat = nil
		local mods = item.mods
		if mods ~= nil then
			copy.mods = table.clone(mods)
		end
	end
	return copy
end

function viewGrid(grid: Types.GridState): Types.GridState
	local entries: { [string]: Types.GridEntry } = {}
	for uid, entry in grid.entries do
		local item = viewItem(entry.item)
		entries[uid] = if item == entry.item then entry else { item = item, placement = entry.placement }
	end
	return { width = grid.width, height = grid.height, entries = entries }
end

-- One item as the client sees it (weapons with their condition filled in).
ProfileView.item = viewItem
ProfileView.grid = viewGrid

-- `ids` lists the player containers this place shows, in display order.
function ProfileView.inventory(data: ProfileTemplate.ProfileData, ids: { string }): InventoryView
	local containers: { ContainerView } = {}
	for _, id in ids do
		if id == "stash" then
			table.insert(containers, { id = id, title = "STASH", grid = viewGrid(data.stash) })
		elseif id == "pockets" then
			table.insert(containers, { id = id, title = "POCKETS", grid = viewGrid(data.loadout.pockets) })
		elseif id == "secure" then
			table.insert(containers, { id = id, title = "SECURE CONTAINER", grid = viewGrid(data.secure) })
		elseif id == "backpack" then
			local pack = data.loadout.backpack
			if pack ~= nil and pack.contents ~= nil then
				table.insert(containers, { id = id, title = "BACKPACK", grid = viewGrid(pack.contents) })
			end
		elseif id == "rig" then
			local rig = data.loadout.rig
			if rig ~= nil and rig.contents ~= nil then
				table.insert(containers, { id = id, title = "CHEST RIG", grid = viewGrid(rig.contents) })
			end
		end
	end
	local slots: { [string]: Types.ItemInstance } = {}
	for _, slot in EquipSlots.LIST do
		local item: Types.ItemInstance? = (data.loadout :: any)[slot]
		if item ~= nil then
			if item.contents ~= nil then
				local copy = table.clone(item)
				copy.contents = nil
				slots[slot] = copy
			else
				slots[slot] = viewItem(item)
			end
		end
	end
	return {
		marks = data.marks,
		level = data.level,
		slots = slots,
		quickSlots = data.loadout.quickSlots,
		quickSlotCount = GearMods.quickSlotCount(data.loadout :: any),
		containers = containers,
	}
end

return ProfileView
