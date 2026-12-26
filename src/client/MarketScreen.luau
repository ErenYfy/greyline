--!strict
-- The market page of the lobby. Economy/MarketLayout decides what it looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local HomeClient = require("./HomeClient")
local InventoryClient = require("./InventoryClient")
local Levels = require(ReplicatedStorage.Shared.Progress.Levels)
local Market = require(ReplicatedStorage.Shared.Economy.Market)
local MarketLayout = require(ReplicatedStorage.Shared.Economy.MarketLayout)
local Net = require(ReplicatedStorage.Shared.Net)
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local MarketScreen = {}

local AGAIN = 15 -- seconds until an open shelf is looked at again

local tab = Market.SHELVES[1].id
local rows: { Market.Row }? = nil
local page, pages, sellPage = 1, 1, 1
local only: string? = nil
local sure: string? = nil
local mine: { Market.Mine } = {}
local pick: string? = nil
local price = 0
local askedAt = -math.huge

local function look()
	askedAt = os.clock()
	if tab ~= "sell" then
		Net.event("MarketAsk"):FireServer("look", tab, only, page)
	end
end

local function open(id: string, item: string?, at: number)
	tab, only, page = id, item, at
	rows, sure = nil, nil
	look()
end

local function level(): number
	local progress = ProgressClient.get()
	return if progress then Levels.of(progress.xp).level else 1
end

function MarketScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	if os.clock() - askedAt > AGAIN and level() >= Market.LEVEL then
		look()
	end
	return MarketLayout.solve({
		width = width,
		height = height,
		notes = notes,
		unix = math.floor(workspace:GetServerTimeNow()),
		me = Players.LocalPlayer.UserId,
		level = level(),
		fee = HomeClient.help("fee"),
		stash = InventoryClient.stash(),
		tab = tab,
		rows = rows,
		page = page,
		pages = pages,
		only = only,
		sure = sure,
		mine = mine,
		pick = pick,
		price = price,
		sellPage = sellPage,
		news = ProgressClient.news(),
	})
end

-- The tunnel without anybody in it.
function MarketScreen.soldier(): (Set.Shot?, boolean?)
	return Set.MENU, true
end

function MarketScreen.click(action: Sheet.Action)
	local name, arg = action.name, action.arg
	if name == "tab" then
		open(arg, nil, 1)
	elseif name == "only" then
		open(tab, arg, 1)
	elseif name == "page" then
		open(tab, only, arg)
	elseif name == "buy" then
		-- The first click asks, the second one buys.
		if sure == arg.id then
			sure = nil
			Net.event("MarketAsk"):FireServer("buy", tab, arg.id, arg.price)
		else
			sure = arg.id
		end
	elseif name == "sellPage" then
		sellPage = arg
	elseif name == "pick" then
		local stash = InventoryClient.stash()
		local spot = if stash then Inventory.find(stash, arg) else nil
		if spot then
			pick, price = arg, Market.value(spot.item)
		end
	elseif name == "nudge" then
		price = Market.nudge(price, arg)
	elseif name == "sell" then
		pick = nil
		Net.event("MarketAsk"):FireServer("sell", arg.uid, arg.price)
	elseif name == "close" then
		Net.event("MarketAsk"):FireServer("close", arg)
	end
end

function MarketScreen.start()
	Net.event("MarketRows").OnClientEvent
		:Connect(function(id: string, item: string?, new: { Market.Row }, at: number, count: number)
			if id == tab and item == only then
				rows, page, pages = new, at, count
			end
		end)
	Net.event("MarketMine").OnClientEvent:Connect(function(new: { Market.Mine })
		mine = new
	end)
end

return MarketScreen
