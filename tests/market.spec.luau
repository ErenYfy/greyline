--!strict
-- The player market: the rules, then two lobby servers that share its shelves.
local harness = require("./harness")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Market = harness.shared("Economy/Market")
local MarketLayout = harness.shared("Economy/MarketLayout")
local Money = harness.shared("Economy/Money")
local Levels = harness.shared("Progress/Levels")

local uids = 0
local function newUid(): string
	uids += 1
	return `n{uids}`
end

local function found(id: string, count: number?): any
	local item = Inventory.new(id, newUid())
	item.count, item.found = count, true
	return item
end

local function pay(root: any, amount: number)
	for _, stack in Money.make(amount, newUid) do
		assert(Inventory.add(root, stack) == nil)
	end
end

local function offer(id: string, item: any, price: number): any
	return { id = id, seller = 1, name = "One", price = price, till = 1000, item = item }
end

local function lobby(game: any): any
	local world = Server.new(game)
	world.boot({}, "hideout")
	return world
end

-- A player who may use the market, with this much money.
local function trader(world: any, id: number, money: number): (any, any)
	local player = world.join(id)
	local saved = world.saved[`player_{id}`]
	saved.progress.xp = Levels.start(10)
	Money.take(saved.stash, Money.has(saved.stash))
	pay(saved.stash, money)
	return player, saved
end

local function count(stash: any, id: string): number
	local total = 0
	Inventory.walk(stash, function(item)
		total += if item.id == id then Inventory.count(item) else 0
		return false
	end)
	return total
end

