--!strict
-- Server-side item moves between a player's containers. Every client
-- inventory action ends up here, and every rule is checked here.
--
-- Container ids:
--   "stash", "pockets", "secure", "backpack" / "rig" (the equipped bag's or rig's grid)
--   "slot:<EquipSlots.LIST entry>": primary, primary2, holster, melee, helmet,
--   headset, faceCover, eyewear, armor, armband, rig, belt, backpack
--   "gear:<equipSlot>/<slot>" (a pouch fitted on worn gear, GearMods; allowed
--   when the place allows "gear")
--   "world:<id>" (crates and bodies in a raid; resolved by the caller)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmorSlots = require(ReplicatedStorage.Shared.ArmorSlots)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Types = require(ReplicatedStorage.Shared.Types)
local ProfileTemplate = require(script.Parent.ProfileTemplate)

type GridState = Types.GridState
type ItemInstance = Types.ItemInstance
type Placement = Types.Placement
type ProfileData = ProfileTemplate.ProfileData

export type Context = {
	-- Which player-owned container ids this place allows.
	allowed: { [string]: boolean },
	-- Resolves "world:<id>" to a grid the player may reach, or nil.
	world: ((id: string) -> GridState?)?,
	-- Called when an item moves from a world container into a player's container.
	onLooted: ((item: ItemInstance) -> ())?,
	-- World containers: may this player take or move this item? (Items not yet
	-- found by searching are refused.) `worldId` is the id without "world:".
	canTake: ((worldId: string, uid: string) -> boolean)?,
	-- Called when an item lands in a world container (the player who put it there has seen it).
	onPut: ((worldId: string, item: ItemInstance) -> ())?,
}

type Ref =
	{ kind: "grid", id: string, grid: GridState, isWorld: boolean }
	| { kind: "slot", id: string, slot: Types.EquipSlot }

local Inventory = {}

local SLOT_LIST: { Types.EquipSlot } = EquipSlots.LIST
Inventory.SLOTS = table.freeze(table.clone(SLOT_LIST))

local SLOTS: { [string]: Types.EquipSlot } = {}
for _, slot in SLOT_LIST do
	SLOTS[`slot:{slot}`] = slot
end

-- Grids that may hold a container item (one with its own contents).
local CONTAINER_OK: { [string]: boolean } = { stash = true }

local function getSlot(data: ProfileData, slot: Types.EquipSlot): ItemInstance?
	return (data.loadout :: any)[slot]
end

local function setSlot(data: ProfileData, slot: Types.EquipSlot, item: ItemInstance?)
	(data.loadout :: any)[slot] = item
end

Inventory.getSlot = getSlot
Inventory.setSlot = setSlot

