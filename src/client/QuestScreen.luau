--!strict
-- The quest page of the lobby: remembers the filters and the chosen quest, and
-- sends what is clicked. Progress/QuestLayout decides what it looks like.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local MapPage = require("./MapPage")
local Net = require(ReplicatedStorage.Shared.Net)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local QuestLayout = require(ReplicatedStorage.Shared.Progress.QuestLayout)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Traders = require(ReplicatedStorage.Shared.Traders)

local QuestScreen = {}

local THINK = 0.6 -- seconds

local open = false
local filter: QuestLayout.Filter = "all"
local trader: Quests.Trader? = nil
local chosen: string? = nil
local gun: string? = nil -- the uid of the one picked for an order
local sure = false -- it was asked for once, and doesn't come back
local asked = 0 -- when that was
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
		gun = gun,
		sure = sure,
		notes = notes,
		chart = MapPage.chart(),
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

-- With the id of a quest it opens there, with a trader's all of theirs are shown.
function QuestScreen.open(at: string?): string?
	if at and Quests.get(at) then
		filter, trader, chosen = "all", nil, at
	elseif at and Traders.get(at) then
		filter, trader, chosen = "all", at :: any, nil
	end
	open, scroll, gun, sure = true, 0, nil, false
	return nil
end

function QuestScreen.close()
	open = false
end

function QuestScreen.click(action: Sheet.Action)
	if action.name == "sure" then
		sure, asked = true, os.clock()
		return
	elseif action.name == "hand" and os.clock() - asked < THINK then
		return -- a double click is no answer
	end
	sure = false
	if action.name == "gun" then
		gun = action.arg
		return
	end
	gun = nil
	if action.name == "filter" then
		filter, chosen, scroll = action.arg, nil, 0
	elseif action.name == "trader" then
		trader, chosen, scroll = action.arg, nil, 0
	elseif action.name == "choose" then
		chosen = action.arg
	elseif action.name == "hand" then
		Net.event("ProgressAsk"):FireServer("give", action.arg.quest, action.arg.gun)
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
