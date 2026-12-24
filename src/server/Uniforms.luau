--!strict
-- Remembers which uniform each player picked.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Shared = require(ReplicatedStorage.Shared.Wear.Uniforms)

local Uniforms = {}

local limit = RateLimiter.new(4, 6)

function Uniforms.of(player: Player): string
	local data = Saves.data(player)
	return Shared.pick(data and data.uniform)
end

local function tell(player: Player)
	Net.event("Uniform"):FireClient(player, Uniforms.of(player))
end

function Uniforms.start()
	Net.event("Uniform").OnServerEvent:Connect(function(player, id: unknown)
		local data = Saves.data(player)
		if data == nil or not limit:allow(player, os.clock()) or not Shared.has(id) then
			return
		end
		data.uniform = id :: string
		tell(player)
	end)
	Saves.onLoaded(tell)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Uniforms
