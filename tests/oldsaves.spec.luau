--!strict
-- Saves from before an update: things that aren't in the game any more, in every
-- place a save can have them. They must not break or double anything else.
local arena = require("./arena")
local harness = require("./harness")
local screens = require("./screens")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Levels = harness.shared("Progress/Levels")

local FAR = 4_000_000_000
local ROUND = "ammo_556_fmj"

local function gone(uid: string): any
	return { id = "gone_thing", uid = uid, found = true, count = 3 }
end

local function count(root: any, id: string): number
	local total = 0
	Inventory.walk(root, function(item)
		total += if item.id == id then 1 else 0
		return false
	end)
	return total
end

return {
	["things that don't exist any more break nothing"] = function()
		local game: any = Server.shared()
		game.places = { lobby = 1, raid = 2 }
		local world = Server.new(game)
		world.boot({}, "hideout")
		local first = world.join(1)
		world.pass(1)
		world.quit(first)
		local data = game.saved.player_1
		data.progress.xp = Levels.start(20)
		data.parcels = {
			{
				id = "p1",
				from = "market",
				at = 0,
				till = FAR,
				items = { Inventory.new("tea_tin", "t"), gone("a") },
			},
			{ id = "p2", from = "drifter", at = 0, till = FAR, items = { gone("b") } },
		}
		data.offers = {
			{ id = "o1", shelf = "medical", price = 10, till = 0, item = gone("c") },
			{ id = "o2", shelf = "gone_shelf", price = 10, till = FAR, item = gone("d") },
		}
		data.deals = { { id = "d1", shelf = "medical", offer = "x1", price = 55 } }
		game.market.medical = {
			{
				id = "x1",
				seller = 2,
				name = "z",
				price = 55,
				till = FAR,
				item = gone("e"),
				buyer = 1,
				deal = "d1",
			},
			{ id = "x2", seller = 2, name = "z", price = 5, till = FAR, item = gone("f") },
		}
		data.hideout.rooms = { guns = 1, gear = 1, trophies = 1, gone_room = 2, wall = 6 }
		data.hideout.work = { wall = 1 }
		data.hideout.guns = { gone("g") }
		data.hideout.stands = { { head = gone("h") } }
		data.hideout.shown = { "gone_trophy" }
		data.hideout.jobs.runner =
			{ recipe = "gone_errand", ready = 0, took = 1, brings = { { id = "gone_thing", count = 1 } } }
		data.traders.gone_trader = { rep = 3 }
		data.keys["4"] = "gone_thing"
		data.uniform = "gone_uniform"
		for _, name in { "ends", "stamp", "injuries" } do
			data[name] = nil -- from before these existed
		end

		local player = world.join(1)
		world.pass(20)
		data = game.saved.player_1
		local function ask(...: any)
			world.ask(player, ...)
			world.pass(2)
		end
		assert(data.hideout.rooms.wall == 4 and data.hideout.work.wall == nil, "more levels than there are")
		local had = count(data.stash, "tea_tin")
		ask("InsuranceAsk", "collect", "p1")
		ask("InsuranceAsk", "collect", "p1")
		ask("InsuranceAsk", "collect", "p2")
		assert(count(data.stash, "tea_tin") == had + 1, "the good things in a parcel come once")
		ask("MarketAsk", "look", "medical", nil, 1)
		for _, row in world.last(player, "MarketRows")[3].rows do
			assert(row.seller == 0, "it is still for sale")
		end
		ask("MarketAsk", "buy", "medical", "x2", 5)
		ask("HideoutAsk", "unrack", "g")
		ask("HideoutAsk", "swap", "1")
		ask("HideoutAsk", "swap", "1")
		ask("HideoutAsk", "unhang", "gone_trophy")
		ask("HideoutAsk", "collect", "runner")
		assert(data.hideout.jobs.runner == nil and #data.hideout.shown == 0)
		assert(#data.offers == 0 and #data.deals == 0 and #data.unknown >= 4)
		screens.all(arena.random(1), data, 1, world.last(player, "LobbyState")[1], game.market, 1_800_000_100)
		world.quit(player)
		assert(world.join(1).kicked == nil)
	end,
	["a gun that takes more cells now comes in a parcel when the stash is full"] = function()
		for _, free in { false, true } do
			local game: any = Server.shared()
			local world = Server.new(game)
			world.boot({}, "hideout")
			local first = world.join(1)
			world.pass(1)
			world.quit(first)
			local data = game.saved.player_1
			local made = 0
			local gun = harness.shared("Traders").make("ar556_sentry", function()
				made += 1
				return `grown{made}`
			end)
			if free then
				Inventory.walk(gun, function(part)
					part.issued = true
					return false
				end)
			end
			-- Bought, on a gun that may have been free.
			gun.parts.muzzle = Inventory.new("supp_556_long", "bought")
			local grid = { { item = gun, x = 0, y = 0, turned = false } }
			for x = 0, 9 do
				for y = 0, 29 do
					if x >= 5 or y >= 2 then
						local tape = Inventory.new("duct_tape", `t{x}_{y}`)
						table.insert(grid, { item = tape, x = x, y = y, turned = false })
					end
				end
			end
			data.stash.grids[1] = grid
			world.join(1)
			world.pass(5)
			data = game.saved.player_1
			assert(count(data.stash, "duct_tape") == 290, "something was pushed out")
			local parcel = data.parcels[#data.parcels]
			assert(parcel and Inventory.contains(parcel.items[1], "bought"), "the suppressor is lost")
			assert(#data.lost == 0)
		end
	end,
	["good things from a bag that is gone wait in a parcel when the stash is full"] = function()
		local game: any = Server.shared()
		local world = Server.new(game)
		world.boot({}, "hideout")
		local first = world.join(1)
		world.pass(1)
		world.quit(first)
		local data = game.saved.player_1
		local bag = gone("bag")
		local gun = Inventory.new("ar556_sentry", "gun")
		gun.parts = { magazine = gone("magazine") }
		bag.grids = {
			{ { item = Inventory.new("tea_tin", "inside"), x = 0, y = 0 }, { item = gun, x = 0, y = 2 } },
		}
		local n = 0
		repeat
			n += 1
		until Inventory.add(data.stash, Inventory.new("bandage", `b{n}`))
		data.person.parts = data.person.parts or {}
		data.person.parts.backpack = bag
		for _ = 1, 2 do
			local player = world.join(1)
			world.pass(1)
			world.quit(player)
		end
		data = game.saved.player_1
		assert(#data.unknown == 2, `{#data.unknown} put aside`)
		assert(data.unknown[1].uid == "bag" and data.unknown[2].uid == "magazine")
		assert(#data.parcels == 1 and data.parcels[1].from == "stash", "not one parcel")
		local items = data.parcels[1].items
		assert(#items == 2 and items[1].id == "tea_tin" and items[2].id == "ar556_sentry")
	end,
	["a stack that was bigger once comes as several"] = function()
		local game: any = Server.shared()
		local world = Server.new(game)
		world.boot({}, "hideout")
		local first = world.join(1)
		world.pass(1)
		world.quit(first)
		local data = game.saved.player_1
		local function total(): number
			local all = 0
			Inventory.walk(data.stash, function(item)
				all += if item.id == ROUND then Inventory.count(item) else 0
				return false
			end)
			return all
		end
		local had = total()
		local pile = Inventory.new(ROUND, "pile")
		assert(Inventory.add(data.stash, pile) == nil and total() == had + 1)
		local parcel = Inventory.new(ROUND, "parcel")
		local there = Inventory.find(data.stash, "pile")
		pile = if there then there.item else pile
		pile.count, parcel.count = 250, 130
		had = total()
		data.parcels = { { id = "p", from = "insurance", at = 0, till = FAR, items = { parcel } } }
		local player = world.join(1)
		world.pass(1)
		data = game.saved.player_1
		assert(total() == had, `{had} rounds are {total()} now`)
		world.ask(player, "InsuranceAsk", "collect", "p")
		world.pass(2)
		assert(total() == had + 130 and #data.lost == 0, `{had + 130} rounds are {total()} now`)
		assert(#Inventory.repair(data.stash) == 0)
	end,
	["good things from a bag that is gone come out of a parcel too"] = function()
		local game: any = Server.shared()
		local world = Server.new(game)
		world.boot({}, "hideout")
		local first = world.join(1)
		world.pass(1)
		world.quit(first)
		local data = game.saved.player_1
		local bag = gone("bag")
		bag.grids = { { { item = Inventory.new("tea_tin", "inside"), x = 0, y = 0 } } }
		data.parcels = { { id = "p", from = "insurance", at = 0, till = FAR, items = { bag } } }
		local player = world.join(1)
		world.pass(1)
		data = game.saved.player_1
		local had = count(data.stash, "tea_tin")
		world.ask(player, "InsuranceAsk", "collect", "p")
		world.pass(2)
		assert(count(data.stash, "tea_tin") == had + 1, "the tea is lost")
		assert(#data.parcels == 0 and #data.unknown == 1 and data.unknown[1].uid == "bag")
	end,
	["a kind of round that is gone is out of the gun"] = function()
		local gun = Inventory.new("ar556_sentry", "gun")
		gun.chamber, gun.rounds = "gone_round", { ROUND, "gone_round", ROUND }
		Inventory.repair(gun)
		assert(gun.chamber == nil and #gun.rounds == 2)
	end,
	["a gun with a wrong count stays one gun"] = function()
		local stash = Inventory.new("@stash", "stash")
		local gun = Inventory.new("ar556_sentry", "gun")
		gun.parts, gun.count = {}, 50
		assert(Inventory.add(stash, gun) == nil)
		local n = 0
		local loose = Inventory.repair(stash, function()
			n += 1
			return `new{n}`
		end)
		assert(#loose == 0 and n == 0 and count(stash, "ar556_sentry") == 1)
	end,
	["two things with one uid both stay, and copies don't"] = function()
		local game: any = Server.shared()
		local world = Server.new(game)
		world.boot({}, "hideout")
		local first = world.join(1)
		world.pass(1)
		world.quit(first)
		local data = game.saved.player_1
		local function add(holder: any, id: string, uid: string)
			assert(Inventory.stow(holder, Inventory.new(id, uid)) == nil, "no room")
		end
		add(data.person, "bandage", "one")
		add(data.stash, "tea_tin", "one")
		add(data.person, "bandage", "two")
		add(data.stash, "bandage", "two")
		local worn, kept = count(data.person, "bandage"), count(data.stash, "bandage")
		local tins = count(data.stash, "tea_tin")
		world.join(1)
		world.pass(1)
		data = game.saved.player_1
		assert(count(data.stash, "tea_tin") == tins and not Inventory.contains(data.stash, "one"))
		assert(count(data.person, "bandage") == worn and count(data.stash, "bandage") == kept - 1)
		assert(#data.lost == 1 and data.lost[1].uid == "two", "the copy isn't kept for support")
	end,
	["a save with gear or money of the wrong kind is left alone"] = function()
		for _, break_ in
			{
				function(data: any)
					data.traders = 5
				end,
				function(data: any)
					data.progress.xp = "many"
				end,
			}
		do
			local game: any = Server.shared()
			local world = Server.new(game)
			world.boot({}, "hideout")
			local first = world.join(1)
			world.pass(1)
			world.quit(first)
			break_(game.saved.player_1)
			local player = world.join(1)
			world.pass(1)
			assert(player.kicked ~= nil, "plays on with half a save")
			assert(#game.saved.player_1.stash.grids > 0 and #game.saved.player_1.lost == 0)
			world.warned = nil
		end
	end,
	["a grown stash stays as big, and one that lost its name holds all it held"] = function()
		for _, name in { "@stash_3", 7 :: any } do
			local game: any = Server.shared()
			local world = Server.new(game)
			world.boot({}, "hideout")
			local first = world.join(1)
			world.pass(1)
			world.quit(first)
			local data = game.saved.player_1
			data.hideout.rooms.stash = 3
			data.stash.id = "@stash_3"
			data.stash.grids[1][1].y = 50
			local things = #data.stash.grids[1]
			data.stash.id = name
			world.join(1)
			world.pass(1)
			data = game.saved.player_1
			assert(data.stash.id == "@stash_3", data.stash.id)
			assert(#data.stash.grids[1] == things and #data.parcels == 0)
			assert(data.stash.grids[1][1].y == 50)
		end
	end,
}
