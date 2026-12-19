--!strict
-- Raid server entry point: builds the map, spawns loot, runs combat,
-- extraction and the raid timer, and settles each player's result.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage.Shared.Config)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Net = require(ReplicatedStorage.Shared.Net)
local Inventory = require(ServerScriptService.Common.Inventory)
local InventoryRemotes = require(ServerScriptService.Common.InventoryRemotes)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local Combat = require(script.Parent.Combat)
local Extraction = require(script.Parent.Extraction)
local Greybox = require(script.Parent.Greybox)
local LootSpawner = require(script.Parent.LootSpawner)
local RaidPlayers = require(script.Parent.RaidPlayers)
local WorldContainers = require(script.Parent.WorldContainers)

local IDS = { "rig", "pockets", "backpack", "secure" }
local ALLOWED = {
	pockets = true,
	backpack = true,
	secure = true,
	["slot:primary"] = true,
	["slot:holster"] = true,
	["slot:backpack"] = true,
	["slot:helmet"] = true,
	["slot:armor"] = true,
	["slot:rig"] = true,
	rig = true,
}

local rng = Random.new()
local built = Greybox.build()
local lootCount = LootSpawner.spawn(built.loot, rng)
print(`[Greyline] Halvard greybox built: {#built.loot} loot spots, {lootCount} items`)

RaidPlayers.start()
WorldContainers.start()

local function pushInventory(player: Player)
	InventoryRemotes.push(player, IDS)
end

