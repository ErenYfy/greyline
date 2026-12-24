--!strict
-- Players calling something out. Everyone in earshot hears it, enemies too.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ai = require("./Ai")
local Health = require("./Health")
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Voices = require(ReplicatedStorage.Shared.Voices)

local Callouts = {}

local limit = RateLimiter.new(0.5, 3)

local function headOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("Head") :: BasePart?
end

function Callouts.start()
	Net.event("Voice").OnServerEvent:Connect(function(player, id: unknown)
		local line, character, head = Voices.line(id), player.Character, headOf(player)
		if line == nil or character == nil or head == nil or not Health.alive(character) then
			return
		end
		if not limit:allow(player, os.clock()) then
			return
		end
		local position = head.Position
		Ai.hear(position, Voices.noise(line), character)
		for _, other in Players:GetPlayers() do
			local ear = headOf(other)
			if ear and (ear.Position - position).Magnitude < Voices.reach(line) then
				Net.event("Voice"):FireClient(other, player.UserId, line.id, position)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Callouts
