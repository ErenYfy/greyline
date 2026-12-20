--!strict
-- Fitting and removing modular gear parts (AttachGearPart, DetachGearPart)
-- and switching two-state parts (ToggleGearPart: NVG up/down, light or strobe
-- on/off). Works in both places, wired like ModOps: the shell (helmet,
-- carrier, rig, armour, belt) may be worn or sit in any grid this place
-- allows; parts come from and go to those grids. GearMods decides what fits;
-- nothing the client sends is trusted beyond ids and slot names.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Validate = require(ReplicatedStorage.Shared.Validate)
local Inventory = require(script.Parent.Inventory)
local PlayerData = require(script.Parent.PlayerData)
local RateLimiter = require(script.Parent.RateLimiter)

type ItemInstance = Types.ItemInstance
type ProfileData = PlayerData.ProfileData

export type Options = {
	-- Player grids this place allows (same list as InventoryRemotes; "gear"
	-- stands for every worn pouch grid).
	ids: { string },
	-- Optional gate, e.g. "alive and still in the raid".
	canAct: ((Player) -> boolean)?,
	-- Optional: after a change (worn looks, weight, hearing).
	onChanged: ((Player) -> ())?,
}

local MAX_UID = 64
local MAX_ID = 48
local MAX_SLOT = 24

local GearOps = {}

-- The shell with `uid`: worn (with its equipment slot) or in an allowed grid.
local function findShell(data: ProfileData, ids: { string }, uid: string): (ItemInstance?, string?)
	for _, equipSlot in GearMods.EQUIP_SLOTS do
		local item: ItemInstance? = (data.loadout :: any)[equipSlot]
		if item ~= nil and item.uid == uid then
			return item, equipSlot
		end
	end
	for _, id in Inventory.expandIds(data, ids) do
		local grid = Inventory.gridFor(data, id)
		local entry = if grid then grid.entries[uid] else nil
		if entry ~= nil then
			return entry.item, nil
		end
	end
	return nil, nil
end

local function context(data: ProfileData, equipSlot: string?): GearMods.Context
	return { equipSlot = equipSlot, loadout = data.loadout :: any }
end

-- A shell slot name from the client, or nil when malformed.
local function readSlot(raw: unknown): string?
	local slot = Validate.string(raw, MAX_SLOT)
	if slot == nil or string.match(slot, "^%a+$") == nil then
		return nil
	end
	return slot
end

