--!strict
-- Buying and selling on the player market. The rules are in Economy/Market.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Home = require(ServerScriptService.Common.Home)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Items = require(ReplicatedStorage.Shared.Items)
local Market = require(ReplicatedStorage.Shared.Economy.Market)
local MarketStore = require("./MarketStore")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Post = require(ServerScriptService.Common.Post)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local MarketDesk = {}

local OFTEN = 60 -- seconds between looks for offers that ran out

local limit = RateLimiter.new(5, 10)
local busy: { [Player]: boolean } = {} -- one deal at a time
local looking: { [Player]: { shelf: string, only: string?, page: number } } = {}

local function send(player: Player)
	local data = Saves.data(player)
	if data then
		Net.event("MarketMine"):FireClient(player, data.offers)
	end
end

local function name(item: Items.Item): string
	local def = Items.get(item.id)
	return if def then def.name else item.id
end

-- Into the stash. What doesn't fit, or finds nobody there, waits as a parcel.
local function deliver(userId: number, player: Player, items: { Items.Item })
	local parcel = Parcels.new("market", items, os.time(), Saves.newUid())
	local data = Saves.data(player)
	if data == nil or data.stash == nil then
		Post.note(userId, { kind = "parcel", parcel = parcel })
		return
	end
	table.insert(data.parcels, parcel)
	local left = Parcels.collect(data.parcels, parcel.id, data.stash, os.time(), Saves.newUid)
	if left and left > 0 then
		Progress.say(player, "Your stash is full. The rest waits under Insurance and parcels")
	end
	InventoryServer.lobby(player)
	Post.send(player)
end

-- Ends one offer: the money when it was sold, the thing when it wasn't.
local function close(player: Player, own: Market.Mine)
	local sold, ok = MarketStore.change(own.shelf, function(shelf)
		return Market.close(shelf, own.id)
	end)
	local data = Saves.data(player)
	local at = if data then table.find(data.offers, own) else nil
	if not ok or data == nil or at == nil then
		return -- tried again next time they are here
	end
	table.remove(data.offers, at)
	if sold then
		Progress.say(player, `{name(own.item)} was sold`)
		deliver(player.UserId, player, Money.make(own.price, Saves.newUid))
	else
		deliver(player.UserId, player, { own.item })
	end
	send(player)
	if sold and Saves.flush(player) then
		MarketStore.change(own.shelf, function(shelf)
			Market.forget(shelf, own.id)
			return nil
		end)
	end
end

local function sell(player: Player, data: Saves.Data, uid: string, price: number): string?
	local stash = data.stash
	local spot = if stash then Inventory.find(stash, uid) else nil
	if stash == nil or spot == nil then
		return "This isn't in your stash"
	end
	local item = spot.item
	local why = Market.refuses(item)
	if why then
		return why
	elseif #data.offers >= Market.places(Progress.level(player)) then
		return "All your places are taken"
	end
	local fee = Market.fee(price, Market.value(item), Home.help(player, "fee"))
	if not Money.take(stash, fee) then
		return "You can't pay the fee"
	end
	Inventory.remove(stash, uid)
	-- The buyer's one: nobody sells it on.
	local copy = Inventory.copy(item)
	Inventory.walk(copy, function(inner)
		inner.found, inner.insured = nil, nil
		return false
	end)
	local shelfId = Market.shelf(item.id) :: string
	local own: Market.Mine = {
		id = Saves.newUid(),
		shelf = shelfId,
		price = price,
		till = os.time() + Market.LASTS,
		item = item,
	}
	table.insert(data.offers, own)
	InventoryServer.lobby(player)
	-- Saved first: a crash now can't leave it in the stash and on the shelf.
	local up: boolean? = false
	if Saves.flush(player) then
		up = MarketStore.change(shelfId, function(shelf)
			return Market.put(shelf, {
				id = own.id,
				seller = player.UserId,
				name = player.Name,
				price = price,
				till = own.till,
				item = copy,
			}, os.time())
		end)
	end
	if not up then
		close(player, own)
		deliver(player.UserId, player, Money.make(fee, Saves.newUid))
		return "The market is closed for a moment. Try again"
	end
	return nil
end

