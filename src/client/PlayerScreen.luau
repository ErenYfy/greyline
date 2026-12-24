--!strict
-- The player page of the lobby. Progress/PlayerLayout decides what it looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerLayout = require(ReplicatedStorage.Shared.Progress.PlayerLayout)
local ProgressClient = require("./ProgressClient")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local PlayerScreen = {}

local tab: PlayerLayout.Tab = "raids"
local boards: any = nil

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
		tab = tab,
		boards = boards,
	})
end

function PlayerScreen.click(action: Sheet.Action)
	if action.name == "playerTab" then
		tab = action.arg
		if tab == "boards" then
			Net.event("Boards"):FireServer()
		end
	end
end

function PlayerScreen.start()
	Net.event("Boards").OnClientEvent:Connect(function(rows: any)
		boards = rows
	end)
end

return PlayerScreen
