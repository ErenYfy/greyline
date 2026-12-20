--!strict
-- Loading and unloading magazines by hand (LoadMag, UnloadMag). Works in both
-- places. Rounds move one at a time; every round is a short timed action under
-- the shared single-action lock in ItemUse, and the ammo and magazine are
-- looked up again before each round, so moving either item, cancelling, or
-- starting another action stops the process. Rounds already moved stay moved.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Validate = require(ReplicatedStorage.Shared.Validate)
local PlayerData = require(script.Parent.PlayerData)
local RateLimiter = require(script.Parent.RateLimiter)

type GridState = Types.GridState
type ItemInstance = Types.ItemInstance
type ProfileData = PlayerData.ProfileData

export type Options = {
	-- Player containers this place allows (same list as InventoryRemotes).
	ids: { string },
	pushInventory: (Player) -> (),
	-- Optional gate, e.g. "alive and still in the raid".
	canAct: ((Player) -> boolean)?,
}

type ItemUseApi = {
	busy: (player: Player) -> boolean,
	beginAction: (player: Player, label: string, seconds: number, onDone: (...any) -> ()) -> boolean,
}

local LOAD_TIME = 0.35 -- seconds per round
local UNLOAD_TIME = 0.25
local MAX_UID = 64

-- Where unloaded rounds go, in order (only those this place allows).
local STORE_ORDER = { "rig", "pockets", "backpack", "stash" }

-- Written in parallel with this module; required on first use.
local function itemUse(): ItemUseApi
	return require(script.Parent.ItemUse) :: any
end

local function gridFor(data: ProfileData, id: string): GridState?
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

-- Finds a loose item (not inside a weapon) in the allowed containers ("gear"
-- = every worn pouch grid).
local function locate(data: ProfileData, ids: { string }, uid: string): (ItemInstance?, GridState?)
	for _, id in ids do
		local grids: { GridState } = {}
		if id == "gear" then
			for _, pouch in GearMods.pouchGrids(data.loadout :: any) do
				table.insert(grids, pouch.grid)
			end
		else
			local grid = gridFor(data, id)
			if grid ~= nil then
				table.insert(grids, grid)
			end
		end
		for _, grid in grids do
			local entry = grid.entries[uid]
			if entry ~= nil then
				return entry.item, grid
			end
		end
	end
	return nil, nil
end

-- A stack of `ammoId` with room, or a free spot for a new one.
local function findDestination(
	data: ProfileData,
	ids: { string },
	ammoId: string
): (ItemInstance?, GridState?, Types.Placement?)
	local def = Items.get(ammoId)
	if def == nil then
		return nil, nil, nil
	end
	local order: { GridState } = {}
	for _, id in STORE_ORDER do
		local grid = if table.find(ids, id) then gridFor(data, id) else nil
		if grid ~= nil then
			table.insert(order, grid)
		end
	end
	for _, grid in order do
		for _, entry in grid.entries do
			if entry.item.defId == ammoId and entry.item.stack < def.maxStack then
				return entry.item, grid, nil
			end
		end
	end
	for _, grid in order do
		local placement = Grid.findSpace(grid, ammoId)
		if placement ~= nil then
			return nil, grid, placement
		end
	end
	return nil, nil, nil
end

local function isAmmo(item: ItemInstance): boolean
	local def = Items.get(item.defId)
	return def ~= nil and def.category == "Ammo"
end

local function isMag(item: ItemInstance): boolean
	local def = Items.get(item.defId)
	return def ~= nil and def.category == "Magazine"
end

local MagLoading = {}

