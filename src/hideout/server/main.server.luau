--!strict
-- Hideout (lobby) server entry point.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Grid = require(ReplicatedStorage.Shared.Grid)
local Net = require(ReplicatedStorage.Shared.Net)
local Validate = require(ReplicatedStorage.Shared.Validate)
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

-- Move an item inside the stash grid. Arguments are untrusted.
Net.handle(
	"MoveStashItem",
	RateLimiter.new(10, 20),
	function(player: Player, rawUid: unknown, rawX: unknown, rawY: unknown, rawRotated: unknown)
		local data = PlayerData.get(player)
		if data == nil then
			return false
		end
		local uid = Validate.string(rawUid, 64)
		local x = Validate.integer(rawX, 0, data.stash.width - 1)
		local y = Validate.integer(rawY, 0, data.stash.height - 1)
		local rotated = Validate.boolean(rawRotated)
		if uid == nil or x == nil or y == nil or rotated == nil then
			return false
		end
		return Grid.move(data.stash, uid, { x = x, y = y, rotated = rotated })
	end
)

print("[Greyline] Hideout server ready")
