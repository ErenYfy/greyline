--!strict
-- The player page of the lobby. Progress/PlayerLayout decides what it looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Daily = require(ReplicatedStorage.Shared.Progress.Daily)
local InventoryClient = require("./InventoryClient")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerLayout = require(ReplicatedStorage.Shared.Progress.PlayerLayout)
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local PlayerScreen = {}

local tab: PlayerLayout.Tab = "raids"
local boards: any = nil
local askedAt = -math.huge
local shot: Set.Shot = Set.BESIDE -- where your soldier stands
local slow = false -- they were asked for a while ago and nothing came
local PATIENCE = 8 -- seconds
local AGAIN = 30 -- seconds until the boards are asked for once more

function PlayerScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet
	slow = slow or (boards == nil and os.clock() - askedAt > PATIENCE and askedAt > 0)
	if tab == "boards" and os.clock() - askedAt > AGAIN then
		askedAt = os.clock()
		Net.event("Boards"):FireServer()
	end
	shot = PlayerLayout.soldier(width, height)
	local stash = InventoryClient.stash()
	return PlayerLayout.solve({
		width = width,
		height = height,
		name = Names.of(Players.LocalPlayer),
		progress = ProgressClient.get(),
		marks = stash and Money.has(stash),
		notes = notes,
		news = ProgressClient.news(),
		tab = tab,
		day = Daily.day(workspace:GetServerTimeNow()),
		boards = boards,
		slow = slow,
	})
end

function PlayerScreen.soldier(): (Set.Shot?, boolean?)
	if tab == "raids" then
		return shot, false
	end
	return Set.MENU, true
end

function PlayerScreen.click(action: Sheet.Action)
	if action.name == "playerTab" then
		tab = action.arg
		if tab == "boards" then
			askedAt = -math.huge
		end
	end
end

function PlayerScreen.start()
	Net.event("Boards").OnClientEvent:Connect(function(rows: any)
		boards = rows
	end)
end

return PlayerScreen
