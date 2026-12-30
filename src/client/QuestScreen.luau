--!strict
-- The quest page of the lobby: remembers the filters and the chosen quest, and
-- sends what is clicked. Progress/QuestLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Net = require(ReplicatedStorage.Shared.Net)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local QuestLayout = require(ReplicatedStorage.Shared.Progress.QuestLayout)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local QuestScreen = {}

local open = false
local filter: QuestLayout.Filter = "all"
local trader: Quests.Trader? = nil
local chosen: string? = nil
local scroll = 0
local list: QuestLayout.Table? = nil -- where the table was drawn last
local page = Vector2.one -- how big the page was then

function QuestScreen.solve(width: number, height: number, notes: { [string]: string }): Sheet.Sheet
	local sheet
	page = Vector2.new(width, height)
	sheet, list = QuestLayout.solve({
		width = width,
		height = height,
		unix = math.floor(workspace:GetServerTimeNow()),
		progress = ProgressClient.get(),
		stash = InventoryClient.stash(),
		more = HomeClient.help("reward"),
		filter = filter,
		trader = trader,
		chosen = chosen,
		scroll = scroll,
		notes = notes,
		news = ProgressClient.news(),
	})
	return sheet
end

-- Whose face is in the frame: the one the quest is from.
function QuestScreen.keeper(): string?
	local progress = ProgressClient.get()
	if progress == nil then
		return nil
	end
	local now = math.floor(workspace:GetServerTimeNow())
	local quest = QuestLayout.shown(progress, filter, trader, chosen, now)
	return if quest then quest.trader else nil
end

-- How the camera has to look for that, with the page moved by `pan`.
function QuestScreen.shot(screen: Vector2, pan: Vector2): Set.Shot
	return QuestLayout.shot(screen.X, screen.Y, page.X, page.Y, pan.X, pan.Y)
end

function QuestScreen.open(): string?
	open, scroll = true, 0
	return nil
end

function QuestScreen.close()
	open = false
end

function QuestScreen.click(action: Sheet.Action)
	if action.name == "filter" then
		filter, chosen, scroll = action.arg, nil, 0
	elseif action.name == "trader" then
		trader, chosen, scroll = action.arg, nil, 0
	elseif action.name == "choose" then
		chosen = action.arg
	else
		chosen = action.arg -- stays in view when it leaves the filter
		Net.event("ProgressAsk"):FireServer(action.name, action.arg)
	end
end

function QuestScreen.start()
	Pointer.onScrolled(function(pixels)
		local now = list
		if not open or Input.inMenu() or now == nil then
			return false
		end
		local at, before = Pointer.onPage(), scroll
		if at.X < now.x or at.X > now.x + now.w or at.Y < now.y or at.Y > now.y + now.h then
			return false
		end
		scroll = math.clamp(scroll + pixels, 0, now.most)
		return scroll ~= before
	end)
end

return QuestScreen
