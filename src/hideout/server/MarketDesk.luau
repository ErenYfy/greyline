--!strict
-- Buying and selling on the player market. The rules are in Economy/Market.
-- Before anything happens on a shelf it is written down in the player's save. So
-- a deal that was cut off anywhere is finished when they come back.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Deals = require(ReplicatedStorage.Shared.Traders.Deals)
local Home = require(ServerScriptService.Common.Home)
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Items = require(ReplicatedStorage.Shared.Items)
local Lately = require(ReplicatedStorage.Shared.Economy.Lately)
local Mail = require(ReplicatedStorage.Shared.Progress.Mail)
local Market = require(ReplicatedStorage.Shared.Economy.Market)
local MarketStore = require("./MarketStore")
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Post = require(ServerScriptService.Common.Post)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local TraderLayout = require(ReplicatedStorage.Shared.Traders.TraderLayout)
local TraderServer = require(ServerScriptService.Common.TraderServer)
local TraderShelf = require(ReplicatedStorage.Shared.Economy.TraderShelf)
local Traders = require(ReplicatedStorage.Shared.Traders)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local MarketDesk = {}

local OFTEN = 15 -- seconds between looks for what is still open
local COUNTED = 60 -- seconds the numbers next to the shelves may be old

local limit = RateLimiter.new(5, 10)
local busy: { [Player]: boolean } = {} -- one deal at a time
local unsure: { [Player]: boolean } = {} -- the store didn't answer, so look again
type Look = { shelf: string, only: string?, page: number, how: Market.How? }
local looking: { [Player]: Look } = {}
local counts: { [string]: number } = {} -- offers on each shelf
local countedAt = -math.huge

-- For the traders, whose goods stand on the market too.
local function account(data: Saves.Data): Deals.Account?
	local stash = data.stash
	return if stash then { stash = stash, traders = data.traders, progress = data.progress } else nil
end

local function send(player: Player)
	local data = Saves.data(player)
	if data then
		Net.event("MarketMine"):FireClient(player, data.offers)
	end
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
	local left = Parcels.collect(data.parcels, parcel.id, data.stash, os.time(), Saves.newUid, data.unknown)
	if left and left > 0 then
		Progress.say(player, "Your stash is full. The rest waits under Insurance and parcels")
	end
	InventoryServer.lobby(player)
	Post.send(player)
end

-- Ends one offer: the money when it was sold, the thing when it wasn't.
local function close(player: Player, own: Market.Mine)
	local sold, ok = MarketStore.change(own.shelf, function(shelf)
		return Market.close(shelf, own, player.UserId)
	end)
	local data = Saves.data(player)
	local at = if data then table.find(data.offers, own) else nil
	if data == nil or at == nil then
		return -- looked at again when they come back
	elseif not ok then
		unsure[player] = true
		return
	end
	table.remove(data.offers, at)
	if sold then
		table.insert(data.ends, { shelf = own.shelf, offer = own.id, bought = false })
		Progress.say(player, `{Items.name(own.item.id)} was sold`)
		Mail.add(data.mail, {
			from = "market",
			kind = "sold",
			at = os.time(),
			count = own.price,
			things = (Mail.things({ own.item })),
		})
		deliver(player.UserId, player, Money.make(own.price, Saves.newUid))
	else
		deliver(player.UserId, player, { own.item })
	end
	send(player)
end

-- Ends one purchase: the thing, or the Marks again.
local function finish(player: Player, deal: Market.Deal, item: Items.Item?)
	local data = Saves.data(player)
	local at = if data then table.find(data.deals, deal) else nil
	if data == nil or at == nil then
		return -- the same here
	end
	table.remove(data.deals, at)
	if item then
		table.insert(data.ends, { shelf = deal.shelf, offer = deal.offer, bought = true })
		Progress.say(player, `You bought {Items.name(item.id)}`)
		deliver(player.UserId, player, { Inventory.copy(item) })
	else
		deliver(player.UserId, player, Money.make(deal.price, Saves.newUid))
	end
end

