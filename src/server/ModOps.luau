--!strict
-- Mounting and removing weapon parts (AttachMod, DetachMod) and, where
-- traders are open (the hideout), buying a part straight onto a weapon (BuyMod). Works in both
-- places: the weapon may sit in an equipment slot or in any grid this place
-- allows; parts come from and go to those grids. Slots are addressed by path
-- ("handguard/rail_bottom"); WeaponMods.canAttachItem decides what fits. A
-- mounted part lives in the weapon's part tree as its own item (with the
-- parts mounted on it), so it travels with the weapon. Detaching a part takes
-- its whole subtree with it: the children stay mounted on the part item.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local TraderStock = require(ReplicatedStorage.Shared.TraderStock)
local Trading = require(ReplicatedStorage.Shared.Trading)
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
	-- Wire BuyMod too (the hideout, where traders are open).
	trading: boolean?,
}

local MAX_UID = 64
local MAX_ID = 48
local MAX_PATH = 128
local WEAPON_SLOTS: { Types.EquipSlot } = { "primary", "primary2", "holster" }

local ModOps = {}

-- The weapon with `uid` in a weapon slot or one of the allowed grids.
local function findWeapon(data: ProfileData, ids: { string }, uid: string): ItemInstance?
	for _, slot in WEAPON_SLOTS do
		local item = Inventory.getSlot(data, slot)
		if item ~= nil and item.uid == uid then
			return item
		end
	end
	for _, id in Inventory.expandIds(data, ids) do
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

-- A slot path from the client, or nil when malformed.
local function readPath(raw: unknown): string?
	local path = Validate.string(raw, MAX_PATH)
	if path == nil or WeaponMods.splitPath(path) == nil then
		return nil
	end
	return path
end

-- Mounts the part `modUid` from grid `fromId` on `weaponUid` at slot `path`.
function ModOps.attach(
	player: Player,
	options: Options,
	modUid: string,
	fromId: string,
	weaponUid: string,
	path: string
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	if not Inventory.allows(options.ids, fromId) then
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
	if def == nil or def.category ~= "Mod" then
		return false, "That doesn't go there."
	end
	if options.weaponBusy ~= nil and options.weaponBusy(player, weaponUid) then
		return false, "Weapon is busy."
	end
	local ok, reason = WeaponMods.canAttachItem(weapon, path, mod)
	if not ok then
		return false, if reason then `Doesn't fit: {reason}.` else "Doesn't fit."
	end
	Grid.remove(grid, modUid)
	weapon.mods = WeaponMods.attach(weapon, path, mod).mods
	return true, nil
end

-- Takes the part at `path` (and everything mounted on it) off `weaponUid`
-- into grid `toId` (at x, y if given).
function ModOps.detach(
	player: Player,
	options: Options,
	weaponUid: string,
	path: string,
	toId: string,
	placement: Types.Placement?
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	local weapon = findWeapon(data, options.ids, weaponUid)
	local mod = if weapon then WeaponMods.partAt(weapon, path) else nil
	if weapon == nil or mod == nil then
		return false, "Nothing mounted there."
	end
	if options.weaponBusy ~= nil and options.weaponBusy(player, weaponUid) then
		return false, "Weapon is busy."
	end
	local grid = if Inventory.allows(options.ids, toId) then Inventory.gridFor(data, toId) else nil
	if grid == nil then
		return false, "Can't put it there."
	end
	local placed = if placement ~= nil
		then Grid.place(grid, mod, placement)
		else Grid.autoPlace(grid, mod) ~= nil
	if not placed then
		return false, "No room."
	end
	weapon.mods = (WeaponMods.detach(weapon, path)).mods
	return true, nil
end

-- Buys `itemId` from trader `traderId` and mounts it on `weaponUid` at slot
-- `path` (Trading.buyMod: price, stock, level, fit and stash room all checked).
function ModOps.buy(
	player: Player,
	options: Options,
	traderId: TraderStock.TraderId,
	itemId: string,
	weaponUid: string,
	path: string
): (boolean, string?)
	local data = PlayerData.get(player)
	if data == nil or (options.canAct ~= nil and not options.canAct(player)) then
		return false, "Can't do that now."
	end
	local weapon = findWeapon(data, options.ids, weaponUid)
	if weapon == nil or not isWeapon(weapon) then
		return false, "Item not found."
	end
	if options.weaponBusy ~= nil and options.weaponBusy(player, weaponUid) then
		return false, "Weapon is busy."
	end
	local ok, reason = Trading.buyMod(
		data,
		traderId,
		itemId,
		os.time(),
		function(defId: string, stack: number)
			return PlayerData.createItem(player, defId, stack, false)
		end,
		weapon,
		path
	)
	return ok, reason
end

-- Wires AttachMod and DetachMod (and BuyMod with `options.trading`). `pushInventory` sends the player's inventory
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
			rawPath: unknown
		)
			local modUid = Validate.string(rawModUid, MAX_UID)
			local fromId = Validate.string(rawFrom, MAX_ID)
			local weaponUid = Validate.string(rawWeaponUid, MAX_UID)
			local path = readPath(rawPath)
			if modUid == nil or fromId == nil or weaponUid == nil or path == nil then
				return false, "Invalid request."
			end
			local ok, message = ModOps.attach(player, options, modUid, fromId, weaponUid, path)
			return finish(player, ok, message)
		end
	)

	Net.handle(
		"DetachMod",
		RateLimiter.new(4, 8),
		function(
			player: Player,
			rawWeaponUid: unknown,
			rawPath: unknown,
			rawTo: unknown,
			rawX: unknown,
			rawY: unknown,
			rawRot: unknown
		)
			local weaponUid = Validate.string(rawWeaponUid, MAX_UID)
			local path = readPath(rawPath)
			local toId = Validate.string(rawTo, MAX_ID)
			if weaponUid == nil or path == nil or toId == nil then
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
			local ok, message = ModOps.detach(player, options, weaponUid, path, toId, placement)
			return finish(player, ok, message)
		end
	)

	if options.trading then
		Net.handle(
			"BuyMod",
			RateLimiter.new(3, 6),
			function(
				player: Player,
				rawTrader: unknown,
				rawItem: unknown,
				rawWeaponUid: unknown,
				rawPath: unknown
			)
				local traderId =
					Validate.oneOf(rawTrader, TraderStock.IDS :: { string }) :: TraderStock.TraderId?
				local itemId = Validate.string(rawItem, MAX_ID)
				local weaponUid = Validate.string(rawWeaponUid, MAX_UID)
				local path = readPath(rawPath)
				if traderId == nil or itemId == nil or weaponUid == nil or path == nil then
					return false, "Invalid request."
				end
				local ok, message = ModOps.buy(player, options, traderId, itemId, weaponUid, path)
				return finish(player, ok, message)
			end
		)
	end
end

return ModOps
