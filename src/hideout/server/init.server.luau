--!strict
-- Starts the lobby server's systems, in the order they depend on each other.
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common

local InventoryServer = require(Common.InventoryServer)
local Lobby = require("@self/Lobby")
local Saves = require(Common.Saves)
local TraderServer = require(Common.TraderServer)

Players.CharacterAutoLoads = false -- the lobby is a screen, nobody walks here
Lobby.start()
InventoryServer.start()
TraderServer.start()
Saves.onLoaded(function(player)
	InventoryServer.lobby(player)
end)
Saves.start()
