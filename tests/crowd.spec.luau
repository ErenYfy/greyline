--!strict
-- Pretend players let loose on the real servers. For a longer hunt raise
-- PLAYERS and SECONDS and try other seeds.
local arena = require("./arena")
local crowd = require("./crowd")
local harness = require("./harness")
local Server = require("./server")
local Extras = harness.shared("Hideout/Extras")
local Hideout = harness.shared("Hideout")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Levels = harness.shared("Progress/Levels")
local Market = harness.shared("Economy/Market")
local Money = harness.shared("Economy/Money")
local Quests = harness.shared("Progress/Quests")
local Traders = harness.shared("Traders")

local PLAYERS, SECONDS = 8, 15

local function play(seed: number)
	local raid = crowd.new(PLAYERS, seed)
	local world = raid.world
	local ends, checkAt = world.now + SECONDS, 0
	while world.now < ends do
		raid:step()
		if world.now >= checkAt then
			checkAt = world.now + 0.5
			raid:check()
		end
		if raid.random() < 0.01 then
			local id = 1 + math.floor(raid.random() * PLAYERS)
			if raid.players[id] then
				raid:quit(id)
			else
				raid:join(id)
			end
		end
	end
	assert(world.warned == nil, world.warned)
end

return {
	["a raid of cheaters, fights and quitting loses and doubles nothing"] = function()
		play(51)
	end,
	["moving things about in the lobby loses and doubles nothing"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local random = arena.random(7)
		local data = world.load("Saves").data(player)
		for _, slot in { "rig", "backpack" } do
			for _, def in Items.list do
				local place = { holder = data.person.uid, slot = slot }
				if Inventory.put(data.person, Inventory.new(def.id, slot), place) == nil then
					break
				end
			end
		end
		for i = 1, 22 do
			local def = Items.list[math.floor(random() * #Items.list) + 1]
			Inventory.add(data.stash, Inventory.new(def.id, `extra_{i}`))
		end
		local quests = data.progress.quests
		quests.ilse_shop = { counts = { 1, 1 } }

		local function count(): (number, { [string]: string }, { any })
			local rounds, where, list = 0, {}, {}
			for name, root in { person = data.person, stash = data.stash } do
				rounds += crowd.amount(root)
				Inventory.walk(root, function(item)
					assert(where[item.uid] == nil, `{item.id} is in {where[item.uid]} and in {name}`)
					where[item.uid] = name
					table.insert(list, { root = root, item = item })
					return false
				end)
				assert(#Inventory.repair(Inventory.copy(root)) == 0)
			end
			return rounds, where, list
		end
		-- As often from the person as from the much fuller stash.
		local function some(list: { any }, roomy: boolean): any
			local root = if random() < 0.5 then data.person else data.stash
			while true do
				local one = list[1 + math.floor(random() * #list)]
				if one.root == root and (not roomy or one.item.grids) then
					return one
				end
			end
		end
		local before, _, list = count()
		local moved, fitted = 0, 0
		local fit = Inventory.fit
		function Inventory.fit(...: any): any
			local problem = fit(...)
			fitted += if problem then 0 else 1
			return problem
		end
		-- Longer when chance didn't bring enough of everything.
		for step = 1, 5000 do
			if step > 1000 and moved > 20 and fitted > 10 then
				break
			end
			local a, b = some(list, false), some(list, random() < 0.8)
			local slots = { "rig", "backpack", "primary", "holster", "magazine", "helmet" }
			local holder = if random() < 0.6 then b.root else b.item
			local wide = if holder == data.stash then 10 else 3
			local target: any = { holder = b.item.uid, slot = slots[1 + math.floor(random() * #slots)] }
			if random() < 0.7 then
				target = {
					holder = holder.uid,
					grid = if random() < 0.7 then 1 else 2,
					x = math.floor(random() * wide),
					y = math.floor(random() * wide),
					turned = random() < 0.5,
				}
			end
			local roll, ask = random(), nil
			if roll < 0.2 then
				ask = { "pick", a.root.uid, a.item.uid }
			elseif roll < 0.7 then
				local part = if (a.item.count or 1) > 1 and random() < 0.5
					then math.floor(random() * 20)
					else nil
				ask = { "move", a.root.uid, a.item.uid, b.root.uid, target, part }
			elseif roll < 0.74 then
				ask = { "merge", a.root.uid, a.item.uid, b.root.uid, b.item.uid }
			elseif roll < 0.84 then
				-- A part on a gun, or off it.
				local loose = {}
				for _, one in list do
					if one.root == a.root then
						table.insert(loose, one.item)
					end
				end
				local fits = {}
				for _, one in list do
					for _, fit in crowd.fits(one.item, loose) do
						table.insert(fits, { on = one, slot = fit.slot, part = fit.part or {} })
					end
				end
				local fit = fits[1 + math.floor(random() * #fits)]
				ask = { "fit", a.root.uid, fit.part.uid, fit.on.root.uid, fit.on.item.uid, fit.slot }
			elseif roll < 0.88 then
				ask = { "load", a.root.uid, a.item.uid, b.item.uid, 30 }
			elseif roll < 0.9 then
				ask = { "unload", a.item.uid }
			elseif roll < 0.94 then
				ask = { "send", a.root.uid, a.item.uid, b.root.uid }
			elseif roll < 0.97 then
				ask = {
					"swap",
					a.root.uid,
					a.item.uid,
					b.root.uid,
					b.root.uid,
					slots[1 + math.floor(random() * #slots)],
				}
			else
				ask = { "drop", a.item.uid }
			end
			if step % 2 == 0 then
				table.insert(ask, 1, step) -- the way client/InventoryClient does it
			end
			world.ask(player, "InventoryAsk", table.unpack(ask, 1, 7))
			world.pass(0.1)
			local rounds, where, now = count()
			assert(rounds == before, `{before} rounds and coins became {rounds} after {ask[1]}`)
			for _, old in list do
				local def = Items.get(old.item.id)
				assert(where[old.item.uid] or (def and def.stack > 1), `{old.item.id} is gone after {ask[1]}`)
				if where[old.item.uid] and data[where[old.item.uid]] ~= old.root then
					moved += 1
				end
			end
			list = now
		end
		assert(moved > 20, `only {moved} things moved`)
		assert(fitted > 10, `only {fitted} gun parts changed`)
		Inventory.fit = fit
		crowd.storable(data, "save")
		-- A reward comes once, however often it is asked for.
		for _ = 1, 5 do
			world.ask(player, "ProgressAsk", "finish", "ilse_shop")
			world.pass(0.5)
		end
		local xp = data.progress.xp
		world.ask(player, "ProgressAsk", "finish", "ilse_shop")
		assert(data.progress.xp == xp and xp <= 1800)
	end,
	["nonsense at the desks of the lobby breaks nothing"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local data = world.load("Saves").data(player)
		data.progress.xp = Levels.start(12)
		for _, id in
			{ "generator", "workbench", "stash", "gym", "runner", "hatch", "trophies", "guns", "gear" }
		do
			data.hideout.rooms[id] = 1
		end
		for i = 1, 3 do
			local stack = Inventory.new("marks", `rich_{i}`)
			stack.count, stack.found = 400000, true
			assert(Inventory.add(data.stash, stack) == nil)
		end
		local random = arena.random(9)
		local self = { random = random, world = world, server = world.load("InventoryServer") }
		local function any(list: { any }): any
			return list[1 + math.floor(random() * #list)]
		end
		local desks = {
			TraderAsk = { "look", "buy", "sell", "repair" },
			HideoutAsk = {
				"build",
				"finish",
				"errand",
				"all",
				"make",
				"collect",
				"fuel",
				"switch",
				"workout",
				"send",
				"hang",
				"unhang",
				"rack",
				"unrack",
				"swap",
				"leave",
			},
			ProgressAsk = { "take", "give", "finish" },
			InsuranceAsk = { "insure", "collect" },
			MarketAsk = { "look", "buy", "sell", "close" },
			LobbyAsk = {
				"invite",
				"accept",
				"leave",
				"start",
				"stop",
				"ready",
				"kick",
				"late",
				"practice",
				"drift",
				"look",
			},
			Uniform = { "uniform_combat_multi" },
			Injuries = { "" },
			GunBuilds = { "save", "put", "forget" },
			Outfits = { "save", "over", "forget", "wear", "fill", "mend", "again", "care", "spare" },
			Mail = { "ilse", "market" },
			QuickKeys = { "4", "9" },
			Wanted = { "wrench", "marks" },
			Boards = { "" },
			Soldier = { "Somebody" },
			Settings = { "" },
			InventoryAsk = {
				"move",
				"merge",
				"send",
				"empty",
				"swap",
				"load",
				"unload",
				"unpack",
				"fit",
				"examine",
				"stop",
			},
		}
		local names, ids = {}, {}
		for name in desks do
			table.insert(names, name)
		end
		table.sort(names)
		for _, trader in Traders.list do
			table.insert(ids, trader.id)
		end
		for _, room in Hideout.list do
			table.insert(ids, room.id)
		end
		for _, recipe in Hideout.recipes do
			table.insert(ids, recipe.id)
		end
		for _, id in { "strength", "near", "1", "old_watch", "silver_coin" } do
			table.insert(ids, id)
		end
		for _, quest in Quests.offered("ilse") do
			table.insert(ids, quest.id)
		end
		local bought = 0
		for round = 1, 3000 do
			local desk = any(names)
			local first = if random() < 0.9 then any(desks[desk]) else crowd.junk(self, 0)
			local args: { any } = { first }
			for i = 2, 4 do
				local roll = random()
				if roll < 0.35 then
					args[i] = any(ids)
				elseif roll < 0.45 then
					args[i] = any(Items.list).id
				elseif roll < 0.55 then
					args[i] = 1 + math.floor(random() * 5)
				elseif roll < 0.7 then
					local uids = {}
					for _, root in { data.stash, table.unpack(data.hideout.guns) } do
						Inventory.walk(root, function(item)
							table.insert(uids, item.uid)
							return false
						end)
					end
					args[i] = if random() < 0.5 then { any(uids) } else any(uids)
				else
					args[i] = crowd.junk(self, 0)
				end
			end
			if desk == "InventoryAsk" and random() < 0.5 then
				table.insert(args, 1, if random() < 0.7 then round else crowd.junk(self, 0))
			end
			if desk == "TraderAsk" and first == "buy" and random() < 0.7 then
				local trader = any(Traders.list).id
				args = { "buy", trader, any(Traders.offers(trader)).id, 1 + math.floor(random() * 3) }
			end
			local before = #data.stash.grids[1]
			world.ask(player, desk, table.unpack(args, 1, 5))
			world.pass(0.2)
			bought += if desk == "TraderAsk" and #data.stash.grids[1] > before then 1 else 0
			crowd.storable(data, "save")
			local seen: { [string]: boolean } = {}
			for _, root in { data.person, data.stash, table.unpack(Extras.kept(data.hideout)) } do
				assert(#Inventory.repair(Inventory.copy(root)) == 0)
				Inventory.walk(root, function(item)
					assert(not seen[item.uid], `{item.id} is there twice after {desk} {first}`)
					local count = Inventory.count(item)
					assert(count >= 1 and count % 1 == 0, `{count} {item.id} after {desk} {first}`)
					seen[item.uid] = true
					return false
				end)
			end
		end
		assert(bought > 5, `only {bought} things bought`)
		assert(world.warned == nil, world.warned)
	end,
	["trading on two servers, also while changing servers, loses and doubles nothing"] = function()
		local random = arena.random(5)
		local shared = Server.shared()
		local worlds = { Server.new(shared), Server.new(shared) }
		for _, world in worlds do
			world.boot({}, "hideout")
		end
		local where: { [number]: any } = {}
		local function save(id: number): any
			return shared.saved[`player_{id}`]
		end
		local function join(id: number, world: any)
			where[id] = { world = world, player = world.join(id) }
		end
		for id = 1, 4 do
			join(id, worlds[1])
			save(id).progress.xp = Levels.start(10)
			for i = 1, 12 do
				local item = Inventory.new(if i > 6 then "bandage" else "marks", `mine_{id}_{i}`)
				item.found, item.count = true, if i > 6 then item.count else 1000
				assert(Inventory.add(save(id).stash, item) == nil)
			end
		end
		local fees, asked = 0, nil :: number?
		local fee, take, make = Market.fee, Money.take, Money.make
		function Market.fee(...: any): number
			asked = fee(...)
			return asked :: number
		end
		function Money.take(root: any, price: number): boolean
			local taken = take(root, price)
			fees += if taken and price == asked then price else 0
			asked = nil
			return taken
		end
		-- Every price here is 100 or more, so less is a fee that comes back.
		function Money.make(amount: number, newUid: () -> string): { any }
			fees -= if amount < 100 then amount else 0
			return make(amount, newUid)
		end
		local function totals(): (number, number)
			local money, things = 0, 0
			local function look(root: any)
				money += Money.has(root)
				Inventory.walk(root, function(item)
					things += if item.id == "bandage" then Inventory.count(item) else 0
					assert(Inventory.count(item) % 1 == 0, `{item.count} {item.id}`)
					return false
				end)
			end
			for id = 1, 4 do
				look(save(id).stash)
				look(save(id).person)
				for _, parcel in save(id).parcels do
					for _, item in parcel.items do
						look(item)
					end
				end
			end
			return money, things
		end
		local money, things = totals()
		local sold = 0
		for _ = 1, 500 do
			local id, roll = 1 + math.floor(random() * 4), random()
			local here = where[id]
			for _, world in worlds do
				world.noMarket = random() < 0.1
			end
			local function ask(...: any)
				here.world.ask(here.player, "MarketAsk", ...)
			end
			local function any(list: { any }): any
				return list[1 + math.floor(random() * #list)]
			end
			local shelf = shared.market.medical or {}
			if here == nil or roll < 0.06 then
				-- Sometimes without leaving the other server first.
				if here and random() < 0.5 then
					here.world.quit(here.player)
					where[id] = nil
				else
					join(id, if here and here.world == worlds[1] then worlds[2] else worlds[1])
				end
			elseif roll < 0.45 then
				local item = any(Market.sellable(save(id).stash))
				if item then
					ask("sell", item.uid, 100 + math.floor(random() * 5) * 10)
				end
			elseif roll < 0.9 and #shelf > 0 then
				local offer = any(shelf)
				ask("buy", "medical", offer.id, offer.price + (if random() < 0.2 then 0.5 else 0))
			elseif #save(id).offers > 0 then
				ask("close", any(save(id).offers).id)
			end
			for _, world in worlds do
				world.pass(if random() < 0.5 then 0.1 else 1)
			end
			for _, offer in shared.market.medical or {} do
				sold += if offer.buyer then 1 else 0
			end
		end
		-- Everybody back, and every offer ended.
		for _, world in worlds do
			world.noMarket = false
		end
		for id = 1, 4 do
			if where[id] then
				where[id].world.quit(where[id].player)
			end
			worlds[1].pass(1)
			join(id, worlds[1])
			worlds[1].pass(15)
			for _, own in table.clone(save(id).offers) do
				worlds[1].ask(where[id].player, "MarketAsk", "close", own.id)
				worlds[1].pass(2)
			end
			assert(#save(id).offers == 0, `player {id} still has offers`)
		end
		for id = 1, 4 do -- what the others bought meanwhile
			worlds[1].pass(5)
			assert(#save(id).offers == 0)
		end
		Market.fee, Money.take, Money.make = fee, take, make
		local after, left = totals()
		assert(left == things, `{things} bandages became {left}`)
		assert(after + fees == money, `{money} Marks became {after} and {fees} of fees`)
		assert(fees > 0 and sold > 0)
	end,
}