local function resolve(data: ProfileData, ctx: Context, id: string): Ref?
	local slot = SLOTS[id]
	if slot ~= nil then
		if not ctx.allowed[id] then
			return nil
		end
		return { kind = "slot", id = id, slot = slot }
	end
	if string.sub(id, 1, 6) == "world:" then
		if ctx.world == nil then
			return nil
		end
		local grid = ctx.world(string.sub(id, 7))
		if grid == nil then
			return nil
		end
		return { kind = "grid", id = id, grid = grid, isWorld = true }
	end
	if string.sub(id, 1, #GearMods.GRID_PREFIX) == GearMods.GRID_PREFIX then
		local pouch = if ctx.allowed.gear then GearMods.pouchGrid(data.loadout :: any, id) else nil
		return if pouch then { kind = "grid", id = id, grid = pouch, isWorld = false } else nil
	end
	if not ctx.allowed[id] then
		return nil
	end
	if id == "stash" then
		return { kind = "grid", id = id, grid = data.stash, isWorld = false }
	elseif id == "pockets" then
		return { kind = "grid", id = id, grid = data.loadout.pockets, isWorld = false }
	elseif id == "secure" then
		return { kind = "grid", id = id, grid = data.secure, isWorld = false }
	elseif id == "backpack" or id == "rig" then
		local holder = if id == "backpack" then data.loadout.backpack else data.loadout.rig
		if holder == nil or holder.contents == nil then
			return nil
		end
		return { kind = "grid", id = id, grid = holder.contents, isWorld = false }
	end
	return nil
end

local function slotAccepts(slot: Types.EquipSlot, def: Types.ItemDef): boolean
	return EquipSlots.accepts(slot, def)
end

local function gridAccepts(ref: Ref, item: ItemInstance, def: Types.ItemDef): boolean
	if item.contents ~= nil or def.category == "Backpack" or GearMods.holdsGrids(item) then
		-- Bags only go in the stash, the backpack slot, or a world container
		-- (stops "a backpack full of loot inside the secure container").
		return ref.kind == "grid" and (ref.isWorld or CONTAINER_OK[ref.id] == true)
	end
	return true
end

local function take(data: ProfileData, ref: Ref, uid: string): (ItemInstance?, Placement?)
	if ref.kind == "slot" then
		local item = getSlot(data, ref.slot)
		if item == nil or item.uid ~= uid then
			return nil, nil
		end
		setSlot(data, ref.slot, nil)
		return item, nil
	end
	local entry = ref.grid.entries[uid]
	if entry == nil then
		return nil, nil
	end
	local placement = entry.placement
	Grid.remove(ref.grid, uid)
	return entry.item, placement
end

-- `restoring` skips the armor/rig and helmet/face pairing rules: putting an item back where it
-- just was must always work.
local function put(
	data: ProfileData,
	ref: Ref,
	item: ItemInstance,
	placement: Placement?,
	restoring: boolean?
): (boolean, string?)
	local def = Items.get(item.defId)
	if def == nil then
		return false, nil
	end
	if ref.kind == "slot" then
		if getSlot(data, ref.slot) ~= nil or not slotAccepts(ref.slot, def) then
			return false, nil
		end
		if not restoring then
			-- Armored rigs fill the body armor slot too (ArmorSlots).
			local ok, reason = ArmorSlots.canEquip(ref.slot, def, data.loadout)
			if not ok then
				return false, reason
			end
			-- Helmets with a face piece close the face cover / eyewear slots.
			ok, reason = EquipSlots.canEquip(ref.slot, def, data.loadout :: any, Items.get, item)
			if not ok then
				return false, reason
			end
		end
		setSlot(data, ref.slot, item)
		return true, nil
	end
	if not gridAccepts(ref, item, def) then
		return false, nil
	end
	if placement ~= nil then
		return Grid.place(ref.grid, item, placement), nil
	end
	return Grid.autoPlace(ref.grid, item) ~= nil, nil
end

-- Move one item. `placement` nil means "first free spot".
-- On refusal the second value may hold a reason the player can read.
function Inventory.transfer(
	data: ProfileData,
	ctx: Context,
	uid: string,
	fromId: string,
	toId: string,
	placement: Placement?
): (boolean, string?)
	local from = resolve(data, ctx, fromId)
	local to = resolve(data, ctx, toId)
	if from == nil or to == nil then
		return false, nil
	end
	if from.kind == "grid" and from.isWorld and ctx.canTake ~= nil then
		if not ctx.canTake(string.sub(fromId, 7), uid) then
			return false, nil
		end
	end
	-- Same grid: a plain move.
	if from.kind == "grid" and to.kind == "grid" and from.grid == to.grid then
		if placement == nil then
			return false, nil
		end
		return Grid.move(from.grid, uid, placement), nil
	end
	-- A bag or rig cannot go inside itself.
	if (toId == "backpack" and fromId == "slot:backpack") or (toId == "rig" and fromId == "slot:rig") then
		return false, nil
	end
	-- Primary onto the other primary slot while both are filled: trade places.
	if from.kind == "slot" and to.kind == "slot" and EquipSlots.canSwap(from.slot, to.slot) then
		local moving = getSlot(data, from.slot)
		if moving == nil or moving.uid ~= uid then
			return false, nil
		end
		if getSlot(data, to.slot) ~= nil then
			return EquipSlots.swap(data.loadout :: any, from.slot, to.slot, Items.get), nil
		end
	end
	local item, oldPlacement = take(data, from, uid)
	if item == nil then
		return false, nil
	end
	local placed, reason = put(data, to, item, placement)
	if placed then
		local fromWorld = from.kind == "grid" and from.isWorld
		local toWorld = to.kind == "grid" and to.isWorld
		if fromWorld and not toWorld and ctx.onLooted then
			ctx.onLooted(item)
		end
		if toWorld and ctx.onPut then
			ctx.onPut(string.sub(toId, 7), item)
		end
		return true, nil
	end
	-- Undo: put the item back exactly where it was.
	local restored = put(data, from, item, oldPlacement, true)
	assert(restored, "inventory restore failed")
	return false, reason
end

-- Quick move (double-click / shift-click): try each target in order and
-- stop at the first that takes the item. Returns the target that took it, or
-- false and the first readable refusal reason (e.g. the armor/rig slot rule)
-- so the player learns why nothing moved.
function Inventory.quickMove(
	data: ProfileData,
	ctx: Context,
	uid: string,
	fromId: string,
	targets: { string }
): (boolean, string?, string?)
	local firstReason: string? = nil
	for _, toId in targets do
		if toId ~= fromId then
			local ok, reason = Inventory.transfer(data, ctx, uid, fromId, toId, nil)
			if ok then
				return true, toId, nil
			end
			if firstReason == nil then
				firstReason = reason
			end
		end
	end
	return false, nil, firstReason
end

-- A player-owned grid by container id ("stash", "pockets", "secure", "rig",
-- "backpack", "gear:<equipSlot>/<slot>"); nil for slots, world containers
-- and missing bags or pouches.
function Inventory.gridFor(data: ProfileData, id: string): GridState?
	if string.sub(id, 1, #GearMods.GRID_PREFIX) == GearMods.GRID_PREFIX then
		return GearMods.pouchGrid(data.loadout :: any, id)
	end
	if id == "stash" then
		return data.stash
	elseif id == "pockets" then
		return data.loadout.pockets
	elseif id == "secure" then
		return data.secure
	elseif id == "rig" or id == "backpack" then
		local holder = if id == "rig" then data.loadout.rig else data.loadout.backpack
		return if holder then holder.contents else nil
	end
	return nil
end

-- Is container id `id` one of `ids` (a place's list)? "gear" in the list
-- stands for every worn pouch grid ("gear:rig/LeftChest").
function Inventory.allows(ids: { string }, id: string): boolean
	if table.find(ids, id) ~= nil then
		return true
	end
	return string.sub(id, 1, #GearMods.GRID_PREFIX) == GearMods.GRID_PREFIX and table.find(ids, "gear") ~= nil
end

-- `ids` with "gear" replaced by the ids of the pouch grids worn right now.
function Inventory.expandIds(data: ProfileData, ids: { string }): { string }
	local out: { string } = {}
	for _, id in ids do
		if id == "gear" then
			for _, pouch in GearMods.pouchGrids(data.loadout :: any) do
				table.insert(out, pouch.id)
			end
		else
			table.insert(out, id)
		end
	end
	return out
end

-- Grids the player carries on their body, in the order ammo and meds are
-- taken from: rig, worn pouches, pockets, backpack.
function Inventory.carriedGrids(data: ProfileData): { { id: string, grid: GridState } }
	local list = {}
	local rig = data.loadout.rig
	if rig ~= nil and rig.contents ~= nil then
		table.insert(list, { id = "rig", grid = rig.contents })
	end
	for _, pouch in GearMods.pouchGrids(data.loadout :: any) do
		table.insert(list, { id = pouch.id, grid = pouch.grid })
	end
	table.insert(list, { id = "pockets", grid = data.loadout.pockets })
	local pack = data.loadout.backpack
	if pack ~= nil and pack.contents ~= nil then
		table.insert(list, { id = "backpack", grid = pack.contents })
	end
	return list
end

-- Every item the player carries into a raid (not the secure container).
-- Items inside the rig and backpack travel with those items.
function Inventory.carried(data: ProfileData): { ItemInstance }
	local list = EquipSlots.items(data.loadout :: any)
	for _, entry in data.loadout.pockets.entries do
		table.insert(list, entry.item)
	end
	return list
end

-- Death: strip everything carried (secure container stays). Returns what was lost.
function Inventory.stripCarried(data: ProfileData): { ItemInstance }
	local lost = Inventory.carried(data)
	EquipSlots.strip(data.loadout :: any)
	data.loadout.pockets.entries = {}
	data.loadout.quickSlots = {}
	return lost
end

-- Finds an item by uid anywhere the player can reach without opening the stash:
-- equipment slots, rig, pockets, backpack and secure container.
-- Returns the item and its container id ("slot:<name>" for slots).
function Inventory.findOnPlayer(data: ProfileData, uid: string): (ItemInstance?, string?)
	for _, slot in SLOT_LIST do
		local item = getSlot(data, slot)
		if item ~= nil and item.uid == uid then
			return item, `slot:{slot}`
		end
	end
	for _, holder in Inventory.carriedGrids(data) do
		local entry = holder.grid.entries[uid]
		if entry ~= nil then
			return entry.item, holder.id
		end
	end
	local entry = data.secure.entries[uid]
	if entry ~= nil then
		return entry.item, "secure"
	end
	return nil, nil
end

-- Removes an item found by findOnPlayer. Returns true if it was there.
function Inventory.removeFromPlayer(data: ProfileData, uid: string): boolean
	for _, slot in SLOT_LIST do
		local item = getSlot(data, slot)
		if item ~= nil and item.uid == uid then
			setSlot(data, slot, nil)
			return true
		end
	end
	for _, holder in Inventory.carriedGrids(data) do
		if holder.grid.entries[uid] ~= nil then
			Grid.remove(holder.grid, uid)
			return true
		end
	end
	if data.secure.entries[uid] ~= nil then
		Grid.remove(data.secure, uid)
		return true
	end
	return false
end

-- Total count of an item kind in rig, pockets and backpack (where loose ammo is taken from).
local function ammoGrids(data: ProfileData): { GridState }
	local grids = {}
	for _, holder in Inventory.carriedGrids(data) do
		table.insert(grids, holder.grid)
	end
	return grids
end

function Inventory.countAmmo(data: ProfileData, defId: string): number
	local n = 0
	for _, grid in ammoGrids(data) do
		for _, entry in grid.entries do
			if entry.item.defId == defId then
				n += entry.item.stack
			end
		end
	end
	return n
end

-- Remove up to `amount` of `defId` from pockets/backpack. Returns how many were taken.
function Inventory.consume(data: ProfileData, defId: string, amount: number): number
	local taken = 0
	for _, grid in ammoGrids(data) do
		for uid, entry in grid.entries do
			if taken >= amount then
				return taken
			end
			if entry.item.defId == defId then
				local use = math.min(entry.item.stack, amount - taken)
				entry.item.stack -= use
				taken += use
				if entry.item.stack <= 0 then
					Grid.remove(grid, uid)
				end
			end
		end
	end
	return taken
end

return Inventory
