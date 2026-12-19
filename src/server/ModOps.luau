--!strict
-- Mounting and removing weapon mods (AttachMod, DetachMod). Works in both
-- places: the weapon may sit in an equipment slot or in any grid this place
-- allows; mods come from and go to those grids. WeaponMods.canAttach decides
-- what fits. A mounted mod lives in `weapon.mods[slot]` as its own item, so
-- it travels with the weapon (and its weight with it).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Types = require(ReplicatedStorage.Shared.Types)
local Validate = require(ReplicatedStorage.Shared.Validate)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Net = require(ReplicatedStorage.Shared.Net)
local Inventory = require(script.Parent.Inventory)
local PlayerData = require(script.Parent.PlayerData)
local RateLimiter = require(script.Parent.RateLimiter)

type ItemInstance = Types.ItemInstance
type GridState = Types.GridState
type ProfileData = PlayerData.ProfileData

export type Options = {
	-- Player grids this place allows (same list as InventoryRemotes), e.g.
	-- { "rig", "pockets", "backpack", "secure" } in a raid, plus "stash" in the hideout.
	ids: { string },
	-- Optional gate, e.g. "alive and still in the raid".
	canAct: ((Player) -> boolean)?,
	-- Optional: true while that weapon is firing, reloading or being cleared (raid: Combat.weaponBusy).
	weaponBusy: ((Player, weaponUid: string) -> boolean)?,
	-- Optional: after a change, e.g. Combat.refresh in a raid (handling and the visual model).
	onChanged: ((Player) -> ())?,
}

local MAX_UID = 64
local MAX_ID = 48
local MOD_SLOTS: { string } = { "optic", "muzzle", "grip", "stock", "handguard", "tactical" }
local WEAPON_SLOTS: { Types.EquipSlot } = { "primary", "holster" }

local ModOps = {}

-- The weapon with `uid` in a weapon slot or one of the allowed grids.
local function findWeapon(data: ProfileData, ids: { string }, uid: string): ItemInstance?
	for _, slot in WEAPON_SLOTS do
		local item = Inventory.getSlot(data, slot)
		if item ~= nil and item.uid == uid then
			return item
		end
	end
	for _, id in ids do
		local grid = Inventory.gridFor(data, id)
		local entry = if grid then grid.entries[uid] else nil
		if entry ~= nil then
			return entry.item
		end
	end
	return nil
end

local function isWeapon(item: ItemInstance): boolean
	local def = Items.get(item.defId)
	return def ~= nil and def.category == "Weapon"
end

-- slot -> mod def id, the shape WeaponMods.canAttach takes.
local function installed(weapon: ItemInstance): { [string]: string }
	local current: { [string]: string } = {}
	for slot, mod in weapon.mods or {} do
		current[slot] = mod.defId
	end
	return current
end

-- Mounts the mod `modUid` from grid `fromId` on `weaponUid` in `slot`.
function ModOps.attach(
	player: Player,
	options: Options,
	modUid: string,
	fromId: string,
	weaponUid: string,
	slot: string
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	if table.find(options.ids, fromId) == nil then
		return false, "Item not found."
	end
	local grid = Inventory.gridFor(data, fromId)
	local entry = if grid then grid.entries[modUid] else nil
	local weapon = findWeapon(data, options.ids, weaponUid)
	if grid == nil or entry == nil or weapon == nil or not isWeapon(weapon) then
		return false, "Item not found."
	end
	local mod = entry.item
	local def = Items.get(mod.defId)
	if def == nil or def.category ~= "Mod" or def.modSlot ~= slot then
		return false, "That doesn't go there."
	end
	if options.weaponBusy ~= nil and options.weaponBusy(player, weaponUid) then
		return false, "Weapon is busy."
	end
	local ok, reason = WeaponMods.canAttach(weapon.defId, mod.defId, installed(weapon))
	if not ok then
		return false, reason or "Doesn't fit."
	end
	Grid.remove(grid, modUid)
	local mods = weapon.mods or {}
	mods[slot] = mod
	weapon.mods = mods
	return true, nil
end

-- Takes the mod in `slot` off `weaponUid` into grid `toId` (at x, y if given).
function ModOps.detach(
	player: Player,
	options: Options,
	weaponUid: string,
	slot: string,
	toId: string,
	placement: Types.Placement?
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	local weapon = findWeapon(data, options.ids, weaponUid)
	local mods = if weapon then weapon.mods else nil
	local mod = if mods then mods[slot] else nil
	if weapon == nil or mods == nil or mod == nil then
		return false, "Nothing mounted there."
	end
	if options.weaponBusy ~= nil and options.weaponBusy(player, weaponUid) then
		return false, "Weapon is busy."
	end
	local grid = if table.find(options.ids, toId) ~= nil then Inventory.gridFor(data, toId) else nil
	if grid == nil then
		return false, "Can't put it there."
	end
	local placed = if placement ~= nil
		then Grid.place(grid, mod, placement)
		else Grid.autoPlace(grid, mod) ~= nil
	if not placed then
		return false, "No room."
	end
	mods[slot] = nil
	if next(mods) == nil then
		weapon.mods = nil
	end
	return true, nil
end

-- Wires AttachMod and DetachMod. `pushInventory` sends the player's inventory
-- view after every call (success or not, so the client re-syncs).
function ModOps.start(pushInventory: (Player) -> (), options: Options)
	local function finish(player: Player, ok: boolean, message: string?): (boolean, string?)
		pushInventory(player)
		if ok and options.onChanged ~= nil then
			options.onChanged(player)
		end
		return ok, message
	end

	Net.handle(
		"AttachMod",
		RateLimiter.new(4, 8),
		function(
			player: Player,
			rawModUid: unknown,
			rawFrom: unknown,
			rawWeaponUid: unknown,
			rawSlot: unknown
		)
			local modUid = Validate.string(rawModUid, MAX_UID)
			local fromId = Validate.string(rawFrom, MAX_ID)
			local weaponUid = Validate.string(rawWeaponUid, MAX_UID)
			local slot = Validate.oneOf(rawSlot, MOD_SLOTS)
			if modUid == nil or fromId == nil or weaponUid == nil or slot == nil then
				return false, "Invalid request."
			end
			local ok, message = ModOps.attach(player, options, modUid, fromId, weaponUid, slot)
			return finish(player, ok, message)
		end
	)

	Net.handle(
		"DetachMod",
		RateLimiter.new(4, 8),
		function(
			player: Player,
			rawWeaponUid: unknown,
			rawSlot: unknown,
			rawTo: unknown,
			rawX: unknown,
			rawY: unknown,
			rawRot: unknown
		)
			local weaponUid = Validate.string(rawWeaponUid, MAX_UID)
			local slot = Validate.oneOf(rawSlot, MOD_SLOTS)
			local toId = Validate.string(rawTo, MAX_ID)
			if weaponUid == nil or slot == nil or toId == nil then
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
			local ok, message = ModOps.detach(player, options, weaponUid, slot, toId, placement)
			return finish(player, ok, message)
		end
	)
end

return ModOps
