--!strict
-- Every page of the lobby, laid out for what somebody really has. An error in
-- one of them would leave the player with an empty screen.
local harness = require("./harness")
local Deals = harness.shared("Traders/Deals")
local GunsmithLayout = harness.shared("Menu/GunsmithLayout")
local Hideout = harness.shared("Hideout")
local HideoutLayout = harness.shared("Hideout/HideoutLayout")
local InsuranceLayout = harness.shared("Economy/InsuranceLayout")
local Inventory = harness.shared("Inventory")
local InventoryLayout = harness.shared("Menu/InventoryLayout")
local Items = harness.shared("Items")
local LobbyLayout = harness.shared("Raid/LobbyLayout")
local Market = harness.shared("Economy/Market")
local MarketLayout = harness.shared("Economy/MarketLayout")
local PeopleLayout = harness.shared("Traders/PeopleLayout")
local PlayerLayout = harness.shared("Progress/PlayerLayout")
local QuestLayout = harness.shared("Progress/QuestLayout")
local TraderLayout = harness.shared("Traders/TraderLayout")
local Traders = harness.shared("Traders")

local screens = {}

local SIZES = { { 1920, 1080 }, { 1366, 768 }, { 1280, 720 }, { 2560, 1080 }, { 1024, 768 } }
local GUNS = 3 -- looked at each time

local function look(sheet: any, name: string)
	for _, e in sheet do
		for _, key in { "x", "y", "w", "h" } do
			local value = e[key]
			assert(value == value and math.abs(value) < 1e5, `{name}: {key} is {value}`)
		end
		assert(e.w >= 0 and e.h >= 0, `{name}: a box of {e.w} by {e.h}`)
		for _, word in { "nil", "nan", "table:" } do
			assert(not (e.text and string.find(e.text, word, 1, true)), `{name} says {e.text}`)
		end
	end
end

-- `lobby` is the last LobbyState they got, `shelves` the market by shelf.
function screens.all(random: () -> number, data: any, me: number, lobby: any?, shelves: any, now: number)
	local function any(list: { any }): any
		return if #list == 0 then nil else list[1 + math.floor(random() * #list)]
	end
	local size = any(SIZES)
	local function page(layout: any, name: string, view: any)
		view.width, view.height = size[1], size[2]
		view.now, view.unix, view.me = now, now, me
		view.stash, view.person, view.progress = data.stash, data.person, data.progress
		view.news, view.notes = {}, {}
		look((layout.solve(view)), name)
	end

	for _, room in Hideout.list do
		page(HideoutLayout, `hideout {room.id}`, {
			state = Hideout.at(data.hideout, now),
			who = {
				skills = data.progress.skills,
				trust = function(): number
					return 1
				end,
			},
			picked = {},
			page = 0,
			room = room.id,
		})
	end
	page(PeopleLayout, "all traders", { records = data.traders, money = TraderLayout.money(data.stash) })
	for _, trader in Traders.list do
		local sold = {}
		for _, placed in data.stash.grids[1] do
			if random() < 0.2 and #sold < Deals.MOST_SOLD then
				table.insert(sold, placed.item.uid)
			end
		end
		page(TraderLayout, `trader {trader.id}`, {
			records = data.traders,
			trader = trader.id,
			mode = if random() < 0.5 then "buy" else "sell",
			pick = if random() < 0.7 then any(Traders.offers(trader.id)).id else nil,
			count = 1,
			given = sold,
			scroll = { goods = 0, given = 0, stash = 0 },
		})
		page(QuestLayout, `quests of {trader.id}`, { filter = "all", trader = trader.id, scroll = 0 })
	end
	local filter = any(QuestLayout.filters).id
	page(QuestLayout, `{filter} quests`, { filter = filter, scroll = math.floor(random() * 2000) })

	local selling: any = { level = 10, mine = data.offers, count = 1, price = 100, sellPage = 1 }
	selling.tab, selling.counts, selling.sort, selling.kindsFrom = "browse", {}, "price", 0
	for _, shelf in Market.SHELVES do
		local view = table.clone(selling)
		view.shelf, view.found = shelf.id, Market.page(shelves[shelf.id] or {}, nil, 1, now)
		page(MarketLayout, `market {shelf.id}`, view)
	end
	local mine = any(Market.sellable(data.stash))
	selling.shelf, selling.tab, selling.pick = "gun", "add", mine and mine.uid
	page(MarketLayout, "market, selling", table.clone(selling))
	selling.tab = "mine"
	page(MarketLayout, "market, my offers", selling)
	page(InsuranceLayout, "insurance", { parcels = data.parcels, off = {}, page = 1 })
	page(PlayerLayout, "player", { name = "Player", marks = Deals.has(data.stash, "marks") })
	look(
		LobbyLayout.solve(lobby, {
			width = size[1],
			height = size[2],
			now = now,
			loaded = true,
			person = data.person,
			money = Deals.has(data.stash, "marks"),
			xp = data.progress.xp,
			late = false,
			notes = {},
			injuries = { state = data.injuries, speed = 1 },
		}),
		"lobby"
	)
	InventoryLayout.solve({
		width = size[1],
		height = size[2],
		person = data.person,
		others = { data.stash },
		scroll = { worn = 0, carried = 0, other = 0 },
	})
	local guns = 0
	for _, root in { data.person, data.stash } do
		Inventory.walk(root, function(item)
			local def = Items.get(item.id)
			if def and def.gun and guns < GUNS then
				guns += 1
				local out = GunsmithLayout.solve({
					width = size[1],
					height = size[2],
					gun = item,
					owned = {},
					all = true,
					scroll = 0,
					look = { yaw = 0, pitch = 0, near = 1 },
					guns = { { item = item, worn = true } },
				})
				look(out.sheet, `building {item.id}`)
			end
			return false
		end)
	end
end

return screens
