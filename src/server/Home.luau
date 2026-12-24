--!strict
-- What a player's hideout does for them, for the systems it helps: see `helps`
-- in Shared/Hideout/Rooms.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hideout = require(ReplicatedStorage.Shared.Hideout)
local Rooms = require(ReplicatedStorage.Shared.Hideout.Rooms)
local Saves = require("./Saves")

local Home = {}

-- A multiplier, 1 when it does nothing.
function Home.help(player: Player, what: Rooms.Help): number
	local data = Saves.data(player)
	return if data then Hideout.help(data.hideout, what) else 1
end

return Home
