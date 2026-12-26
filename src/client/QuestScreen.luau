--!strict
-- The quest page of the lobby: remembers the tab and the chosen quest, and
-- sends what is clicked. Progress/QuestLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Counter = require("./Counter")
local HomeClient = require("./HomeClient")
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local QuestLayout = require(ReplicatedStorage.Shared.Progress.QuestLayout)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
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

local function shown(): Quests.Quest?
	local progress = ProgressClient.get()
	if progress == nil then
		return nil
	end
	return (QuestLayout.shown(progress, tab, chosen, math.floor(workspace:GetServerTimeNow())))
end

-- Who stands behind the table: the one the quest is from.
function QuestScreen.keeper(): string?
	local quest = shown()
	return if quest then quest.trader else nil
end

-- What lies on it: what you get for the quest.
function QuestScreen.goods(): { Counter.Good }
	local goods: { Counter.Good } = {}
	local quest = shown()
	if quest then
		if quest.reward.marks > 0 then
			table.insert(goods, { key = `{quest.id} marks`, id = "marks" })
		end
		for _, line in quest.reward.items or {} do
			table.insert(goods, { key = `{quest.id} {line.id}`, id = line.id })
		end
	end
	return goods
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
