--!strict
-- The quest page of the lobby: remembers the tab and the chosen quest, and
-- sends what is clicked. Progress/QuestLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HomeClient = require("./HomeClient")
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local QuestLayout = require(ReplicatedStorage.Shared.Progress.QuestLayout)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local QuestScreen = {}

local tab: QuestLayout.Tab = "quartermaster"
local chosen: string? = nil

function QuestScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet
	return QuestLayout.solve({
		width = width,
		height = height,
		unix = math.floor(workspace:GetServerTimeNow()),
		progress = ProgressClient.get(),
		stash = InventoryClient.stash(),
		more = HomeClient.help("reward"),
		tab = tab,
		chosen = chosen,
		notes = notes,
		news = ProgressClient.news(),
	})
end

function QuestScreen.click(action: Sheet.Action)
	if action.name == "tab" then
		tab, chosen = action.arg, nil
	elseif action.name == "choose" then
		chosen = action.arg
	else
		chosen = action.arg -- stays in view when the list is sorted anew
		Net.event("ProgressAsk"):FireServer(action.name, action.arg)
	end
end

return QuestScreen
