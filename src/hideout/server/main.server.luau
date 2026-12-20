--!strict
-- Hideout (lobby) server entry point.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Net)
local Inventory = require(ServerScriptService.Common.Inventory)
local InventoryRemotes = require(ServerScriptService.Common.InventoryRemotes)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)
local ItemUse = require(ServerScriptService.Common.ItemUse)
local AssetRig = require(ServerScriptService.Common.AssetRig)
local MagLoading = require(ServerScriptService.Common.MagLoading)
local GearOps = require(ServerScriptService.Common.GearOps)
local ModOps = require(ServerScriptService.Common.ModOps)
local TraderRemotes = require(ServerScriptService.Common.TraderRemotes)
local Matchmaker = require(script.Parent.Matchmaker)

local IDS = { "rig", "gear", "pockets", "backpack", "secure", "stash" }

local CONTEXT: Inventory.Context = {
	allowed = {
		stash = true,
		pockets = true,
		backpack = true,
		secure = true,
		["slot:primary"] = true,
		["slot:primary2"] = true,
		["slot:holster"] = true,
		["slot:backpack"] = true,
		["slot:helmet"] = true,
		["slot:armor"] = true,
		["slot:rig"] = true,
		["slot:headset"] = true,
		["slot:faceCover"] = true,
		["slot:eyewear"] = true,
		["slot:armband"] = true,
		["slot:melee"] = true,
		["slot:belt"] = true,
		gear = true,
		rig = true,
	},
}

PlayerData.onLoaded(function(player, data)
	-- Back from a raid that never reported a clean end (server crash or
	-- disconnect): it counts as missing in action, so the carried gear is lost.
	if data.activeRaid ~= nil then
		Inventory.stripCarried(data)
		data.activeRaid = nil
		data.stats.deaths += 1
		Net.fireClient("Notify", player, "Your last raid ended without an extract. Carried gear was lost.")
	end
	InventoryRemotes.push(player, IDS)
end)

AssetRig.start()
PlayerData.start()
Matchmaker.start()

InventoryRemotes.start({
	ids = IDS,
	context = function(player)
		return if PlayerData.get(player) then CONTEXT else nil
	end,
	quickTargets = function(_player, fromId)
		if fromId == "stash" then
			return {
				"slot:primary",
				"slot:primary2",
				"slot:holster",
				"slot:helmet",
				"slot:armor",
				"slot:rig",
				"slot:backpack",
				"slot:headset",
				"slot:faceCover",
				"slot:eyewear",
				"slot:armband",
				"slot:melee",
				"slot:belt",
				"rig",
				"pockets",
				"backpack",
			}
		end
		return { "stash" }
	end,
})

local function pushInventory(player: Player)
	InventoryRemotes.push(player, IDS)
end

ItemUse.start({
	pushInventory = pushInventory,
	getHealth = function(_player)
		return nil
	end,
	onHealthChanged = function(_player) end,
	allowUse = false,
})
MagLoading.start({ ids = IDS, pushInventory = pushInventory })
ModOps.start(pushInventory, { ids = IDS, trading = true })
GearOps.start(pushInventory, { ids = IDS })
TraderRemotes.start(pushInventory)

Net.handle("Deploy", RateLimiter.new(0.5, 2), function(player: Player)
	if PlayerData.get(player) == nil then
		return false, "Profile still loading."
	end
	return Matchmaker.enqueue(player)
end)

print("[Greyline] Hideout server ready")