-- Spawn points rotate so players don't land on each other.
local nextSpawn = rng:NextInteger(1, #built.spawns)
local function takeSpawn(): CFrame
	local cf = built.spawns[nextSpawn]
	nextSpawn = nextSpawn % #built.spawns + 1
	return cf
end

local function returnToHideout(player: Player)
	if Config.PlaceIds.Hideout == 0 then
		return -- Studio: stay on the result screen
	end
	local ok, err = pcall(function()
		TeleportService:TeleportAsync(Config.PlaceIds.Hideout, { player })
	end)
	if not ok then
		warn(`[Raid] return teleport failed for {player.UserId}: {err}`)
	end
end

local function finish(player: Player, result: "extracted" | "killed" | "mia", detail: string?)
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	if state == nil or state.finished then
		return
	end
	state.finished = true
	state.extracted = result == "extracted"
	if data ~= nil then
		if result == "extracted" then
			data.stats.extracts += 1
			data.xp += 250
		else
			data.stats.deaths += 1
		end
		data.activeRaid = nil
	end
	WorldContainers.close(player)
	Net.fireClient("RaidResult", player, { result = result, detail = detail })
	pushInventory(player)
end

-- Death: everything carried drops into a searchable body; the secure container stays.
local function onDied(player: Player, character: Model)
	local state = RaidPlayers.get(player)
	local data = PlayerData.get(player)
	if state == nil or state.finished or data == nil then
		return
	end
	state.alive = false
	local lost = Inventory.stripCarried(data)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local position = if root then root.Position else Vector3.zero
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Anchored = true
	body.CanCollide = false
	body.Size = Vector3.new(2, 1, 5)
	body.Color = Color3.fromRGB(70, 74, 64)
	body.Material = Enum.Material.Fabric
	body.CFrame = CFrame.new(position.X, position.Y - 2.5, position.Z)
	local grid = WorldContainers.create(`Body of {player.DisplayName}`, body, 10, 12, "Search", false)
	WorldContainers.fill(grid, lost)
	finish(player, "killed", nil)
end

local function spawnCharacter(player: Player)
	local state = RaidPlayers.get(player)
	if state == nil then
		return
	end
	player:LoadCharacter()
	local character = player.Character
	if character == nil then
		return
	end
	character:PivotTo(takeSpawn())
	state.alive = true
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	humanoid.BreakJointsOnDeath = false
	humanoid.Died:Connect(function()
		onDied(player, character)
	end)
	-- Draw the primary if there is one, otherwise the sidearm.
	local data = PlayerData.get(player)
	if data ~= nil then
		Combat.equip(
			player,
			if data.loadout.primary then "primary" elseif data.loadout.holster then "holster" else nil
		)
	end
end

-- Studio only: an empty loadout gets a test kit so the raid place can be tested on its own.
local function studioTestKit(player: Player, data: PlayerData.ProfileData)
	if not RunService:IsStudio() or data.loadout.primary ~= nil then
		return
	end
	local rifle = PlayerData.createItem(player, "ar556_sentry", 1, false)
	rifle.loaded = 30
	data.loadout.primary = rifle
	local pistol = PlayerData.createItem(player, "p9_warden", 1, false)
	pistol.loaded = 15
	data.loadout.holster = pistol
	data.loadout.backpack = PlayerData.createItem(player, "daypack", 1, false)
	Grid.autoPlace(data.loadout.pockets, PlayerData.createItem(player, "ammo_556_fmj", 60, false))
	Grid.autoPlace(data.loadout.pockets, PlayerData.createItem(player, "ammo_9mm_fmj", 30, false))
	Grid.autoPlace(data.loadout.pockets, PlayerData.createItem(player, "bandage", 1, false))
end

PlayerData.onLoaded(function(player, data)
	studioTestKit(player, data)
	data.activeRaid = "Raid_Halvard"
	RaidPlayers.add(player)
	Net.fireClient("RaidInfo", player, Extraction.info())
	pushInventory(player)
	spawnCharacter(player)
end)

-- Leaving mid-raid (disconnect, menu) counts as death: carried gear is lost.
PlayerData.onReleasing(function(player, data)
	local state = RaidPlayers.get(player)
	if state ~= nil and not state.finished then
		Inventory.stripCarried(data)
		data.stats.deaths += 1
		data.activeRaid = nil
	end
end)

PlayerData.start()

Combat.start(function(player)
	pushInventory(player)
end)

InventoryRemotes.start({
	ids = IDS,
	context = function(player)
		local state = RaidPlayers.get(player)
		if state == nil or not state.alive or state.finished then
			return nil
		end
		return {
			allowed = ALLOWED,
			world = WorldContainers.resolver(player),
			onLooted = function(item)
				item.foundInRaid = true
			end,
		}
	end,
	onChanged = function(player, fromId, toId)
		for _, id in { fromId, toId } do
			if string.sub(id, 1, 6) == "world:" then
				WorldContainers.changed(string.sub(id, 7))
			end
		end
		Combat.refresh(player)
	end,
	quickTargets = function(player, fromId)
		if string.sub(fromId, 1, 6) == "world:" then
			return {
				"slot:primary",
				"slot:holster",
				"slot:helmet",
				"slot:armor",
				"slot:rig",
				"slot:backpack",
				"rig",
				"pockets",
				"backpack",
			}
		end
		-- Out of own gear: into the searched container if one is open, else between bags.
		local open = WorldContainers.openId(player)
		if open ~= nil then
			return { `world:{open}` }
		end
		return { "rig", "pockets", "backpack" }
	end,
})

Net.listen("CloseContainer", RateLimiter.new(4, 8), function(player: Player)
	WorldContainers.close(player)
end)

Net.handle("ReturnToHideout", RateLimiter.new(0.5, 2), function(player: Player)
	local state = RaidPlayers.get(player)
	if state == nil or not state.finished then
		return false
	end
	returnToHideout(player)
	return true
end)

Extraction.start(built.extracts, rng, function(player, name)
	local character = player.Character
	finish(player, "extracted", name)
	if character ~= nil then
		character:Destroy()
	end
	task.delay(4, returnToHideout, player)
end, function(player)
	local data = PlayerData.get(player)
	if data ~= nil then
		Inventory.stripCarried(data)
	end
	local character = player.Character
	finish(player, "mia", nil)
	if character ~= nil then
		character:Destroy()
	end
end)

print(`[Greyline] Raid server ready ({Config.Raid.DurationSeconds // 60} min raids)`)
