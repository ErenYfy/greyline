--!strict
-- The quest page of the lobby: remembers the tab and the chosen quest, and
-- sends what is clicked. Progress/QuestLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local QuestLayout = require(ReplicatedStorage.Shared.Progress.QuestLayout)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local QuestScreen = {}

local tab: QuestLayout.Tab = "quartermaster"
local chosen: string? = nil

local function stash(): Items.Item?
	for _, root in InventoryClient.roots() do
		if string.sub(root.id, 1, 6) == "@stash" then
			return root
		end
	end
	return nil
end

function QuestScreen.solve(width: number, height: number): Sheet.Sheet
	return QuestLayout.solve({
		width = width,
		height = height,
		unix = math.floor(workspace:GetServerTimeNow()),
		progress = ProgressClient.get(),
		stash = stash(),
		tab = tab,
		chosen = chosen,
		news = ProgressClient.news(),
	})
end

-- False when the click leaves this page.
function QuestScreen.click(action: Sheet.Action): boolean
	if action.name == "back" then
		return false
	elseif action.name == "tab" then
		tab, chosen = action.arg, nil
	elseif action.name == "choose" then
		chosen = action.arg
	else
		chosen = action.arg -- stays in view when the list is sorted anew
		Net.event("ProgressAsk"):FireServer(action.name, action.arg)
	end
	return true
end

return QuestScreen
