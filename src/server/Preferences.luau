--!strict
-- Keeps each player's settings with their save. The rules are in Shared/Settings.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Settings = require(ReplicatedStorage.Shared.Settings)

local Preferences = {}

local limit = RateLimiter.new(2, 6)

function Preferences.start()
	Net.event("Settings").OnServerEvent:Connect(function(player, raw: unknown)
		local data = Saves.data(player)
		if data and limit:allow(player, os.clock()) then
			data.settings = Settings.clean(raw)
		end
	end)
	Saves.onLoaded(function(player, data)
		Net.event("Settings"):FireClient(player, Settings.clean(data.settings))
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Preferences
