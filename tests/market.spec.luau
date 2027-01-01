--!strict
-- The player market: the rules, then two lobby servers that share its shelves.
local harness = require("./harness")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Market = harness.shared("Economy/Market")
local TraderShelf = harness.shared("Economy/TraderShelf")
local MarketLayout = harness.shared("Economy/MarketLayout")
local Money = harness.shared("Economy/Money")
local Sheet = harness.shared("Menu/Sheet")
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

local function account(data: any): any
	return { stash = data.stash, traders = data.traders, progress = data.progress }
end

-- Without what the traders have.
local function players(rows: { any }): { any }
	local list = {}
	for _, row in rows do
		if row.seller ~= TraderShelf.SELLER then
			table.insert(list, row)
		end
	end
	return list
end

return {
	["what things sold for is kept by day, and old days go"] = function()
		local Lately = harness.shared("Economy/Lately")
		local book: any = {}
		assert(Lately.seen(book, "bandage", 0) == nil)
		local day = 86400
		Lately.add(book, "bandage", 1, 100 * day)
		Lately.add(book, "bandage", 0.5, 100 * day + 5)
		Lately.add(book, "bandage", 900, 103 * day)
		local seen = Lately.seen(book, "bandage", 103 * day)
		assert(seen.count == 3 and seen.low == 0.5 and seen.high == 5)
		assert(#seen.days == Lately.DAYS and seen.days[14] == 5 and seen.days[11] == 0.75)
		assert(math.abs(seen.mean - 6.5 / 3) < 0.001)
		assert(Lately.seen(book, "bandage", 116 * day).count == 1)
		Lately.add(book, "splint", 1, 130 * day)
		assert(book.bandage == nil)
	end,
	["what traders sell stands there too, and costs the same as at their table"] = function()
		local world = lobby()
		local player, saved = trader(world, 1, 50000)
		world.ask(player, "MarketAsk", "look", "medical", "bandage", 1)
		world.pass(1)
		local rows = world.last(player, "MarketRows")[3].rows
		assert(#rows > 0 and #players(rows) == 0)
		world.ask(player, "MarketAsk", "look", "medical", "bandage", 1, { people = true })
		world.pass(1)
		assert(#world.last(player, "MarketRows")[3].rows == 0)
		saved.progress.xp = 0 -- also on the first day
		local row = rows[1]
		local had, money = count(saved.stash, "bandage"), Money.has(saved.stash)
		world.ask(player, "MarketAsk", "buy", "medical", row.id, row.price - 1)
		world.pass(1)
		assert(Money.has(saved.stash) == money, "bought for another price")
		world.ask(player, "MarketAsk", "buy", "medical", "trader/doc/nothing", 5)
		world.pass(1)
		world.ask(player, "MarketAsk", "buy", "medical", row.id, row.price)
		world.pass(1)
		assert(count(saved.stash, "bandage") == had + 1, "no bandage")
		assert(Money.has(saved.stash) == money - row.price)
		assert(#saved.deals == 0 and #saved.offers == 0)
		local offer = select(2, TraderShelf.read(row.id))
		local seen = false
		for _, record in saved.traders do
			seen = seen or record.bought[offer] == 1
		end
		assert(seen, "the trader forgot it")
		-- A stack costs as much as so many single ones, and only what is open is there.
		for _, shelf in Market.SHELVES do
			for _, each in TraderShelf.offers(shelf.id, account(saved), os.time()) do
				assert(Market.shelf(each.item.id) == shelf.id and each.price > 0)
				assert(each.price % 1 == 0 and each.till > os.time())
			end
		end
	end,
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
		assert(#Market.page(shelf, nil, 1, 5).rows == 0, "sold, but still shown")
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
	["pages: in the order and with what they asked for"] = function()
		local shelf = {}
		for i = 1, 20 do
			Market.put(shelf, offer(`b{i}`, found("bandage"), 100 + i), 0)
		end
		local lot, one =
			offer("lot", found("ammo_556_fmj", 60), 120), offer("one", found("ammo_556_fmj", 1), 3)
		lot.till, one.till = 500, 900
		Market.put(shelf, lot, 0)
		Market.put(shelf, one, 0)
		local seen = Market.page(shelf, nil, 99, 5)
		assert(seen.page == 2 and seen.pages == 2 and #seen.rows == 22 - Market.ROWS and seen.count == 22)
		assert(seen.kinds.bandage == 20 and seen.kinds.ammo_556_fmj == 2 and Market.count(shelf, 5) == 22)
		local function first(how: any): string
			local got = Market.page(shelf, "ammo_556_fmj", 1, 5, how)
			assert(got.kinds.bandage == 20, "the other kinds are still there to pick")
			return got.rows[1].id
		end
		assert(first(nil) == "one" and first({ sort = "price", down = true }) == "lot")
		assert(first({ sort = "worth" }) == "lot" and first({ sort = "till" }) == "lot")
		assert(first({ sort = "till", down = true }) == "one")
		seen = Market.page(shelf, nil, 1, 5, { most = 101 })
		assert(seen.count == 2 and seen.rows[2].price == 101)
		assert(#Market.page(shelf, nil, 1, 1000).rows == 0 and Market.count(shelf, 1000) == 0)
	end,
	["a part of a stack"] = function()
		local world = lobby()
		local player, saved = trader(world, 1, 5000)
		local item = found("ammo_556_fmj", 50)
		assert(Inventory.add(saved.stash, item) == nil)
		local spot = Inventory.find(saved.stash, item.uid)
		assert(spot, "it lies on its own")
		local had = count(saved.stash, "ammo_556_fmj")
		world.ask(player, "MarketAsk", "sell", item.uid, 900, 51)
		world.pass(1)
		assert(#saved.offers == 0, "more than there is")
		world.ask(player, "MarketAsk", "sell", item.uid, 900, 20)
		world.pass(1)
		local own = saved.offers[1]
		assert(own.item.count == 20 and own.item.uid ~= item.uid and own.fee > 0)
		assert(count(saved.stash, "ammo_556_fmj") == had - 20 and Inventory.count(item) == 30)
		world.ask(player, "MarketAsk", "look", "ammo", nil, 1)
		world.pass(1)
		assert(
			world.last(player, "MarketCounts")[1].ammo
				== 1 + #TraderShelf.offers("ammo", account(saved), os.time())
		)
		world.ask(player, "MarketAsk", "close", own.id)
		world.pass(1)
		assert(count(saved.stash, "ammo_556_fmj") == had and #saved.offers == 0)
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
		local rows = players(two.last(buyer, "MarketRows")[3].rows)
		assert(#rows == 1 and rows[1].price == 900 and rows[1].item.found == nil)
		two.ask(buyer, "MarketAsk", "buy", "medical", rows[1].id, 1)
		two.pass(1)
		assert(Money.has(theirs.stash) == 5000, "bought for another price")
		two.ask(buyer, "MarketAsk", "buy", "medical", rows[1].id, 900)
		two.pass(1)
		one.pass(1)
		assert(Money.has(theirs.stash) == 4100 and count(theirs.stash, "bandage") == theyHad + 1)
		assert(#players(two.last(buyer, "MarketRows")[3].rows) == 0)
		assert(Money.has(mine.stash) == after + 900 and #mine.offers == 0)
		two.pass(70)
		one.pass(70)
		assert(#game.market.medical == 0)
		-- And everybody can see what it sold for.
		local new = Items.get("bandage").price
		two.ask(buyer, "MarketAsk", "lately", "bandage")
		local id, lately = table.unpack(two.last(buyer, "MarketLately"))
		assert(id == "bandage" and lately.count == 1 and math.abs(lately.mean * new - 900) < 5)
		two.ask(buyer, "MarketAsk", "lately", "splint")
		assert(two.last(buyer, "MarketLately")[2] == nil)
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
				world.ask(player, "MarketAsk", what, "medical", nil, 1, value)
				world.ask(
					player,
					"MarketAsk",
					"look",
					"medical",
					nil,
					1,
					{ sort = value, down = value, most = value }
				)
			end
		end
		for _, value in { 0 / 0, math.huge, 0, -5, 0.5, 2, true, {}, "x" } :: { any } do
			world.pass(1)
			world.ask(player, "MarketAsk", "sell", item.uid, 900, value)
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
		pay(stash, 1000)
		local rich = Inventory.new("@stash", "r")
		pay(rich, 90000)
		local fresh: any =
			{ stash = stash, traders = {}, progress = { xp = 0, done = {}, quests = {}, open = {} } }
		local lot = found("ammo_556_fmj", 50)
		Inventory.add(stash, lot)
		local shelf, mine = {}, {}
		for i = 1, 20 do
			Inventory.add(stash, found("bandage"))
			Market.put(shelf, offer(`o{i}`, found("ammo_556_fmj", 30), 100 * i), 0)
		end
		for i, def in Items.list do
			if Market.shelf(def.id) == "ammo" then
				Market.put(shelf, offer(`k{i}`, found(def.id), 5000), 0)
			end
		end
		for i = 1, 8 do
			mine[i] = { id = `m{i}`, shelf = "gun", price = 5000, till = 9000, item = found("ar556_sentry") }
		end
		local empty = Market.page({}, nil, 1, 0)
		local full = Market.page(shelf, nil, 1, 0)
		for _, size in
			{ { 1920, 1080 }, { 1920, 941 }, { 1366, 768 }, { 1024, 768 }, { 1280, 720 }, { 3840, 2160 } }
		do
			local function solve(more: any): ({ [string]: { any } }, any, string)
				local view: any = {
					width = size[1],
					height = size[2],
					unix = 0,
					me = 2,
					level = 40,
					stash = stash,
					tab = "browse",
					shelf = "ammo",
					counts = { gun = 4 },
					found = full,
					sort = "price",
					kindsFrom = 0,
					mine = {},
					count = 50,
					price = 900,
					sellPage = 1,
					news = { "a", "b", "c" },
				}
				for key, value in more do
					view[key] = value
				end
				local actions, words = {}, ""
				local sheet, kinds = MarketLayout.solve(view)
				for _, e in sheet do
					assert(
						e.x >= 0 and e.y >= 0 and e.x + e.w <= size[1] and e.y + e.h <= size[2],
						`{e.text} {size[1]}`
					)
					words ..= (e.text or "") .. "\n"
					if e.action then
						assert(
							Sheet.at(sheet, e.x + e.w / 2, e.y + e.h / 2) == e.action,
							`{e.action.name} can't be hit`
						)
						actions[e.action.name] = actions[e.action.name] or {}
						table.insert(actions[e.action.name], e.action.arg)
					end
				end
				return actions, kinds, words
			end
			-- Only what they have the Marks for can be bought.
			local seen, _, told = solve({ level = 3, tab = "add" })
			assert(seen.shelf and seen.buy == nil and seen.sell == nil, "too low a level only looks")
			local stand = TraderShelf.offers("ammo", fresh, 0)
			local shop = solve({ level = 1, stash = rich, found = Market.page(stand, nil, 1, 0) })
			assert(shop.buy and #shop.buy > 0, "but buys what traders sell")
			assert(string.find(told, "level 10", 1, true))
			local actions, kinds = solve({})
			assert(#actions.buy == 10 and #actions.shelf == #Market.SHELVES and #actions.sort == 3)
			assert(kinds and kinds.most > 0)
			local later = solve({ kindsFrom = kinds.most })
			assert(later.only[1] ~= actions.only[1] and #later.only == #actions.only, "the last kinds")
			assert(#(solve({ me = 1 }).buy or {}) == 0, "their own")
			local _, _, words = solve({ found = empty })
			assert(string.find(words, "Nobody sells", 1, true))
			actions = solve({ tab = "mine", mine = mine })
			assert(#actions.close == 8)
			actions = solve({ tab = "mine", mine = { mine[1] }, level = 10 })
			assert(#actions.close == 1)
			actions = solve({ tab = "add", pick = lot.uid, others = full.rows })
			assert(#actions.pick == 21 and #actions.nudge == 4 and #actions.count == 2)
			assert(actions.sell[1].count == 50 and actions.sell[1].price == 900)
			assert(solve({ tab = "add", pick = lot.uid, mine = mine }).sell == nil, "no place left")
			solve({ tab = "add", stash = Inventory.new("@stash", "e") })
		end
	end,
}
