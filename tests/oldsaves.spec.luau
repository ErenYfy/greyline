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
		assert(#data.offers == 0 and #data.deals == 0 and #data.unknown == 2)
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
}
