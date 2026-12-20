--!strict
-- Loads, holds and saves each player's profile with ProfileStore.
-- Only this module touches profile.Data; everything else goes through its API,
-- so all writes stay on the server and are easy to audit.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Items = require(ReplicatedStorage.Shared.Items)
local Retired = require(ReplicatedStorage.Shared.Retired)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local ProfileStore = require(ServerScriptService.ServerPackages.ProfileStore) :: any
local ProfileTemplate = require(script.Parent.ProfileTemplate)

export type ProfileData = ProfileTemplate.ProfileData

-- Minimal view of a ProfileStore profile; the package ships no exported types through Wally.
type Profile = {
	Data: ProfileData,
	AddUserId: (self: Profile, userId: number) -> (),
	Reconcile: (self: Profile) -> (),
	EndSession: (self: Profile) -> (),
	OnSessionEnd: RBXScriptSignal,
}

local STORE_NAME = "PlayerData_v1"

local PlayerData = {}

local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (Player, ProfileData) -> () } = {}

local store = ProfileStore.New(STORE_NAME, ProfileTemplate)
-- Unpublished places (PlaceId 0) cannot reach DataStores: use the in-memory mock.
if RunService:IsStudio() and game.PlaceId == 0 then
	store = store.Mock
end

local function newUid(data: ProfileData): string
	local uid = `{data.nextUid}-{HttpService:GenerateGUID(false)}`
	data.nextUid += 1
	return uid
end

function PlayerData.createItem(
	player: Player,
	defId: string,
	stack: number?,
	foundInRaid: boolean?
): Types.ItemInstance
	local data = PlayerData.get(player)
	assert(data ~= nil, "profile not loaded")
	local def = Items.getOrError(defId)
	local item: Types.ItemInstance = {
		uid = newUid(data),
		defId = defId,
		stack = math.clamp(stack or 1, 1, def.maxStack),
		foundInRaid = foundInRaid == true,
	}
	if def.gridWidth ~= nil and def.gridHeight ~= nil then
		item.contents = Grid.new(def.gridWidth, def.gridHeight)
	end
	-- New weapons come in their factory build (WeaponMods.installDefaults).
	if Weapons.get(defId) ~= nil then
		WeaponMods.installDefaults(item, function(partId: string): Types.ItemInstance
			return { uid = newUid(data), defId = partId, stack = 1, foundInRaid = foundInRaid == true }
		end)
	end
	return item
end

local function giveStarterKit(player: Player, data: ProfileData)
	if data.starterKitGiven then
		return
	end
	local kit: { { id: string, stack: number } } = {
		{ id = "ar556_sentry", stack = 1 },
		{ id = "p9_warden", stack = 1 },
		{ id = "ammo_556_fmj", stack = 60 },
		{ id = "ammo_556_fmj", stack = 60 },
		{ id = "ammo_9mm_fmj", stack = 45 },
		{ id = "mag_ar_30", stack = 1 },
		{ id = "mag_ar_30", stack = 1 },
		{ id = "mag_p9_15", stack = 1 },
		{ id = "mag_p9_15", stack = 1 },
		{ id = "rig_strap", stack = 1 },
		{ id = "vest_soft", stack = 1 },
		{ id = "bandage", stack = 1 },
		{ id = "bandage", stack = 1 },
		{ id = "tourniquet", stack = 1 },
		{ id = "splint", stack = 1 },
		{ id = "water_bottle", stack = 1 },
		{ id = "ration_can", stack = 1 },
		{ id = "daypack", stack = 1 },
	}
	for _, entry in kit do
		local item = PlayerData.createItem(player, entry.id, entry.stack, false)
		if Grid.autoPlace(data.stash, item) == nil then
			warn(`[PlayerData] starter kit item {entry.id} did not fit for {player.UserId}`)
		end
	end
	data.starterKitGiven = true
end

-- Every item a profile holds, nested ones (bag contents) included.
local function eachItem(data: ProfileData, visit: (Types.ItemInstance) -> ())
	local function grid(g: Types.GridState?)
		if g == nil then
			return
		end
		for _, entry in g.entries do
			visit(entry.item)
			grid(entry.item.contents)
		end
	end
	grid(data.stash)
	grid(data.secure)
	grid(data.loadout.pockets)
	for _, slot in EquipSlots.LIST do
		local item: Types.ItemInstance? = (data.loadout :: any)[slot]
		if item ~= nil then
			visit(item)
			grid(item.contents)
		end
	end