-- Tells the shelves what is safe in this save by now.
local function clear(player: Player, data: Saves.Data)
	local list = table.clone(data.ends)
	if #list == 0 or not Saves.flush(player) then
		return
	end
	for _, one in list do
		local _, ok = MarketStore.change(one.shelf, function(shelf)
			Market.finish(shelf, one.offer, one.bought)
			return nil
		end)
		local at = table.find(data.ends, one)
		if ok and at then
			table.remove(data.ends, at)
		end
	end
end

-- `count` is how much of a stack goes up for sale, all of it without one.
local function sell(player: Player, data: Saves.Data, uid: string, price: number, count: number?): string?
	local stash = data.stash
	local spot = if stash then Inventory.find(stash, uid) else nil
	if stash == nil or spot == nil then
		return "This isn't in your stash"
	end
	local item = spot.item
	local all = Inventory.count(item)
	if count and count > all then
		return "You don't have that many"
	elseif count and count < all then
		item = Inventory.copy(item)
		item.uid, item.count = Saves.newUid(), count
	end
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
	if item == spot.item then
		Inventory.remove(stash, uid)
	else
		spot.item.count = all - Inventory.count(item)
	end
	-- The buyer's one: nobody sells it on.
	local copy = Inventory.copy(item)
	Inventory.walk(copy, function(inner)
		inner.found, inner.insured, inner.label = nil, nil, nil
		return false
	end)
	local shelfId = Market.shelf(item.id) :: string
	local own: Market.Mine = {
		id = Saves.newUid(),
		shelf = shelfId,
		price = price,
		till = os.time() + Market.LASTS,
		item = item,
		fee = fee,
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
	local trader, offer = TraderShelf.read(id)
	if trader and offer then
		local known, mine = Traders.offer(trader, offer), account(data)
		local one = known and known.price
		if mine == nil or one == nil or price % one ~= 0 then
			return "It isn't for sale any more"
		end
		local why = Deals.buy(mine, trader, offer, price // one, os.time(), Saves.newUid)
		if why == nil then
			Progress.say(player, `You bought {Items.name((known :: Traders.Offer).item)}`)
			TraderServer.tell(player)
		end
		return if why then TraderLayout.why(why) else nil
	end
	if data.stash == nil or not Money.take(data.stash, price) then
		return "You don't have enough Marks in your stash"
	end
	local deal: Market.Deal = { id = Saves.newUid(), shelf = shelfId, offer = id, price = price }
	table.insert(data.deals, deal)
	InventoryServer.lobby(player)
	local seller: number? = nil
	local item: Items.Item? = nil
	-- Saved first: the shelf must never have sold something nobody paid for.
	if Saves.flush(player) then
		local ok
		item, ok = MarketStore.change(shelfId, function(shelf)
			local found: Items.Item?
			found, seller = Market.buy(shelf, id, userId, price, os.time(), deal.id)
			return found
		end)
		if not ok then
			unsure[player] = true
			return "The market doesn't answer. You will get it or your Marks in a moment"
		end
	end
	finish(player, deal, item)
	if item and seller then
		Post.note(seller, { kind = "sold", offer = id })
		task.spawn(MarketStore.sold, shelfId, item.id, price / Market.value(item))
	end
	return if item then nil else "Somebody was quicker, or it isn't for sale any more"
end

local function tellCounts(player: Player)
	local data = Saves.data(player)
	local mine = data and account(data)
	local all = if mine then TraderShelf.counts(mine, os.time()) else {}
	for shelf, count in counts do
		all[shelf] = (all[shelf] or 0) + count
	end
	Net.event("MarketCounts"):FireClient(player, all)
end

-- How much lies on every shelf, for all who look at the market. Reads the
-- shelves one by one, so only now and then.
local function count()
	countedAt = os.clock()
	for _, shelf in Market.SHELVES do
		local offers = MarketStore.read(shelf.id)
		if offers then
			counts[shelf.id] = Market.count(offers, os.time())
		end
	end
	for player in looking do
		tellCounts(player)
	end
end

local function look(player: Player)
	local at = looking[player]
	if at == nil then
		return
	end
	local shelfId = at.shelf
	local shelf = MarketStore.read(shelfId)
	if player.Parent ~= Players then
		return
	elseif shelf == nil then
		Progress.say(player, "The market can't be reached now")
		return
	end
	local data = Saves.data(player)
	local mine = data and account(data)
	local all = if mine and not (at.how and at.how.people)
		then TraderShelf.offers(shelfId, mine, os.time())
		else {}
	table.move(shelf, 1, #shelf, #all + 1, all)
	local found = Market.page(all, at.only, at.page, os.time(), at.how)
	Net.event("MarketRows"):FireClient(player, shelfId, at.only, found)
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

-- Purchases that were cut off, and offers that were sold, ran out, or never
-- reached the shelf.
local function settle(player: Player)
	while busy[player] do
		task.wait(0.5)
	end
	unsure[player] = nil
	deal(player, function(data)
		for _, open in table.clone(data.deals) do
			local seller: number? = nil
			local item, ok = MarketStore.change(open.shelf, function(shelf)
				local found: Items.Item?
				found, seller = Market.settle(shelf, open.offer, open.id)
				return found
			end)
			if ok then
				finish(player, open, item)
			else
				unsure[player] = true
			end
			if item and seller then
				task.spawn(Post.note, seller, { kind = "sold", offer = open.offer })
			end
		end
		for _, own in table.clone(data.offers) do
			local shelf = MarketStore.read(own.shelf, true)
			local live = false
			for _, offer in shelf or {} do
				live = live or offer.id == own.id and offer.buyer == nil
			end
			if shelf and (not live or os.time() >= own.till) then
				close(player, own)
			end
			unsure[player] = unsure[player] or shelf == nil or nil
		end
		clear(player, data)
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

-- What they want to see of a shelf, as far as it makes sense.
local function how(asked: any): Market.How?
	if type(asked) ~= "table" then
		return nil
	end
	return {
		sort = if Market.isSort(asked.sort) then asked.sort else nil,
		down = asked.down == true,
		people = asked.people == true,
		most = if Validate.number(asked.most, 0, math.huge) then asked.most else nil,
	}
end

local function ask(player: Player, what: unknown, a: any, b: any, c: any, d: any)
	if not limit:allow(player, os.clock()) or Saves.data(player) == nil then
		return
	elseif what == "lately" then
		local shelf = if Validate.string(a, 64) then Market.shelf(a) else nil
		if shelf then
			Net.event("MarketLately")
				:FireClient(player, a, Lately.seen(MarketStore.lately(shelf), a, os.time()))
		end
		return
	elseif what ~= "look" and Progress.level(player) < Market.LEVEL then
		-- Everybody may see what there is, and buy what the traders would sell them anyway.
		if what ~= "buy" or not Validate.string(b, 64) or TraderShelf.read(b) == nil then
			return
		end
	end
	if what == "look" then
		if isShelf(a) and (b == nil or Validate.string(b, 64)) and Validate.number(c, 1, 1000) then
			if looking[player] == nil then
				tellCounts(player)
			end
			looking[player] = { shelf = a, only = b, page = math.floor(c), how = how(d) }
			look(player)
			if os.clock() - countedAt > COUNTED then
				count()
			end
		end
	elseif what == "buy" then
		if isShelf(a) and Validate.string(b, 64) and Validate.integer(c, 1, Market.MOST) then
			deal(player, function(data)
				return buy(player, data, a, b, c)
			end)
			look(player)
		end
	elseif what == "sell" then
		if
			Validate.string(a, 64)
			and Validate.number(b, 1, Market.MOST)
			and Market.isPrice(b)
			and (c == nil or Validate.integer(c, 1, Market.MOST))
		then
			deal(player, function(data)
				return sell(player, data, a, b, c)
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
		busy[player], unsure[player] = nil, nil
		looking[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(OFTEN)
			for _, player in Players:GetPlayers() do
				local data = Saves.data(player)
				local open = data ~= nil and (unsure[player] or #data.ends > 0)
				for _, own in if data then data.offers else {} do
					open = open or os.time() >= own.till
				end
				if open then
					task.spawn(settle, player)
				end
			end
		end
	end)
end

return MarketDesk