function MagLoading.start(options: Options)
	local ids = options.ids

	local function allowed(player: Player): boolean
		return options.canAct == nil or options.canAct(player)
	end

	-- Both items, still on the player, still a valid pair for one more round.
	local function loadPair(
		player: Player,
		ammoUid: string,
		magUid: string
	): (ItemInstance?, GridState?, ItemInstance?)
		local data = PlayerData.get(player)
		if data == nil or not allowed(player) then
			return nil, nil, nil
		end
		local ammo, ammoGrid = locate(data, ids, ammoUid)
		local mag = locate(data, ids, magUid)
		if
			ammo == nil
			or mag == nil
			or ammo.stack < 1
			or not isAmmo(ammo)
			or not Magazine.canLoad(mag, ammo.defId)
		then
			return nil, nil, nil
		end
		return ammo, ammoGrid, mag
	end

	local function loadStep(player: Player, ammoUid: string, magUid: string): boolean
		local ammo, _, mag = loadPair(player, ammoUid, magUid)
		if ammo == nil or mag == nil then
			return false
		end
		local def = Items.getOrError(ammo.defId)
		local label = `Loading {def.shortName} ({Magazine.count(mag) + 1}/{Magazine.capacity(mag)})`
		return itemUse().beginAction(player, label, LOAD_TIME, function(completed: any?)
			if completed == false then
				return
			end
			local a, aGrid, m = loadPair(player, ammoUid, magUid)
			if a == nil or aGrid == nil or m == nil then
				return
			end
			Magazine.push(m, a.defId, 1)
			a.stack -= 1
			if a.stack <= 0 then
				Grid.remove(aGrid, a.uid)
			end
			options.pushInventory(player)
			-- After this action has released the lock.
			task.defer(loadStep, player, ammoUid, magUid)
		end)
	end

	local function unloadMag(player: Player, magUid: string): ItemInstance?
		local data = PlayerData.get(player)
		if data == nil or not allowed(player) then
			return nil
		end
		local mag = locate(data, ids, magUid)
		if mag == nil or not isMag(mag) or Magazine.count(mag) == 0 then
			return nil
		end
		return mag
	end

	local function unloadStep(player: Player, magUid: string): boolean
		local mag = unloadMag(player, magUid)
		if mag == nil then
			return false
		end
		local label = `Unloading ({Magazine.count(mag)} left)`
		return itemUse().beginAction(player, label, UNLOAD_TIME, function(completed: any?)
			if completed == false then
				return
			end
			local data = PlayerData.get(player)
			local m = unloadMag(player, magUid)
			local round = if m then Magazine.top(m) else nil
			if data == nil or m == nil or round == nil then
				return
			end
			local stack, grid, placement = findDestination(data, ids, round)
			if stack ~= nil then
				stack.stack += 1
			elseif grid ~= nil and placement ~= nil then
				local item = PlayerData.createItem(player, round, 1, m.foundInRaid)
				if not Grid.place(grid, item, placement) then
					return
				end
			else
				Net.fireClient("Notify", player, "No room for more rounds.")
				return
			end
			Magazine.pop(m)
			options.pushInventory(player)
			task.defer(unloadStep, player, magUid)
		end)
	end

	Net.handle(
		"LoadMag",
		RateLimiter.new(2, 4),
		function(player: Player, rawAmmoUid: unknown, rawMagUid: unknown)
			local data = PlayerData.get(player)
			local ammoUid = Validate.string(rawAmmoUid, MAX_UID)
			local magUid = Validate.string(rawMagUid, MAX_UID)
			if data == nil or ammoUid == nil or magUid == nil or not allowed(player) then
				return false, "Can't do that now."
			end
			local ammo = locate(data, ids, ammoUid)
			local mag = locate(data, ids, magUid)
			if ammo == nil or mag == nil or not isAmmo(ammo) or not isMag(mag) then
				return false, "Item not found."
			end
			if not Magazine.canLoad(mag, ammo.defId) then
				local full = Magazine.count(mag) >= Magazine.capacity(mag)
				return false, if full then "Magazine is full." else "Wrong caliber."
			end
			if itemUse().busy(player) or not loadStep(player, ammoUid, magUid) then
				return false, "Busy."
			end
			return true
		end
	)

	Net.handle("UnloadMag", RateLimiter.new(2, 4), function(player: Player, rawMagUid: unknown)
		local data = PlayerData.get(player)
		local magUid = Validate.string(rawMagUid, MAX_UID)
		if data == nil or magUid == nil or not allowed(player) then
			return false, "Can't do that now."
		end
		local mag = locate(data, ids, magUid)
		if mag == nil or not isMag(mag) then
			return false, "Item not found."
		end
		local round = Magazine.top(mag)
		if round == nil then
			return false, "Magazine is empty."
		end
		local stack, grid = findDestination(data, ids, round)
		if stack == nil and grid == nil then
			return false, "No room for the rounds."
		end
		if itemUse().busy(player) or not unloadStep(player, magUid) then
			return false, "Busy."
		end
		return true
	end)
end

return MagLoading
