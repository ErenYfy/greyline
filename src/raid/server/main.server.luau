--!strict
-- Raid server entry point. Phase 0: loads profiles so the save path is shared
-- with the hideout. Raid logic (spawns, loot, extracts, timer) arrives in Phase 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(ServerScriptService.Common.PlayerData)
local ProfileView = require(ServerScriptService.Common.ProfileView)
local RateLimiter = require(ServerScriptService.Common.RateLimiter)

PlayerData.start()

Net.handle("GetProfile", RateLimiter.new(2, 5), function(player: Player)
	local data = PlayerData.waitFor(player)
	if data == nil then
		return nil
	end
	return ProfileView.build(data)
end)

print(`[Greyline] Raid server ready ({Config.Raid.DurationSeconds // 60} min raids)`)
