--!strict
-- The player page of the lobby. Progress/PlayerLayout decides what it looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local PlayerLayout = require(ReplicatedStorage.Shared.Progress.PlayerLayout)
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local PlayerScreen = {}

function PlayerScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet
	local stash = InventoryClient.stash()
	return PlayerLayout.solve({
		width = width,
		height = height,
		name = Players.LocalPlayer.DisplayName,
		progress = ProgressClient.get(),
		marks = stash and Money.has(stash),
		notes = notes,
		news = ProgressClient.news(),
	})
end

function PlayerScreen.click() end -- nothing here to click but the bar

return PlayerScreen
