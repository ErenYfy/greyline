--!strict
-- Prices, deals and what a trader remembers. The server part is at the end.
local harness = require("./harness")
local Server = require("./server")
local Deals = harness.shared("Traders/Deals")
local Here = harness.shared("Map/Here")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Levels = harness.shared("Progress/Levels")
local Quests = harness.shared("Progress/Quests")
local People = harness.shared("Traders/People")
local Traders = harness.shared("Traders")
local Vector3 = harness.Vector3

local NOW = 1_800_000_000

local made = 0
local function uid(): string
	made += 1
	return `t{made}`
end

local function new(id: string, count: number?): any
	local item = Inventory.new(id, uid())
	item.count = count or item.count
	return item
end

-- Of somebody this level with all traders.
local function account(things: { any }, level: number?): any
	local mine: any = { stash = new("@stash"), traders = {}, progress = Quests.new() }
	mine.progress.xp = Levels.start(Traders.get("quartermaster").player[level or 1])
	for _, item in things do
		assert(Inventory.add(mine.stash, item) == nil)
	end
	for _, trader in Traders.list do
		local record = Deals.record(mine, trader.id, NOW)
		record.rep, record.traded = Traders.TRUST[level or 1], trader.traded[level or 1]
	end
	return mine
end

local function count(root: any, id: string): number
	local n = 0
	Inventory.walk(root, function(item: any)
		n += if item.id == id then item.count or 1 else 0
		return false
	end)
	return n
end

local function whole(id: string): number
	return Traders.value(Traders.make(id, uid))
end

-- The least Marks it takes to get one from a trader, or its value if nobody sells it.
local function cost(id: string): number
	local least = math.huge
	for _, trader in Traders.list do
		for _, offer in Traders.offers(trader.id) do
			if offer.item == id and offer.price then
				local rate = if offer.currency == "crowns" then Traders.offer("broker", "crowns").price else 1
				least = math.min(least, offer.price * rate)
			end
		end
	end
	return if least == math.huge then whole(id) else least
end

-- The most Marks anyone pays for a new one.
local function resale(id: string, many: number): number
	local best = 0
	for _, trader in Traders.list do
		local item = Traders.make(id, uid)
		item.count = if Items.get(id).stack > 1 then many else nil
		local quote = Deals.quote(trader, { item })
		if quote then
			local rate = if quote.currency == "crowns" then Items.get("crowns").price * 0.92 else 1
			best = math.max(best, quote.total * rate / (item.count or 1) * many)
		end
	end
	return best
end

local function start(): (any, any, any, any)
	local world = Server.new()
	local inventory, saves, traders =
		world.load("InventoryServer"), world.load("Saves"), world.load("TraderServer")
	inventory.start()
	saves.start()
	traders.start()
	local player = world.join(1, Vector3.new(0, 3, 0))
	return world, inventory, saves, player
end

