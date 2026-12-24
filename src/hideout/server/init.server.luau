--!strict
-- Starts the lobby server's systems, in the order they depend on each other.
local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common

local HideoutDesk = require("@self/HideoutDesk")
local Habits = require(Common.Habits)
local InsuranceDesk = require("@self/InsuranceDesk")
local InventoryServer = require(Common.InventoryServer)
local Lobby = require("@self/Lobby")
local MarketDesk = require("@self/MarketDesk")
local Post = require(Common.Post)
local Preferences = require(Common.Preferences)
local Progress = require(Common.Progress)
local QuestDesk = require("@self/QuestDesk")
local Saves = require(Common.Saves)
local TraderServer = require(Common.TraderServer)
local Uniforms = require(Common.Uniforms)

Players.CharacterAutoLoads = false -- the lobby is a screen, nobody walks here
Lobby.start()
InventoryServer.start()
TraderServer.start()
Saves.onLoaded(function(player)
	InventoryServer.lobby(player)
end)
Progress.start()
Habits.start()
Preferences.start()
QuestDesk.onTrust(TraderServer.trust)
QuestDesk.start()
Uniforms.start()
Post.start()
HideoutDesk.start()
InsuranceDesk.start()
MarketDesk.start()
Saves.start()