local function buy(player: Player, data: Saves.Data, shelfId: string, id: string, price: number): string?
	local userId = player.UserId
	if data.stash == nil or not Money.take(data.stash, price) then
		return "You don't have enough Marks in your stash"
	end
	InventoryServer.lobby(player)
	local seller: number? = nil
	local item: Items.Item? = nil
	if Saves.flush(player) then
		item = MarketStore.change(shelfId, function(shelf)
			local found: Items.Item?
			found, seller = Market.buy(shelf, id, userId, price, os.time())
			return found
		end)
	end
	if item == nil then
		deliver(userId, player, Money.make(price, Saves.newUid))
		return "Somebody was quicker, or it isn't for sale any more"
	end
	deliver(userId, player, { item })
	Progress.say(player, `You bought {name(item)}`)
	if seller then
		Post.note(seller, { kind = "sold", offer = id })
	end
	return nil
end

local function look(player: Player)
	local at = looking[player]
	if at == nil then
		return
	end
	local shelfId, only = at.shelf, at.only
	local shelf = MarketStore.read(shelfId)
	if player.Parent ~= Players then
		return
	elseif shelf == nil then
		Progress.say(player, "The market can't be reached now")
		return
	end
	local rows, page, pages = Market.page(shelf, only, at.page, os.time())
	Net.event("MarketRows"):FireClient(player, shelfId, only, rows, page, pages)
end

local function deal(player: Player, work: (data: Saves.Data) -> string?)
	local data = Saves.data(player)
	if data == nil or busy[player] then
		return
	end
	busy[player] = true
	local ok, why = pcall(work, data)
	busy[player] = nil
	if not ok then
		warn(`[Market] {why}`)
	elseif why then
		Progress.say(player, why)
	end
	if player.Parent == Players then
		InventoryServer.lobby(player)
		send(player)
	end
end

-- Offers that were sold, ran out, or never reached the shelf.
local function settle(player: Player)
	while busy[player] do
		task.wait(0.5)
	end
	deal(player, function(data)
		for _, own in table.clone(data.offers) do
			local shelf = MarketStore.read(own.shelf)
			local live = false
			for _, offer in shelf or {} do
				live = live or offer.id == own.id and offer.buyer == nil
			end
			if shelf and (not live or os.time() >= own.till) then
				close(player, own)
			end
		end
		return nil
	end)
end

local function closeOne(player: Player, data: Saves.Data, id: string)
	for _, own in data.offers do
		if own.id == id then
			close(player, own)
			return
		end
	end
end

local function isShelf(id: unknown): boolean
	for _, shelf in Market.SHELVES do
		if shelf.id == id then
			return true
		end
	end
	return false
end

local function ask(player: Player, what: unknown, a: any, b: any, c: any)
	if not limit:allow(player, os.clock()) or Saves.data(player) == nil then
		return
	elseif Progress.level(player) < Market.LEVEL then
		return
	end
	if what == "look" then
		if isShelf(a) and (b == nil or Validate.string(b, 64)) and Validate.number(c, 1, 1000) then
			looking[player] = { shelf = a, only = b, page = math.floor(c) }
			look(player)
		end
	elseif what == "buy" then
		if isShelf(a) and Validate.string(b, 64) and Validate.integer(c, 1, Market.MOST) then
			deal(player, function(data)
				return buy(player, data, a, b, c)
			end)
			look(player)
		end
	elseif what == "sell" then
		if Validate.string(a, 64) and Validate.number(b, 1, Market.MOST) and Market.isPrice(b) then
			deal(player, function(data)
				return sell(player, data, a, b)
			end)
		end
	elseif what == "close" and Validate.string(a, 64) then
		deal(player, function(data)
			closeOne(player, data, a)
			return nil
		end)
	end
end

function MarketDesk.start()
	Net.event("MarketAsk").OnServerEvent:Connect(ask)
	Post.onSold(function(player, offer)
		task.spawn(function()
			while busy[player] do
				task.wait(0.5)
			end
			deal(player, function(data)
				closeOne(player, data, offer)
				return nil
			end)
		end)
	end)
	Saves.onLoaded(function(player)
		send(player)
		settle(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
		busy[player] = nil
		looking[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(OFTEN)
			for _, player in Players:GetPlayers() do
				local data = Saves.data(player)
				for _, own in if data then data.offers else {} do
					if os.time() >= own.till then
						task.spawn(settle, player)
						break
					end
				end
			end
		end
	end)
end

return MarketDesk
