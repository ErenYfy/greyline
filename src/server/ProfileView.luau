--!strict
-- Builds the copies of profile data that are sent to their owner.
-- Remote events serialize at send time, so the client never holds live tables.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Items = require(ReplicatedStorage.Shared.Items)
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
	-- How many quick keys (from "4") the worn pouches open (GearMods).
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

-- A worn shell as the client sees it: no grid of its own (sent as a
-- container) and fitted pouches without their grids (sent as "gear:" containers).
local function viewShell(item: Types.ItemInstance): Types.ItemInstance
	local copy = table.clone(item)
	copy.contents = nil
	local mods = item.mods
	if mods ~= nil and Weapons.get(item.defId) == nil then
		local parts: { [string]: Types.ItemInstance } = {}
		for slot, part in mods do
			if part.contents ~= nil then
				local p = table.clone(part)
				p.contents = nil
				parts[slot] = p
			else
				parts[slot] = part
			end
		end
		copy.mods = parts
	end
	return copy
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
		elseif id == "gear" then
			-- One small grid per fitted pouch on worn gear.
			for _, pouch in GearMods.pouchGrids(data.loadout :: any) do
				local def = Items.get(pouch.part.defId)
				local name = if def then string.upper(def.shortName) else pouch.part.defId
				table.insert(containers, {
					id = pouch.id,
					title = `{string.upper(pouch.equipSlot)} {string.upper(pouch.slot)}: {name}`,
					grid = viewGrid(pouch.grid),
				})
			end
		end
	end
	local slots: { [string]: Types.ItemInstance } = {}
	for _, slot in EquipSlots.LIST do
		local item: Types.ItemInstance? = (data.loadout :: any)[slot]
		if item ~= nil then
			if item.contents ~= nil or GearMods.isShell(item.defId) then
				slots[slot] = viewShell(item)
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
