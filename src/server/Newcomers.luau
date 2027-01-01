--!strict
-- Who of the players is new or on a bad streak (Shared/Raid/Newcomer). Only the server
-- knows: an attribute would show everybody who is easy prey.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Newcomer = require(ReplicatedStorage.Shared.Raid.Newcomer)
local Progress = require("./Progress")

local Newcomers = {}

function Newcomers.is(player: Player?): boolean
	local progress = player and Progress.of(player)
	return progress ~= nil and Newcomer.is(progress.record)
end

function Newcomers.body(character: Model): boolean
	return Newcomers.is(Players:GetPlayerFromCharacter(character))
end

-- Whether nobody else is here.
function Newcomers.only(): boolean
	local all = Players:GetPlayers()
	for _, player in all do
		if not Newcomers.is(player) then
			return false
		end
	end
	return #all > 0
end

return Newcomers