return {
	["selling says when somebody else would pay more"] = function()
		local Layout, Look = harness.shared("Traders/TraderLayout"), harness.shared("Menu/Look")
		local function page(trader: string, things: { any }): (string, { [string]: any })
			local stash = Inventory.new("@stash", uid())
			local given = {}
			for _, item in things do
				assert(Inventory.add(stash, item) == nil)
				table.insert(given, item.uid)
			end
			local sheet = Layout.solve({
				width = 1920,
				height = 1080,
				now = NOW,
				stash = stash,
				records = {},
				progress = Quests.new(),
				mode = "sell",
				trader = trader,
				count = 1,
				given = given,
				scroll = { goods = 0, given = 0, stash = 0 },
			})
			local words, colours = {}, {}
			for _, element in sheet do
				if element.text then
					table.insert(words, element.text)
					colours[element.text] = element.colour
				end
			end
			return table.concat(words, " | "), colours
		end
		local sight, battery = "optic_4x_tube", "car_battery"
		local function price(trader: string, id: string): string
			local who = Traders.get(trader)
			return harness
				.shared("Menu/Sheet")
				.number(Traders.pays(who.currency, (Traders.worth(who, new(id)))))
		end
		local words, colours = page("quartermaster", { new(sight) })
		assert(string.find(words, "Tinker pays [%d,]+ Marks more"), words)
		assert(colours[price("quartermaster", sight)] == Look.dim)
		words, colours = page("tinker", { new(sight), new(battery) })
		assert(not string.find(words, "more"), words)
		assert(colours[price("tinker", sight)] == Look.good)
		words = page("broker", { new(sight), new("bandage") })
		assert(string.find(words, "Others pay more for 2 of these", 1, true), words)
		words = page("broker", { new(sight), new("old_watch") })
		assert(string.find(words, "Tinker pays more for 1 of these", 1, true), words)
	end,
	["the page of all traders shows what their next level brings, the best of each kind first"] = function()
		local People = harness.shared("Traders/PeopleLayout")
		local All = harness.shared("Traders")
		local Kind = harness.shared("Traders/Kinds")
		for _, trader in All.list do
			for level = 1, #trader.traded do
				local list = People.from(trader.id, level + 1)
				local worth, new = {}, 0
				for _, offer in All.offers(trader.id) do
					if offer.level == level + 1 and not offer.wants then
						new += 1
						worth[offer.item] = math.max(worth[offer.item] or 0, offer.worth)
					end
				end
				assert(#list == new, `{trader.id} {level}: {#list} of {new}`)
				if #list > 1 and Kind.of(list[1]) ~= Kind.of(list[2]) then
					assert(worth[list[1]] >= worth[list[2]])
				end
				assert(level < #trader.traded or #list == 0, "more than they can ever get")
			end
		end
	end,
	["nothing gets onto the table that would hold up the sale"] = function()
		for _, trader in Traders.list do
			local there: any = {}
			for _, id in { "bandage", "pliers", "marks", "crowns", "mag_ar556_30", "bandage" } do
				local item = Traders.make(id, uid)
				if Deals.refuses(trader, there, item) == nil then
					table.insert(there, item)
				end
			end
			assert(#there > 0, trader.id)
			assert(trader.repairs or Deals.quote(trader, there), trader.id)
		end
		local broker, ilse = Traders.get("broker"), Traders.get("ilse")
		local gold, tape = Traders.make("crowns", uid), Traders.make("bandage", uid)
		assert(Deals.refuses(broker, {}, gold) == nil and Deals.refuses(broker, { tape }, gold) == "mixed")
		assert(Deals.refuses(ilse, {}, Traders.make("pliers", uid)) == "unwanted")
	end,
	["everything but marks can be sold to someone, and every trader has something at level 1"] = function()
		for _, def in Items.list do
			assert(def.id == "marks" or table.find(def.slots, "secure") or resale(def.id, 1) > 0, def.id)
		end
		for _, trader in Traders.list do
			local offers = Traders.offers(trader.id)
			assert(#offers > 0 and offers[1].level == 1, trader.id)
			local seen = {}
			for _, offer in offers do
				assert(seen[offer.id] == nil and offer.level <= 4, offer.id)
				seen[offer.id] = true
			end
		end
	end,
	["nobody gets rich by going from trader to trader"] = function()
		for _, trader in Traders.list do
			for _, offer in Traders.offers(trader.id) do
				local paid = 0
				if offer.price then
					paid = offer.price
						* (if offer.currency == "crowns" then Traders.offer("broker", "crowns").price else 1)
				end
				for _, want in offer.wants or {} do
					paid += cost(want.id) * want.count
				end
				local back = resale(offer.item, offer.count)
				assert(back < paid, `{trader.id} {offer.id}: pay {paid}, get {back}`)
			end
		end
	end,
	["a swap is cheaper than the shop price"] = function()
		for _, swap in People.swaps do
			local paid = 0
			for _, want in swap.wants do
				paid += whole(want.id) * want.count
			end
			local worth = whole(swap.gives.id) * swap.gives.count
			-- Crowns for a thing: worth less than its price, but more than a sale pays.
			if worth == 0 then
				assert(string.find(swap.gives.id, "secure_box"), swap.gives.id) -- has no price
			elseif swap.gives.id == "crowns" then
				assert(worth > resale(swap.wants[1].id, 1), swap.gives.id)
			else
				assert(paid < worth, `{swap.gives.id}: {paid} for {worth}`)
			end
		end
	end,
	["buying takes the marks and gives the item"] = function()
		local mine = account({ new("marks", 5000), new("marks", 4000) })
		local price = Traders.offer("ilse", "bandage").price
		assert(Deals.buy(mine, "ilse", "bandage", 2, NOW, uid) == nil)
		assert(count(mine.stash, "marks") == 9000 - price * 2 and count(mine.stash, "bandage") == 2)
		assert(mine.traders.ilse.traded > 0 and mine.traders.ilse.rep == 0, "trust can be bought")
		assert(Deals.buy(mine, "ilse", "bandage", 2, NOW, uid) == "money")
		assert(count(mine.stash, "marks") == 9000 - price * 2 and count(mine.stash, "bandage") == 2)
	end,
	["ammunition comes in stacks"] = function()
		local mine = account({ new("marks", 50000) })
		assert(Deals.buy(mine, "quartermaster", "ammo_556_fmj", 150, NOW, uid) == nil)
		assert(count(mine.stash, "ammo_556_fmj") == 150)
		assert(count(mine.stash, "marks") == 50000 - 150 * 90)
		for _, placed in mine.stash.grids[1] do
			assert(placed.item.id ~= "ammo_556_fmj" or placed.item.count <= 60)
		end
	end,
	["a level has to be reached first"] = harness.story(function()
		local mine = account({ new("marks", 400000) })
		assert(Deals.buy(mine, "ilse", "medkit_ward", 1, NOW, uid) == "level")
		local record = mine.traders.ilse
		-- Each of the three alone, and any two of them, open nothing.
		for missing = 1, 3 do
			mine.progress.xp = Levels.start(if missing == 1 then Traders.get("ilse").player[2] - 1 else 24)
			record.rep = if missing == 2 then Traders.TRUST[2] - 1 else 9999
			record.traded = if missing == 3 then Traders.get("ilse").traded[2] - 1 else 1e9
			assert(Deals.level(record, mine.progress, "ilse") == 1, tostring(missing))
		end
		mine.progress.xp = Levels.start(24)
		record.rep, record.traded = Traders.TRUST[4], 1e9
		mine.progress.quests.ilse_pharmacy = { counts = {}, done = true }
		assert(Deals.buy(mine, "ilse", "medkit_ward", 1, NOW, uid) == nil)
		assert(Deals.level(nil, nil, "ilse") == 1)
	end),
	["some things need a finished quest, and the quest exists"] = harness.story(function()
		Here.set(function(name)
			return if name == "Places" then "station_street,miners_flats,station" else nil
		end)
		for trader, quests in People.quests do
			local mine = account({}, 4)
			for item, ids in quests do
				local found = 0
				for _, offer in Traders.offers(trader) do
					if offer.item == item then
						found += 1
						assert(Deals.buy(mine, trader, offer.id, 1, NOW, uid) == "quest", offer.id)
						for _, id in ids do
							assert(table.find(Quests.list, Quests.get(id)), id)
							mine.progress.quests[id] = { counts = {}, done = true }
							assert(Deals.buy(mine, trader, offer.id, 1, NOW, uid) ~= "quest", offer.id)
							mine.progress.quests[id] = nil
						end
					end
				end
				assert(found > 0, `{trader} never has {item}`)
				for _, id in ids do
					local listed = false
					for _, open in Traders.opens(id) do
						listed = listed or (open.item == item and open.trader == trader)
					end
					assert(listed, `{id} doesn't say that it opens {item}`)
				end
			end
		end
		Here.set(function()
			return nil
		end)
	end),
	["rounds that go through armor all wait for a quest"] = harness.story(function()
		for _, trader in Traders.list do
			for _, offer in Traders.offers(trader.id) do
				local def = Items.get(offer.item)
				if def.ammo and string.find(offer.item, "_ap$") and def.ammo.penetration > 30 then
					assert(offer.quests, `{offer.item} is for sale at {trader.id} without one`)
				end
			end
		end
	end),
	["on every map a locked thing waits for a quest that map has"] = harness.story(function()
		for _, places in
			{ "", "station_street", "station_street,miners_flats", "station_street,miners_flats,station" }
		do
			Here.set(function(name)
				return if name == "Places" then places else nil
			end)
			for trader in People.quests do
				for _, offer in Traders.offers(trader) do
					local waits = Deals.waits(Quests.new(), offer)
					assert(waits == nil or Quests.possible(waits))
					local some = false
					for _, id in offer.quests or {} do
						some = some or Quests.possible(id)
					end
					-- With none of its quests it is simply sold.
					assert((waits ~= nil) == some, offer.id)
				end
			end
		end
		Here.set(function()
			return nil
		end)
	end),
	["no quest needs what only opens after it"] = function()
		local function before(id: string, seen: { [string]: boolean }): { [string]: boolean }
			local quest = Quests.get(id)
			for _, other in { quest.after, table.unpack(quest.also or {}) } :: { any } do
				if not seen[other] then
					seen[other] = true
					before(other, seen)
				end
			end
			return seen
		end
		for _, quests in People.quests do
			for item, ids in quests do
				for _, id in ids do
					local earlier = before(id, { [id] = true })
					for other in earlier do
						for _, task in Quests.get(other).tasks do
							assert(
								task.kind ~= "place" or task.item ~= item,
								`{other} needs {item}, which {id} opens`
							)
						end
					end
				end
			end
		end
	end,
	["money moves whole or not at all"] = function()
		local stash = account({ new("marks", 500000), new("marks", 300) }).stash
		assert(not Deals.pay(stash, "marks", 500301) and count(stash, "marks") == 500300)
		for _, bad in { -5, 0.5, 0 / 0, math.huge } do
			assert(not Deals.pay(stash, "marks", bad) and not Deals.receive(stash, "marks", bad, uid))
		end
		assert(Deals.pay(stash, "marks", 500100) and count(stash, "marks") == 200)
		assert(Deals.receive(stash, "marks", 600000, uid) and count(stash, "marks") == 600200)
		while Inventory.add(stash, new("pliers")) == nil do
		end
		assert(not Deals.receive(stash, "marks", 1000000, uid) and count(stash, "marks") == 600200)
	end,
	["the shelf runs out and fills up again"] = function()
		local mine = account({ new("marks", 400000) })
		local most = Traders.offer("ilse", "bandage").most
		assert(Deals.buy(mine, "ilse", "bandage", most, NOW, uid) == nil)
		assert(Deals.buy(mine, "ilse", "bandage", 1, NOW, uid) == "stock")
		local _, wait = Traders.restock("ilse", NOW)
		assert(wait > 0 and wait <= Traders.RESTOCK)
		assert(Deals.buy(mine, "ilse", "bandage", 1, NOW + wait - 1, uid) == "stock")
		assert(Deals.buy(mine, "ilse", "bandage", 1, NOW + wait, uid) == nil)
	end,
	["odd counts and names get nothing"] = function()
		local mine = account({ new("marks", 400000) })
		for _, bad in { 0, -1, 0.5, 0 / 0, math.huge, 1e9 } do
			assert(Deals.buy(mine, "ilse", "bandage", bad, NOW, uid) == "count", `{bad}`)
		end
		assert(Deals.buy(mine, "nobody", "bandage", 1, NOW, uid) == "gone")
		assert(Deals.buy(mine, "ilse", "ar556_sentry", 1, NOW, uid) == "gone")
		assert(Deals.sell(mine, "nobody", { "x" }, NOW, uid) == "gone")
		assert(Deals.sell(mine, "ilse", {}, NOW, uid) == "count")
		assert(count(mine.stash, "marks") == 400000)
	end,
	["a full stash changes nothing"] = function()
		local mine = account({ new("marks", 400000) })
		while Inventory.add(mine.stash, new("pliers")) == nil do
		end
		local before = count(mine.stash, "pliers")
		assert(Deals.buy(mine, "ilse", "bandage", 1, NOW, uid) == "space")
		assert(count(mine.stash, "marks") == 400000 and count(mine.stash, "pliers") == before)
		assert(
			mine.traders.ilse.traded == 0
				and Deals.left(mine.traders.ilse, Traders.offer("ilse", "bandage"), NOW) > 0
		)
	end,
	["the last coin makes room for what it buys"] = function()
		local mine = account({ new("marks", Traders.offer("ilse", "bandage").price) })
		while Inventory.add(mine.stash, new("pliers")) == nil do
		end
		assert(Deals.buy(mine, "ilse", "bandage", 1, NOW, uid) == nil)
		assert(count(mine.stash, "bandage") == 1 and count(mine.stash, "marks") == 0)
	end,
	["a swap takes whole things, not used or free ones"] = function()
		local mine = account({ new("coffee_can"), new("coffee_can"), new("chocolate_bar") })
		assert(Deals.buy(mine, "ilse", "swap_medkit_field", 1, NOW, uid) == "things")
		local free = new("chocolate_bar")
		free.issued = true
		Inventory.add(mine.stash, free)
		assert(Deals.buy(mine, "ilse", "swap_medkit_field", 1, NOW, uid) == "things")
		Inventory.add(mine.stash, new("chocolate_bar"))
		assert(Deals.buy(mine, "ilse", "swap_medkit_field", 1, NOW, uid) == nil)
		assert(count(mine.stash, "medkit_field") == 1 and count(mine.stash, "coffee_can") == 0)
		assert(Inventory.contains(mine.stash, free.uid))
		local used = new("medkit_field")
		used.uses = 1
		local other = account({ used })
		assert(Deals.has(other.stash, "medkit_field") == 0)
	end,
	["selling pays for what is loaded and less for what is used"] = function()
		local tinker, medic = Traders.get("quartermaster"), Traders.get("ilse")
		local rifle, mag = new("ar556_sentry"), new("mag_ar556_30")
		local bare = Traders.worth(tinker, rifle)
		mag.rounds = table.create(30, "ammo_556_fmj")
		rifle.parts = { magazine = mag }
		harness.near(
			Traders.worth(tinker, rifle) - bare,
			(whole("mag_ar556_30") + 30 * 90) * 0.5 * Traders.BARE,
			1e-6
		)
		mag.issued = true
		harness.near(Traders.worth(tinker, rifle), bare, 1e-6)
		local kit = new("medkit_field")
		local whole = Traders.worth(medic, kit)
		kit.uses = 30
		assert(Traders.worth(medic, kit) < whole * 0.5)
		-- Without quests they pay a little more for what comes from a raid, and always
		-- less for what does not.
		local bought = Traders.worth(medic, new("bandage"))
		local found = new("bandage")
		found.found = true
		harness.near(Traders.worth(medic, found), bought / Traders.BARE + 2500 * Traders.ALONE, 1e-6)
	end,
	["several things sell in one go, or none do"] = function()
		local a, b, gun = new("bandage"), new("water_bottle"), new("ar556_sentry")
		b.found = true
		local mine = account({ a, b, gun })
		assert(Deals.sell(mine, "ilse", { a.uid, gun.uid }, NOW, uid) == "unwanted")
		assert(Deals.sell(mine, "ilse", { a.uid, a.uid }, NOW, uid) == "gone")
		assert(count(mine.stash, "bandage") == 1 and count(mine.stash, "marks") == 0)
		assert(Deals.sell(mine, "ilse", { a.uid, b.uid }, NOW, uid) == nil)
		assert(
			count(mine.stash, "marks") == 2500 * 0.5 * Traders.BARE + 7000 * (0.5 + Traders.ALONE)
				and count(mine.stash, "bandage") == 0
		)
		harness.near(mine.traders.ilse.traded, 2500 * 0.5 * Traders.BARE + 7000 * (0.5 + Traders.ALONE), 1e-6)
	end,
	["what one carries sells with a full stash, but not what one wears or what is in another thing"] = function()
		local money = new("marks")
		money.count = 1000
		local mine = account({ money })
		while Inventory.add(mine.stash, new("fuel_canister")) == nil do
		end
		while Inventory.add(mine.stash, new("bandage")) == nil do
		end
		local person, bag, gun = new("@person"), new("daypack"), new("ar556_sentry")
		local kit, water = new("bandage"), new("water_bottle")
		mine.person, person.parts = person, { backpack = bag, primary = gun }
		Inventory.add(person, kit)
		Inventory.add(bag, water)
		local before = count(mine.stash, "marks")
		assert(Deals.sell(mine, "ilse", { kit.uid, kit.uid }, NOW, uid) == "gone")
		assert(Deals.sell(mine, "ilse", { kit.uid, bag.uid }, NOW, uid) == "gone")
		assert(Deals.sell(mine, "quartermaster", { gun.uid }, NOW, uid) == "gone")
		assert(count(person, "bandage") == 1 and count(mine.stash, "marks") == before)
		-- Together with something from the stash.
		local other = Inventory.find(mine.stash, mine.stash.grids[1][#mine.stash.grids[1]].item.uid).item
		local pays = Deals.quote(Traders.get("ilse"), { kit, water, other }).total
		assert(Deals.sell(mine, "ilse", { kit.uid, other.uid, water.uid }, NOW, uid) == nil)
		assert(count(person, "bandage") == 0 and count(person, "water_bottle") == 0)
		assert(Inventory.find(mine.stash, other.uid) == nil and count(mine.stash, "marks") == before + pays)
		-- A worn gun isn't repaired from here either, one in the bag is.
		gun.durability = 40
		assert(Deals.repair(mine, "tinker", { gun.uid }) == "gone")
	end,
	["the free start gear can't be sold, and stays apart from bought rounds"] = function()
		local Kit = harness.shared("Inventory/Kit")
		local person, stash = new("@person"), new("@stash")
		Kit.give(person, stash, uid)
		for _, trader in Traders.list do
			for _, root in { person, stash } do
				Inventory.walk(root, function(item: any)
					if item ~= root then
						assert(item.issued and Traders.worth(trader, item) == nil, item.id)
					end
					return false
				end)
			end
		end
		local free, bought = new("ammo_556_fmj", 10), new("ammo_556_fmj", 10)
		free.issued = true
		local box = new("@stash")
		Inventory.add(box, free)
		assert(Inventory.add(box, bought) == nil and free.count == 10)
		assert(Inventory.merge(box, bought.uid, box, free.uid) == "space")
	end,
	["free rounds stay free in and out of any magazine, and bought ones stay bought"] = function()
		local trader = Traders.get("quartermaster")
		local free, bought = new("ammo_556_fmj", 20), new("ammo_556_fmj", 5)
		free.issued = true
		local mag = new("mag_ar556_30")
		local box = new("@stash")
		for _, item in { free, bought, mag } do
			Inventory.add(box, item)
		end
		local empty = Traders.value(mag)
		assert(Inventory.loadMagazine(box, mag.uid, free.uid, 20) == nil)
		harness.near(Traders.value(mag), empty, 1e-6)
		assert(Inventory.loadMagazine(box, mag.uid, bought.uid, 5) == nil)
		harness.near(Traders.value(mag), empty + 5 * 90, 1e-6)
		local one = Inventory.unloadMagazine(box, mag.uid, uid, 1)
		assert(one.issued and Traders.worth(trader, one) == nil)
		local rest = Inventory.unloadMagazine(box, mag.uid, uid)
		assert(rest.issued and rest.count == 19)
		local own = Inventory.unloadMagazine(box, mag.uid, uid)
		assert(not own.issued and own.count == 5 and mag.freeRounds == nil)
	end,
	["the Broker trades in Crowns and changes money"] = function()
		local coin = new("silver_coin")
		coin.found = true
		local mine = account({ coin, new("marks", 1350) })
		assert(Deals.buy(mine, "broker", "crowns", 9, NOW, uid) == nil)
		assert(count(mine.stash, "crowns") == 9 and count(mine.stash, "marks") < 135)
		assert(mine.traders.broker.traded == 0, "changing money is not trading")
		assert(Deals.sell(mine, "broker", { coin.uid }, NOW, uid) == nil)
		assert(count(mine.stash, "crowns") == 9 + math.floor(18000 * (0.6 + Traders.ALONE) / 130))
		local crowns: any = nil
		Inventory.walk(mine.stash, function(item: any)
			crowns = if item.id == "crowns" then item else crowns
			return false
		end)
		local amount, marks = crowns.count, count(mine.stash, "marks")
		assert(Deals.sell(mine, "quartermaster", { crowns.uid }, NOW, uid) == "unwanted")
		assert(Deals.sell(mine, "broker", { crowns.uid }, NOW, uid) == nil)
		assert(count(mine.stash, "marks") == marks + math.floor(amount * 130 * 0.92 + 1e-6))
	end,
	["the Tinker makes guns and armor new again, and nobody earns by it"] = function()
		local rifle, vest, bandage = Traders.make("ar556_sentry", uid), new("vest_soft"), new("bandage")
		rifle.durability, vest.durability = 40, 3
		local mine = account({ rifle, vest, bandage, new("marks", 200000) })
		local cost = Deals.repairs(Traders.get("tinker"), { rifle, vest, bandage })
		for _, item in { rifle, vest } do
			local whole = Inventory.copy(item)
			whole.durability = nil
			assert(Traders.repair(item) < Traders.value(whole) and Traders.repair(whole) == nil)
			for _, trader in Traders.list do
				local before, after = Traders.worth(trader, item), Traders.worth(trader, whole)
				assert(before == nil or after - before < Traders.repair(item), trader.id)
			end
		end
		assert(Deals.repair(mine, "quartermaster", { rifle.uid }) == "whole")
		assert(Deals.repair(mine, "tinker", { bandage.uid }) == "whole")
		assert(Deals.repair(mine, "tinker", { rifle.uid, rifle.uid }) == "gone")
		assert(Deals.repair(mine, "tinker", { rifle.uid, vest.uid, bandage.uid }) == nil)
		assert(count(mine.stash, "marks") == 200000 - cost)
		local there = Inventory.find(mine.stash, vest.uid).item
		assert(there.durability == Items.get("vest_soft").armor.durability)
		assert(Traders.condition(Inventory.find(mine.stash, rifle.uid).item) == 1)
		there.durability = 1
		Deals.pay(mine.stash, "marks", count(mine.stash, "marks"))
		assert(Deals.repair(mine, "tinker", { vest.uid }) == "money" and there.durability == 1)
	end,
	["what is worn is made whole without taking it off"] = function()
		local rifle, vest, spare = Traders.make("ar556_sentry", uid), new("vest_soft"), new("vest_soft")
		local person = new("@person")
		person.parts = { primary = rifle, armor = vest }
		rifle.durability = 97
		assert(Deals.damage(person) == nil, "a scratch")
		vest.durability, spare.durability = 3, 2
		local mine = account({ spare, new("marks", 100) })
		local damage = Deals.damage(person)
		assert(damage.count == 1 and damage.worst == "vest_soft" and damage.left < 0.2)
		assert(Deals.damage(person, { guns = 1, armor = 0.5 }).price <= math.ceil(damage.price / 2))
		assert(Deals.mend(mine, person) == "money" and vest.durability == 3)
		mine = account({ spare, new("marks", 90000) })
		assert(Deals.mend(mine, person) == nil and Deals.damage(person) == nil)
		assert(Traders.condition(vest) == 1 and rifle.durability == 97 and spare.durability == 2)
		assert(count(mine.stash, "marks") == 90000 - damage.price)
		assert(Deals.mend(mine, person) == "whole" and count(mine.stash, "marks") == 90000 - damage.price)
	end,
	["a bag with something in it isn't bought"] = function()
		local bag: any = { uid = "bag", id = "bandage", uses = 1, grids = { { { item = new("pliers") } } } }
		local worth, why = Traders.worth(Traders.get("ilse"), bag)
		assert(worth == nil and why == "filled")
	end,
	["the screen fits every window and shows the same deal the server makes"] = function()
		local Layout = harness.shared("Traders/TraderLayout")
		local Sheet = harness.shared("Menu/Sheet")
		local coin = new("silver_coin")
		local mine = account({ coin, new("marks", 9000), new("pliers") }, 2)
		local function solve(w: number, h: number, more: any): (any, any)
			local view: any = {
				width = w,
				height = h,
				now = NOW,
				stash = mine.stash,
				records = mine.traders,
				progress = mine.progress,
				trader = "ilse",
				count = 1,
				mode = if more.given then "sell" else "buy",
				given = {},
				scroll = { goods = 0, given = 0, stash = 0 },
			}
			for key, value in more do
				view[key] = value
			end
			return Layout.solve(view)
		end
		local function has(sheet: any, action: string): any
			for _, e in sheet do
				if e.action and e.action.name == action then
					return e
				end
			end
			return nil
		end
		for _, size in { { 1920, 1080 }, { 1280, 720 }, { 1366, 768 }, { 2560, 1080 }, { 800, 600 } } do
			for _, trader in Traders.list do
				local offers = Traders.offers(trader.id)
				for i = 1, #offers, math.ceil(#offers / 12) do
					local offer = offers[i]
					local sheet, areas = solve(size[1], size[2], { trader = trader.id, pick = offer.id })
					for _, list in areas.lists do
						assert(list.x >= 0 and list.x + list.w <= size[1] and list.h >= 0)
					end
					for _, e in sheet do
						assert(e.soft or e.picture or e.text or e.x + e.w <= size[1] + 1, "off the screen")
					end
					local go = has(sheet, "go")
					assert(go.action.arg == "raid", "the tabs lead to the other pages")
					local can = Deals.check(mine.stash, mine.traders[trader.id], mine.progress, offer, 1, NOW)
						== nil
					assert((has(sheet, "buy") ~= nil) == can, `{trader.id} {offer.id}`)
				end
			end
		end
		-- What the hideout takes is only spoken of when selling leaves too little.
		local function warned(takes: number): boolean
			local view = { trader = "broker", given = { coin.uid }, takes = { [coin.id] = takes } }
			for _, e in solve(1920, 1080, view) do
				if e.text and string.find(e.text, "Your hideout needs this") then
					return true
				end
			end
			return false
		end
		assert(warned(1) and not warned(0))
		local sheet = solve(1920, 1080, { trader = "broker", given = { coin.uid } })
		assert(has(sheet, "sell"))
		sheet = solve(1920, 1080, { trader = "ilse", given = { coin.uid } })
		assert(has(sheet, "sell") == nil, "she doesn't want it")
		local all, food = solve(1920, 1080, {}), solve(1920, 1080, { filter = "food" })
		assert(#food < #all and has(food, "pick").action.arg == "ration_can")
		-- Gun parts can be told apart by where on the gun they go.
		local Gunsmith = harness.shared("Gunsmith")
		local kinds, seenKinds = {}, 0
		for _, e in solve(1920, 1080, { trader = "tinker" }) do
			if e.action and e.action.name == "filter" and e.action.arg then
				table.insert(kinds, e.action.arg)
			end
		end
		assert(table.find(kinds, "sight") and table.find(kinds, "muzzle") and table.find(kinds, "stock"))
		for _, kind in kinds do
			local goods = 0
			for _, e in solve(1920, 1080, { trader = "tinker", filter = kind }) do
				if e.action and e.action.name == "pick" then
					goods += 1
					local offer = Traders.offer("tinker", e.action.arg)
					local part = Gunsmith.part(offer.item)
					assert(kind ~= "muzzle" or part.kind == "muzzle" or part.kind == "suppressor", offer.item)
				end
			end
			seenKinds += if goods > 0 then 1 else 0
		end
		assert(seenKinds == #kinds, "a button with nothing behind it")
		-- Scrolled under the buttons, a tile can't be clicked there.
		local tall, areas =
			solve(1920, 1080, { trader = "quartermaster", scroll = { goods = 60, given = 0, stash = 0 } })
		local first, goods = has(tall, "pick"), areas.lists.goods
		assert(first.y < goods.y and first.y + first.h > goods.y)
		local under = Sheet.at(tall, first.x + 5, goods.y - 20)
		assert(under == nil or under.name == "filter")
		assert(Sheet.at(tall, first.x + 5, first.y + first.h - 3).name == "pick")
		-- A stash shows what a trader gives for each thing.
		local shows = false
		for _, e in solve(1920, 1080, { trader = "broker", given = {} }) do
			shows = shows
				or (
					e.text == Sheet.number(Traders.pays("crowns", Traders.worth(Traders.get("broker"), coin)))
				)
		end
		assert(shows and has(sheet, "mode").action.arg == "buy")
		-- What you give lies in the stash and in the middle, and can be clicked in both.
		sheet, areas = solve(1920, 1080, { trader = "broker", given = { coin.uid } })
		local seen = {}
		for _, e in sheet do
			if e.action and e.action.name == "give" and e.action.arg == coin.uid then
				for name, list in areas.lists do
					seen[name] = seen[name] or e.x >= list.x and e.x < list.x + list.w
				end
			end
		end
		assert(seen.stash and seen.given and not seen.goods)
	end,
	["a gun weighs on the trader's page what one gets"] = function()
		local Layout = harness.shared("Traders/TraderLayout")
		local mine = account({ new("silver_coin") }, 2)
		local offers, pick = Traders.offers("quartermaster"), nil
		for _, offer in offers do
			pick = pick or (if offer.id == "ar556_sentry" or offer.item == "ar556_sentry" then offer else nil)
		end
		local sheet = Layout.solve({
			width = 1920,
			height = 941,
			now = NOW,
			stash = mine.stash,
			records = mine.traders,
			progress = mine.progress,
			trader = "quartermaster",
			pick = assert(pick).id,
			mode = "buy",
			count = 1,
			given = {},
			scroll = { goods = 0, given = 0, stash = 0 },
		})
		local kg = string.format("%.2f kg", harness.shared("Guns").get("ar556_sentry").weight)
		local said = false
		for _, e in sheet do
			said = said or e.text == kg
		end
		assert(said, `not {kg}`)
	end,
	["the trader is seen through a hole that nothing covers, from the front"] = function()
		local Layout = harness.shared("Traders/TraderLayout")
		local Set, Stand = harness.shared("Menu/Set"), harness.shared("Menu/Stand")
		local mine = account({ new("silver_coin") }, 2)
		local head = Stand.trade(0).parts.Head.Position
		for _, size in { { 1920, 941 }, { 1280, 720 }, { 1190, 893 }, { 2560, 1080 } } do
			for scroll = 0, 900, 45 do
				local sheet, areas = Layout.solve({
					width = size[1],
					height = size[2],
					now = NOW,
					stash = mine.stash,
					records = mine.traders,
					trader = "quartermaster",
					mode = "buy",
					count = 1,
					given = {},
					scroll = { goods = scroll, given = 0, stash = 0 },
				})
				local hole = areas.portrait
				for _, e in sheet do
					local top, bottom = e.y, e.y + e.h
					if e.cut then
						top, bottom = math.max(top, e.cut[1]), math.min(bottom, e.cut[2])
					end
					local over = e.x < hole.x + hole.w
						and e.x + e.w > hole.x
						and top < hole.y + hole.h
						and bottom > hole.y
					local face = e.picture == "trader_quartermaster"
					assert(not over or face or not (e.fill or e.text or e.picture), "in front of the trader")
				end
			end
			local _, areas = Layout.solve({
				width = size[1],
				height = size[2],
				now = NOW,
				stash = mine.stash,
				records = mine.traders,
				trader = "ilse",
				mode = "sell",
				count = 1,
				given = {},
				scroll = { goods = 0, given = 0, stash = 0 },
			})
			local hole, aspect = areas.portrait, size[1] / size[2]
			local x = (hole.x + hole.w / 2) / size[1]
			local shot = Set.portrait(x, hole.y / size[2], (hole.y + hole.h) / size[2], aspect)
			local camera = Set.camera(shot, aspect)
			local half = math.tan(math.rad(shot.field / 2))
			local to = camera:PointToObjectSpace(head)
			local across = (0.5 + to.X / -to.Z / half / aspect / 2) * size[1]
			local down = (0.5 - to.Y / -to.Z / half / 2) * size[2]
			assert(math.abs(across - hole.x - hole.w / 2) < hole.w * 0.12, `sideways {across}`)
			local share = (down - hole.y) / hole.h
			assert(share > 0.25 and share < 0.55, `the head is at {share}`)
			assert(math.abs(camera.Position.X) < 2, `from the side: {camera.Position}`)
			assert(camera.Position.Y > 4 and camera.Position.Y < 10, `{camera.Position}`)
		end
	end,
	["a deal in the lobby changes the save and the screen"] = function()
		local world, inventory, saves, player = start()
		inventory.lobby(player)
		local data = saves.data(player)
		local before = count(data.stash, "marks")
		assert(before > 0, "a new player has something to spend")
		world.ask(player, "TraderAsk", "look")
		assert(world.last(player, "TraderState"))
		world.ask(player, "TraderAsk", "buy", "ilse", "tourniquet", 1)
		assert(world.last(player, "TraderNo") == nil, tostring((world.last(player, "TraderNo") or {})[1]))
		assert(count(data.stash, "marks") == before - 4500 and count(data.stash, "tourniquet") >= 1)
		assert(world.last(player, "TraderState")[1].ilse.bought.tourniquet == 1)
		local told = false
		for _, message in world.sent do
			told = told or (message.name == "InventoryRoot" and message.args[1] == data.stash.uid)
		end
		assert(told and inventory.person(player) == data.person)
	end,
	["no deals in a raid, and none with someone else's things"] = function()
		local world, inventory, saves, player = start()
		inventory.wear(player, saves.enter(player))
		local data = saves.data(player)
		local before = count(data.stash, "marks")
		world.ask(player, "TraderAsk", "buy", "ilse", "tourniquet", 1)
		assert(count(data.stash, "marks") == before)
		local a, b = world.join(2, Vector3.new(0, 3, 0)), world.join(3, Vector3.new(0, 3, 0))
		inventory.lobby(a)
		inventory.lobby(b)
		local coin = new("silver_coin")
		Inventory.add(saves.data(a).stash, coin)
		world.ask(b, "TraderAsk", "sell", "broker", { coin.uid })
		assert(world.last(b, "TraderNo")[1] == "gone" and count(saves.data(a).stash, "silver_coin") == 1)
	end,
	["nonsense asks do nothing and break nothing"] = function()
		local world, inventory, saves, player = start()
		inventory.lobby(player)
		local before = count(saves.data(player).stash, "marks")
		local junk: { any } =
			{ 0 / 0, -1, 0.5, "", "ilse", "bandage", {}, { 5 }, { a = "b" }, true, math.huge }
		for _, name in { "buy", "sell", "repair", "look", "nothing", 5, {} } :: { any } do
			for _, a in junk do
				for _, b in junk do
					world.pass(0.25)
					world.ask(player, "TraderAsk", name, a, b, a)
					world.ask(player, "TraderAsk", name, "ilse", "bandage", a)
				end
			end
		end
		assert(count(saves.data(player).stash, "marks") == before)
	end,
}