return {
	["only found, empty things can be sold"] = function()
		assert(Market.refuses(found("bandage")) == nil)
		assert(Market.refuses(Inventory.new("bandage", "a")) ~= nil)
		assert(Market.refuses(found("marks", 5)) ~= nil)
		local gun = found("ar556_sentry")
		gun.parts = { magazine = Inventory.new("mag_ar556_30", "m") }
		assert(Market.refuses(gun) ~= nil, "a part that wasn't found")
		gun.parts.magazine.found = true
		assert(Market.refuses(gun) == nil)
		local stash = Inventory.new("@stash", "s")
		Inventory.add(stash, found("bandage"))
		Inventory.add(stash, gun)
		assert(#Market.sellable(stash) == 2, "the magazine is sold with the gun")
		assert(Market.refuses(Inventory.new("@stash", "s")) ~= nil)
	end,
	["asking too much costs more"] = function()
		assert(Market.fee(1000, 1000) == 50 and Market.fee(2000, 1000) == 300 and Market.fee(1, 1) == 10)
		for _, bad in { 0, -1, 1.5, 0 / 0, math.huge } do
			assert(not Market.isPrice(bad))
		end
		assert(Market.nudge(1000, 0.05) == 1100 and Market.nudge(1, -0.25) == 1)
		assert(Market.nudge(Market.MOST, 0.25) == Market.MOST)
	end,
	["an offer has only one end"] = function()
		local shelf = {}
		Market.put(shelf, offer("a", found("bandage"), 100), 0)
		assert(Market.buy(shelf, "a", 1, 100, 0, "d1") == nil, "bought from themselves")
		assert(Market.buy(shelf, "a", 2, 99, 0, "d1") == nil)
		assert(Market.buy(shelf, "a", 2, 100, 1000, "d1") == nil, "too late")
		local item, seller = Market.buy(shelf, "a", 2, 100, 5, "d1")
		assert(item.id == "bandage" and seller == 1)
		assert(Market.buy(shelf, "a", 3, 100, 5, "d2") == nil)
		assert(#(Market.page(shelf, nil, 1, 5)) == 0, "sold, but still shown")
		-- Until both know, the shelf tells everyone the same.
		assert(Market.buy(shelf, "a", 2, 100, 5, "d1") and Market.settle(shelf, "a", "d1"))
		assert(Market.settle(shelf, "a", "d2") == nil)
		Market.tidy(shelf, 99999)
		local own = { id = "a", price = 100, till = 1000 }
		assert(Market.close(shelf, own, 1) and Market.close(shelf, own, 1))
		Market.finish(shelf, "a", false)
		assert(#shelf == 1, "the buyer doesn't have it yet")
		Market.finish(shelf, "a", true)
		assert(#shelf == 0)
	end,
	["what was given up can't happen later"] = function()
		local shelf = {}
		Market.put(shelf, offer("a", found("bandage"), 100), 0)
		assert(Market.settle(shelf, "a", "late") == nil)
		assert(Market.buy(shelf, "a", 2, 100, 5, "late") == nil)
		assert(Market.buy(shelf, "a", 2, 100, 5, "other"))
		local own = { id = "b", price = 100, till = 1000 }
		assert(not Market.close(shelf, own, 1))
		assert(not Market.put(shelf, offer("b", found("bandage"), 100), 5), "it was taken back already")
		Market.tidy(shelf, 1000)
		assert(#shelf == 1)
		Market.tidy(shelf, 1000 + 90 * 86400)
		assert(#shelf == 0, "sold offers of people who never come back stay for ever")
	end,
	["pages: cheapest first, for one piece"] = function()
		local shelf = {}
		for i = 1, 20 do
			Market.put(shelf, offer(`b{i}`, found("bandage"), 100 + i), 0)
		end
		Market.put(shelf, offer("lot", found("ammo_556_fmj", 60), 120), 0)
		Market.put(shelf, offer("one", found("ammo_556_fmj", 1), 3), 0)
		local rows, page, pages = Market.page(shelf, nil, 99, 5)
		assert(page == 3 and pages == 3 and #rows == 22 - 2 * Market.ROWS)
		rows = Market.page(shelf, "ammo_556_fmj", 1, 5)
		assert(#rows == 2 and rows[1].id == "lot")
		assert(#(Market.page(shelf, nil, 1, 1000)) == 0)
	end,
	["sold to someone on another server"] = function()
		local game = Server.shared()
		local one, two = lobby(game), lobby(game)
		local seller, mine = trader(one, 1, 5000)
		local buyer, theirs = trader(two, 2, 5000)
		local item = found("bandage")
		Inventory.add(mine.stash, item)
		local had, theyHad = count(mine.stash, "bandage"), count(theirs.stash, "bandage")
		one.ask(seller, "MarketAsk", "sell", item.uid, 900)
		one.pass(1)
		assert(#mine.offers == 1 and count(mine.stash, "bandage") == had - 1)
		local after = Money.has(mine.stash)
		assert(after < 5000)

		two.ask(buyer, "MarketAsk", "look", "medical", nil, 1)
		local rows = two.last(buyer, "MarketRows")[3]
		assert(#rows == 1 and rows[1].price == 900 and rows[1].item.found == nil)
		two.ask(buyer, "MarketAsk", "buy", "medical", rows[1].id, 1)
		two.pass(1)
		assert(Money.has(theirs.stash) == 5000, "bought for another price")
		two.ask(buyer, "MarketAsk", "buy", "medical", rows[1].id, 900)
		two.pass(1)
		one.pass(1)
		assert(Money.has(theirs.stash) == 4100 and count(theirs.stash, "bandage") == theyHad + 1)
		assert(#two.last(buyer, "MarketRows")[3] == 0)
		assert(Money.has(mine.stash) == after + 900 and #mine.offers == 0)
		two.pass(70)
		one.pass(70)
		assert(#game.market.medical == 0)
		-- Too late the second time.
		two.ask(buyer, "MarketAsk", "buy", "medical", rows[1].id, 900)
		two.pass(1)
		assert(Money.has(theirs.stash) == 4100)
	end,
	["the seller is away, and gets the money later"] = function()
		local game = Server.shared()
		local one, two = lobby(game), lobby(game)
		local seller, mine = trader(one, 1, 1000)
		local buyer = trader(two, 2, 5000)
		local item = found("bandage")
		Inventory.add(mine.stash, item)
		one.ask(seller, "MarketAsk", "sell", item.uid, 900)
		one.pass(1)
		one.quit(seller)
		local after = Money.has(mine.stash)
		two.ask(buyer, "MarketAsk", "buy", "medical", mine.offers[1].id, 900)
		two.pass(1)
		assert(Money.has(mine.stash) == after)
		game.messages = {} -- even when the note got lost
		local three = lobby(game)
		three.join(1)
		three.pass(2)
		mine = game.saved.player_1
		assert(Money.has(mine.stash) == after + 900 and #mine.offers == 0)
	end,
	["taking it back, and offers that run out"] = function()
		local game = Server.shared()
		local world = lobby(game)
		local player, saved = trader(world, 1, 5000)
		local a, b = found("bandage"), found("bandage")
		Inventory.add(saved.stash, a)
		Inventory.add(saved.stash, b)
		local had = count(saved.stash, "bandage")
		world.ask(player, "MarketAsk", "sell", a.uid, 900)
		world.ask(player, "MarketAsk", "sell", b.uid, 900)
		world.pass(3)
		assert(#saved.offers == 2 and count(saved.stash, "bandage") == had - 2)
		world.ask(player, "MarketAsk", "close", saved.offers[1].id)
		world.pass(1)
		assert(#saved.offers == 1 and count(saved.stash, "bandage") == had - 1)
		saved.offers[1].till = 0
		world.pass(70)
		assert(#saved.offers == 0 and count(saved.stash, "bandage") == had)
		assert(#Market.sellable(saved.stash) == 2, "can't be sold any more")
	end,
	["when the store is down nobody loses anything"] = function()
		local world = lobby()
		local player, saved = trader(world, 1, 5000)
		local item = found("bandage")
		Inventory.add(saved.stash, item)
		local had = count(saved.stash, "bandage")
		world.noMarket = true
		world.ask(player, "MarketAsk", "look", "medical", nil, 1)
		world.ask(player, "MarketAsk", "buy", "medical", "x", 700)
		world.pass(2)
		-- Nobody knows yet whether that went through.
		assert(Money.has(saved.stash) == 4300 and saved.deals[1].price == 700)
		world.ask(player, "MarketAsk", "sell", item.uid, 900)
		world.pass(2)
		-- The offer stays in the save until the store answers again.
		assert(count(saved.stash, "bandage") + #saved.offers == had)
		world.noMarket = false
		world.pass(20)
		assert(#saved.deals == 0)
		world.ask(player, "MarketAsk", "close", (saved.offers[1] or { id = "x" }).id)
		world.pass(2)
		assert(count(saved.stash, "bandage") == had and #saved.offers == 0)
		assert(Money.has(saved.stash) == 5000, "the fee is gone")
	end,
	["nonsense changes nothing"] = function()
		local world = lobby()
		local player, saved = trader(world, 1, 5000)
		local item = found("bandage")
		Inventory.add(saved.stash, item)
		local bad: { any } = { 0 / 0, math.huge, -5, 0.5, true, {}, "x", string.rep("a", 99) }
		for _, value in bad do
			for _, what in { "look", "buy", "sell", "close", value } :: { any } do
				world.pass(1)
				world.ask(player, "MarketAsk", what, value, value, value)
				world.ask(player, "MarketAsk", what, "medical", "x", value)
				world.ask(player, "MarketAsk", what, item.uid, value)
			end
		end
		assert(Money.has(saved.stash) == 5000 and #saved.offers == 0)
		saved.progress.xp = 0
		world.pass(3)
		world.ask(player, "MarketAsk", "sell", item.uid, 900)
		world.pass(1)
		assert(#saved.offers == 0, "too low a level")
	end,
	["the page fits on every window"] = function()
		local stash = Inventory.new("@stash", "s")
		pay(stash, 100000)
		local shelf, mine = {}, {}
		for i = 1, 20 do
			Inventory.add(stash, found("bandage"))
			Market.put(shelf, offer(`o{i}`, found("ammo_556_fmj", 30), 100 * i), 0)
		end
		for i = 1, 8 do
			mine[i] = { id = `m{i}`, shelf = "gun", price = 5000, till = 9000, item = found("ar556_sentry") }
		end
		local rows, page, pages = Market.page(shelf, nil, 2, 0)
		for _, size in { { 1920, 1080 }, { 1366, 768 }, { 1024, 768 }, { 1280, 720 }, { 3840, 2160 } } do
			for _, tab in { "ammo", "sell" } do
				for _, e in
					MarketLayout.solve({
						width = size[1],
						height = size[2],
						unix = 0,
						me = 2,
						level = 40,
						stash = stash,
						tab = tab,
						rows = rows,
						page = page,
						pages = pages,
						only = "ammo_556_fmj",
						mine = mine,
						pick = Market.sellable(stash)[1].uid,
						price = 900,
						sellPage = 1,
						news = { "a", "b", "c" },
					})
				do
					assert(e.x >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2], e.text)
				end
			end
		end
	end,
}
