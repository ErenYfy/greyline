--!strict
-- The squad mate who stands close enough to hand something to. The server looks
-- again before anything changes hands.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Calls = require(ReplicatedStorage.Shared.Raid.Calls)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)

local Beside = {}

local player = Players.LocalPlayer
local squad: { number } = {}

local function middle(of: Player): Vector3?
	local humanoid = of.Character and of.Character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	return if humanoid and root and humanoid.Health > 0 then root.Position else nil
end

-- Their name, or nil when nobody is.
function Beside.name(): string?
	local at = middle(player)
	local best: Player?, least = nil, Calls.HAND
	for _, id in if at then squad else {} do
		local other = Players:GetPlayerByUserId(id)
		local there = if other and other ~= player then middle(other) else nil
		if other and there and at and (there - at).Magnitude <= least then
			best, least = other, (there - at).Magnitude
		end
	end
	return if best then Names.of(best) else nil
end

function Beside.start()
	Net.event("RaidState").OnClientEvent:Connect(function(state: { squad: { number }? })
		squad = state.squad or {}
	end)
end

return Beside