end

local function migrate(data: ProfileData)
	-- Every load, first: items whose kind no longer exists leave every grid
	-- and slot (grid code needs known ids), and their contents and any gear
	-- parts that no longer fit come out loose; they go to the stash below.
	local loose = Retired.sweep(data :: any)
	-- Layout changes go here, keyed on data.dataVersion.
	if data.dataVersion < 2 then
		-- v2: weapon mods became part trees. Old weapons get their factory parts
		-- and their old mods re-seated; mods that no longer fit go to the stash.
		local spare: { Types.ItemInstance } = {}
		eachItem(data, function(item: Types.ItemInstance)
			if Weapons.get(item.defId) ~= nil then
				local left = WeaponMods.upgradeLegacy(item, function(partId: string): Types.ItemInstance
					return { uid = newUid(data), defId = partId, stack = 1, foundInRaid = false }
				end)
				table.move(left, 1, #left, #spare + 1, spare)
			end
		end)
		for _, item in spare do
			if Grid.autoPlace(data.stash, item) == nil then
				warn(`[PlayerData] no stash room for old mod {item.defId}`)
			end
		end
	end
	-- Every load: equipment slots only keep what they accept (a profile from
	-- before the second primary slot simply has primary2 = nil). Anything
	-- misplaced goes to the stash; with no room it stays put rather than vanish.
	local loadout = data.loadout :: any
	for _, entry in EquipSlots.sanitize(loadout, Items.get) do
		if Grid.autoPlace(data.stash, entry.item) == nil then
			warn(`[PlayerData] no stash room for misplaced {entry.item.defId}; left in {entry.slot}`)
			loadout[entry.slot] = entry.item
		end
	end
	-- Gear that no longer has a place (the retired belt slot and belts,
	-- carrier/rig pouches, helmet parts on a slot the helmet lost) goes to
	-- the stash; what no longer exists is dropped (Retired, run first).
	for _, item in loose do
		if Grid.autoPlace(data.stash, item) == nil then
			warn(`[PlayerData] no stash room for loose {item.defId}; dropped`)
		end
	end
	data.dataVersion = Config.DataVersion
end

local function onPlayerAdded(player: Player)
	local profile: Profile? = store:StartSessionAsync(`Player_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})
	if profile == nil then
		player:Kick("Your data could not be loaded. Please rejoin.")
		return
	end
	profile:AddUserId(player.UserId) -- GDPR compliance
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		player:Kick("Your data was loaded on another server. Please rejoin.")
	end)
	if player.Parent ~= Players then
		profile:EndSession()
		return
	end
	-- Register first: the starter kit creates items through the public API.
	profiles[player] = profile
	migrate(profile.Data)
	giveStarterKit(player, profile.Data)
	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile.Data)
	end
end

local releasingCallbacks: { (Player, ProfileData) -> () } = {}

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile ~= nil then
		for _, callback in releasingCallbacks do
			local ok, err = pcall(callback, player, profile.Data)
			if not ok then
				warn(`[PlayerData] release callback failed: {err}`)
			end
		end
		profiles[player] = nil
		profile:EndSession()
	end
end

-- Runs (without yielding) just before a leaving player's profile is saved and released.
function PlayerData.onReleasing(callback: (Player, ProfileData) -> ())
	table.insert(releasingCallbacks, callback)
end

-- Returns the live data table, or nil while still loading.
function PlayerData.get(player: Player): ProfileData?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- Yields until the player's profile is loaded or they leave.
function PlayerData.waitFor(player: Player): ProfileData?
	while player.Parent == Players do
		local data = PlayerData.get(player)
		if data ~= nil then
			return data
		end
		task.wait(0.1)
	end
	return nil
end

function PlayerData.onLoaded(callback: (Player, ProfileData) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		task.spawn(callback, player, profile.Data)
	end
end

function PlayerData.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return PlayerData