-- Fits part `partUid` from grid `fromId` on `shellUid`, in `slot` (nil = the
-- first free slot that takes it).
function GearOps.attach(
	player: Player,
	options: Options,
	partUid: string,
	fromId: string,
	shellUid: string,
	slot: string?
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	if not Inventory.allows(options.ids, fromId) then
		return false, "Item not found."
	end
	local grid = Inventory.gridFor(data, fromId)
	local entry = if grid then grid.entries[partUid] else nil
	local shell, equipSlot = findShell(data, options.ids, shellUid)
	if grid == nil or entry == nil or shell == nil then
		return false, "Item not found."
	end
	local part = entry.item
	local def = Items.get(part.defId)
	if def == nil or def.category ~= "GearPart" or GearMods.get(part.defId) == nil then
		return false, "That doesn't go there."
	end
	local ctx = context(data, equipSlot)
	local target = slot or GearMods.findSlotFor(shell, part.defId, ctx)
	if target == nil then
		return false, "No free slot for that part."
	end
	local ok, reason = GearMods.canInstall(shell, target, part.defId, ctx)
	if not ok then
		return false, if reason then `Doesn't fit: {reason}.` else "Doesn't fit."
	end
	Grid.remove(grid, partUid)
	GearMods.install(shell, target, part)
	return true, nil
end

-- Takes the part in `slot` off `shellUid` into grid `toId` (at x, y if given).
function GearOps.detach(
	player: Player,
	options: Options,
	shellUid: string,
	slot: string,
	toId: string,
	placement: Types.Placement?
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	local shell = findShell(data, options.ids, shellUid)
	local part = if shell then GearMods.partAt(shell, slot) else nil
	if shell == nil or part == nil then
		return false, "Nothing fitted there."
	end
	local ok, reason = GearMods.canRemove(shell, slot)
	if not ok then
		return false, if reason then `Can't remove: {reason}.` else "Can't remove that."
	end
	local grid = if Inventory.allows(options.ids, toId) then Inventory.gridFor(data, toId) else nil
	-- Never into the pouch that is coming off.
	if grid == nil or grid == part.contents then
		return false, "Can't put it there."
	end
	local spot: Types.Placement? = placement
	if spot ~= nil and not Grid.canPlace(grid, part.defId, spot) then
		return false, "No room."
	end
	spot = spot or Grid.findSpace(grid, part.defId)
	if spot == nil then
		return false, "No room."
	end
	local at: Types.Placement = spot
	local loose = GearMods.remove(shell, slot)
	assert(loose ~= nil, "gear part vanished")
	local placed = Grid.place(grid, loose, at)
	assert(placed, "gear part placement failed")
	return true, nil
end

-- Flips a two-state part (NVG up/down, light or strobe on/off).
function GearOps.toggle(player: Player, options: Options, shellUid: string, slot: string): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	local shell = findShell(data, options.ids, shellUid)
	local part = if shell then GearMods.partAt(shell, slot) else nil
	if shell == nil or part == nil then
		return false, "Nothing fitted there."
	end
	return GearMods.setActive(shell, slot, part.active ~= true)
end

-- Wires AttachGearPart, DetachGearPart and ToggleGearPart. `pushInventory`
-- sends the inventory view after every call (success or not, so the client re-syncs).
function GearOps.start(pushInventory: (Player) -> (), options: Options)
	local function finish(player: Player, ok: boolean, message: string?): (boolean, string?)
		pushInventory(player)
		if ok and options.onChanged ~= nil then
			options.onChanged(player)
		end
		return ok, message
	end

	Net.handle(
		"AttachGearPart",
		RateLimiter.new(4, 8),
		function(
			player: Player,
			rawPartUid: unknown,
			rawFrom: unknown,
			rawShellUid: unknown,
			rawSlot: unknown
		)
			local partUid = Validate.string(rawPartUid, MAX_UID)
			local fromId = Validate.string(rawFrom, MAX_ID)
			local shellUid = Validate.string(rawShellUid, MAX_UID)
			local slot: string? = nil
			if rawSlot ~= nil and rawSlot ~= "" then
				slot = readSlot(rawSlot)
				if slot == nil then
					return false, "Invalid request."
				end
			end
			if partUid == nil or fromId == nil or shellUid == nil then
				return false, "Invalid request."
			end
			local ok, message = GearOps.attach(player, options, partUid, fromId, shellUid, slot)
			return finish(player, ok, message)
		end
	)

	Net.handle(
		"DetachGearPart",
		RateLimiter.new(4, 8),
		function(
			player: Player,
			rawShellUid: unknown,
			rawSlot: unknown,
			rawTo: unknown,
			rawX: unknown,
			rawY: unknown,
			rawRot: unknown
		)
			local shellUid = Validate.string(rawShellUid, MAX_UID)
			local slot = readSlot(rawSlot)
			local toId = Validate.string(rawTo, MAX_ID)
			if shellUid == nil or slot == nil or toId == nil then
				return false, "Invalid request."
			end
			local placement: Types.Placement? = nil
			if rawX ~= nil then
				local x = Validate.integer(rawX, 0, 200)
				local y = Validate.integer(rawY, 0, 200)
				local rotated = Validate.boolean(rawRot)
				if x == nil or y == nil or rotated == nil then
					return false, "Invalid request."
				end
				placement = { x = x, y = y, rotated = rotated }
			end
			local ok, message = GearOps.detach(player, options, shellUid, slot, toId, placement)
			return finish(player, ok, message)
		end
	)

	Net.handle(
		"ToggleGearPart",
		RateLimiter.new(4, 8),
		function(player: Player, rawShellUid: unknown, rawSlot: unknown)
			local shellUid = Validate.string(rawShellUid, MAX_UID)
			local slot = readSlot(rawSlot)
			if shellUid == nil or slot == nil then
				return false, "Invalid request."
			end
			local ok, message = GearOps.toggle(player, options, shellUid, slot)
			return finish(player, ok, message)
		end
	)
end

return GearOps
