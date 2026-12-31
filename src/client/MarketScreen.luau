--!strict
-- The market page of the lobby. Economy/MarketLayout decides what it looks like.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local HomeClient = require("./HomeClient")
local Input = require("./Input")
local InventoryClient = require("./InventoryClient")
local Lately = require(ReplicatedStorage.Shared.Economy.Lately)
local Levels = require(ReplicatedStorage.Shared.Progress.Levels)
local Market = require(ReplicatedStorage.Shared.Economy.Market)
local MarketLayout = require(ReplicatedStorage.Shared.Economy.MarketLayout)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Pointer = require("./Pointer")
local ProgressClient = require("./ProgressClient")
local Set = require(ReplicatedStorage.Shared.Menu.Set)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)

local MarketScreen = {}

local AGAIN = 15 -- seconds until an open shelf is looked at again

local tab: MarketLayout.Tab = "browse"
local shelf = Market.SHELVES[1].id
local counts: { [string]: number } = {}
local found: Market.Found? = nil
local page = 1
local only: string? = nil
local sort: Market.Sort = "price"
local down, afford, people = false, false, false
local kindsFrom = 0
local kinds: MarketLayout.Kinds? = nil
local rolled = 0 -- pixels of the wheel that aren't a whole line yet
local sure: string? = nil

local mine: { Market.Mine } = {}

local pick: string? = nil
local kind: string? = nil -- what that is
local count, price, sellPage = 1, 0, 1
local others: { Market.Row }? = nil
local lately: Lately.Seen? = nil

local seenAt = -math.huge -- the page was open then
local askedAt = -math.huge

local function ask(id: string, item: string?, at: number, how: Market.How)
	askedAt = os.clock()
	Net.event("MarketAsk"):FireServer("look", id, item, at, how)
end

-- Asks for what is on the page now.
local function look()
	if tab == "browse" then
		local stash = InventoryClient.stash()
		local most = if afford and stash then Money.has(stash) else nil
		ask(shelf, only, page, { sort = sort, down = down, most = most, people = people })
	elseif tab == "add" and kind then
		ask(Market.shelf(kind) :: string, kind, 1, { sort = "worth" })
	end
end

-- Something else of the shelves is to be seen: `keep` what is there until it comes.
local function open(at: number, keep: boolean?)
	page, sure = at, nil
	if not keep then
		found = nil
	end
	look()
end

local function level(): number
	local progress = ProgressClient.get()
	return if progress then Levels.of(progress.xp).level else 1
end

function MarketScreen.solve(width: number, height: number, notes: { [string]: string }?): Sheet.Sheet
	seenAt = os.clock()
	if seenAt - askedAt > AGAIN then
		look()
	end
	local sheet
	sheet, kinds = MarketLayout.solve({
		width = width,
		height = height,
		notes = notes,
		unix = math.floor(workspace:GetServerTimeNow()),
		me = Players.LocalPlayer.UserId,
		level = level(),
		fee = HomeClient.help("fee"),
		stash = InventoryClient.stash(),
		news = ProgressClient.news(),
		tab = tab,
		shelf = shelf,
		counts = counts,
		found = found,
		only = only,
		sort = sort,
		down = down,
		afford = afford,
		people = people,
		kindsFrom = kindsFrom,
		sure = sure,
		mine = mine,
		pick = pick,
		count = count,
		price = price,
		sellPage = sellPage,
		others = others,
		lately = lately,
	})
	return sheet
end

-- The tunnel without anybody in it.
function MarketScreen.soldier(): (Set.Shot?, boolean?)
	return Set.MENU, true
end

local actions: { [string]: (arg: any) -> () } = {
	tab = function(new: MarketLayout.Tab)
		tab, sure = new, nil
		look()
	end,
	shelf = function(id: string)
		shelf, only, kindsFrom = id, nil, 0
		open(1)
	end,
	only = function(id: string?)
		only = id
		open(1, true)
	end,
	sort = function(by: Market.Sort)
		if by == sort then
			down = not down
		else
			sort, down = by, false
		end
		open(1, true)
	end,
	afford = function(on: boolean)
		afford = on
		open(1, true)
	end,
	people = function(on: boolean)
		people = on
		open(1, true)
	end,
	page = function(at: number)
		open(at, true)
	end,
	buy = function(offer: { id: string, price: number })
		-- The first click asks, the second one buys.
		if sure == offer.id then
			sure = nil
			Net.event("MarketAsk"):FireServer("buy", shelf, offer.id, offer.price)
		else
			sure = offer.id
		end
	end,
	sellPage = function(at: number)
		sellPage = at
	end,
	pick = function(uid: string)
		local stash = InventoryClient.stash()
		local spot = if stash then Inventory.find(stash, uid) else nil
		if spot then
			pick, count, price = uid, Inventory.count(spot.item), Market.value(spot.item)
			if spot.item.id ~= kind then
				Net.event("MarketAsk"):FireServer("lately", spot.item.id)
				lately = nil
			end
			kind, others = spot.item.id, nil
			look()
		end
	end,
	count = function(new: number)
		-- For one it stays the same price.
		price = math.clamp(math.floor(price * new / count + 0.5), 1, Market.MOST)
		count = new
	end,
	nudge = function(by: number)
		price = Market.nudge(price, by)
	end,
	sell = function(offer: { uid: string, price: number, count: number })
		pick, kind = nil, nil
		Net.event("MarketAsk"):FireServer("sell", offer.uid, offer.price, offer.count)
	end,
	close = function(id: string)
		Net.event("MarketAsk"):FireServer("close", id)
	end,
}

-- With an item's id it opens at the offers of that, with "sell/uid" at a price for
-- that thing of yours.
function MarketScreen.open(id: string?): string?
	local thing = string.match(id or "", "^sell/(.+)$")
	if thing then
		tab, sure, id = "add", nil, nil
		actions.pick(thing)
	end
	local on = if id then Market.shelf(id) else nil
	if on then
		tab, shelf, only, kindsFrom = "browse", on, id, 0
		open(1)
	end
	return nil
end

function MarketScreen.click(action: Sheet.Action)
	local run = actions[action.name]
	if run then
		run(action.arg)
	end
end

function MarketScreen.start()
	Net.event("MarketRows").OnClientEvent:Connect(function(id: string, item: string?, new: Market.Found)
		if tab == "browse" and id == shelf and item == only then
			found, page = new, new.page
		elseif tab == "add" and item ~= nil and item == kind then
			others = new.rows
		end
	end)
	Net.event("MarketLately").OnClientEvent:Connect(function(id: string, new: Lately.Seen?)
		if id == kind then
			lately = new
		end
	end)
	Net.event("MarketCounts").OnClientEvent:Connect(function(new: { [string]: number })
		counts = new
	end)
	Net.event("MarketMine").OnClientEvent:Connect(function(new: { Market.Mine })
		mine = new
	end)
	Pointer.onScrolled(function(pixels)
		local now = kinds
		if now == nil or os.clock() - seenAt > 0.2 or Input.inMenu() then
			return false
		end
		local at = Pointer.onPage()
		if at.X < now.x or at.X > now.x + now.w or at.Y < now.y or at.Y > now.y + now.h then
			return false
		end
		rolled += pixels
		local lines = if rolled < 0 then math.ceil(rolled / now.step) else rolled // now.step
		rolled -= lines * now.step
		kindsFrom = math.clamp(kindsFrom + lines, 0, now.most)
		return true
	end)
end

return MarketScreen
