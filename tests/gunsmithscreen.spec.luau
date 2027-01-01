--!strict
local harness = require("./harness")
local Facts = harness.shared("Items/Facts")
local PartShop = harness.shared("Traders/PartShop")
local Gunsmith = harness.shared("Gunsmith")
local Guns = harness.shared("Guns")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Layout = harness.shared("Menu/GunsmithLayout")
local Moves = harness.shared("Menu/InventoryMoves")
local Sheet = harness.shared("Menu/Sheet")

local made = 0
local function uid(): string
	made += 1
	return `s{made}`
end

local function gun(): any
	local item = Inventory.new("ar556_sentry", uid())
	Gunsmith.factory(item, uid)
	return item
end

local function solve(item: any, more: any?): any
	local input: any = {
		width = 1920,
		height = 1080,
		gun = item,
		owned = {},
		all = true,
		scroll = 0,
		look = { yaw = 14, pitch = -6, near = 1 },
		guns = { { item = item, worn = true } },
	}
	for key, value in more or {} do
		input[key] = value
	end
	return Layout.solve(input)
end

local function has(sheet: any, text: string): boolean
	for _, e in sheet do
		if e.text and string.find(e.text, text, 1, true) then
			return true
		end
	end
	return false
end

local function actions(sheet: any, name: string): { any }
	local list = {}
	for _, e in sheet do
		if e.action and e.action.name == name then
			table.insert(list, e)
		end
	end
	return list
end

return {
	["every place has a cell, what is on the gun a point too, and all can be hit"] = function()
		for _, def in Items.list do
			local data = def.gun and Guns.get(def.id)
			if data and Gunsmith.moddable(def.id) then
				local item = Inventory.new(def.id, uid())
				Gunsmith.factory(item, uid)
				for _, size in { { 1920, 1080 }, { 1024, 768 } } do
					local out = solve(item, { width = size[1], height = size[2] })
					local times: { [string]: number } = {}
					for _, e in actions(out.sheet, "place") do
						local arg = e.action.arg
						local hit = Sheet.at(out.sheet, e.x + e.w / 2, e.y + e.h / 2)
						assert(hit and hit.arg.slot == arg.slot, `{def.id}: {arg.slot} is covered`)
						assert(e.w >= 8, `{def.id}: {arg.slot} is hard to hit, {e.w}`)
						local left = Layout.column(harness.Vector2.new(size[1], size[2]), e.x + 1)
						local right = Layout.column(harness.Vector2.new(size[1], size[2]), e.x + e.w - 1)
						assert(left == nil and right == nil, `{def.id}: {arg.slot} is in a list`)
						assert(e.y > 0 and e.y + e.h < size[2])
						local key = arg.holder .. arg.slot
						times[key] = (times[key] or 0) + 1
					end
					for _, spot in Gunsmith.spots(item) do
						local pointed = spot.item ~= nil
							or spot.slot.must == true
							or spot.slot.name == "magazine"
						local wanted = if spot.closed then 0 elseif pointed then 2 else 1
						local got = times[spot.holder.uid .. spot.slot.name] or 0
						assert(got == wanted, `{def.id}: {spot.path} {got}`)
					end
				end
			end
		end
	end,

	["the mouse on a point says what is there"] = function()
		local item = gun()
		local name = Items.get(item.parts.muzzle.id).name
		local over = { holder = item.uid, slot = "muzzle" }
		assert(has(solve(item, { over = over }).sheet, name))
		assert(not has(solve(item).sheet, name))
	end,

	["your parts that fit are found, each with a free place if there is one"] = function()
		local item = gun()
		local owned = { sling_strap = 1, tac_laser = 2, optic_dot_micro = 1, mag_vk47_30 = 1 }
		local before = Gunsmith.look(item)
		local loose, fits = Layout.loose(item, owned)
		assert(fits.sling == 1 and fits["handguard/left"] == 2 and fits["handguard/right"] == 2)
		assert(fits.bayonet == nil and #loose == 3 and Gunsmith.look(item) == before)
		local out = solve(item, { owned = owned, loose = loose, fits = fits })
		local tiles = actions(out.sheet, "part")
		assert(#tiles == 3 and has(out.sheet, "+2"))
		for _, tile in tiles do
			local arg = tile.action.arg
			local trial = Inventory.copy(item)
			local new = Inventory.new(arg.part, uid())
			local old, problem = Gunsmith.swap(trial, arg.holder, arg.slot, new)
			assert(problem == nil and old == nil, arg.part)
		end
	end,

	["without parts of your own the right shows what can be bought"] = function()
		local item = gun()
		local stash = Inventory.new("@stash", uid())
		local shop = PartShop.list(stash, {}, nil, 0)
		local before = Gunsmith.look(item)
		local offers = Layout.offers(item, { sling_strap = 1 }, shop)
		assert(#offers > 4 and Gunsmith.look(item) == before)
		local places, free = {}, true
		for _, one in offers do
			assert(shop[one.part].can and one.part ~= "sling_strap", one.part)
			local key = `{one.holder} {one.slot}`
			places[key] = (places[key] or 0) + 1
			assert(places[key] <= 4)
			-- Each one fits; free places come first.
			local trial = Inventory.copy(item)
			local old, problem = Gunsmith.swap(trial, one.holder, one.slot, Inventory.new(one.part, uid()))
			assert(problem == nil, one.part)
			assert(free or old ~= nil, one.part)
			free = free and old == nil
		end
		local more = { shop = shop, offers = offers, buying = true, saved = {}, loose = {} }
		local out = solve(item, more)
		local first = actions(out.sheet, "part")[1].action.arg
		assert(first.part == offers[1].part and has(out.sheet, "To buy"))
		assert(not has(out.sheet, "Click again to buy it"))
		more.sure = first.part
		assert(has(solve(item, more).sheet, "Click again to buy it"))
		more.buying = false
		assert(has(solve(item, more).sheet, "None of your parts fit this gun"))
	end,

	["all your guns are there, the list scrolls, and any can be picked"] = function()
		local item = gun()
		local guns: { any } = { { item = item, worn = true } }
		for _ = 1, 11 do
			table.insert(guns, { item = gun(), worn = false })
		end
		local out = solve(item, { guns = guns })
		assert(out.mostGuns > 0 and has(out.sheet, "On you"))
		local last = actions(solve(item, { guns = guns, gunScroll = out.mostGuns }).sheet, "gun")
		assert(last[#last].action.arg == guns[12].item.uid)
		assert(last[#last].y + last[#last].h <= 1080 - 60)
		-- The one that is shown isn't picked again.
		for _, e in actions(out.sheet, "gun") do
			assert(e.action.arg ~= item.uid)
		end
		assert(solve(item).mostGuns == 0)
	end,

	["how hard it hits is up to the round, so it isn't said about a gun"] = function()
		local item = gun()
		assert(not has(solve(item).sheet, "amage"))
		for _, fact in Facts(Items.get("ar556_sentry")) do
			assert(not string.find(fact.name, "amage"), fact.name)
		end
		local round = Facts(Items.get("ammo_556_fmj"))
		assert(round[2].name == "Damage" and round[2].number == 42 and round[3].number == 32)
		assert(Items.caliber("762x39") == "7.62x39" and Items.caliber("12") == "12 ga")
	end,

	["parts you own come first, and the rest only shows when asked for"] = function()
		local item = gun()
		local place = { holder = item.uid, slot = "optic" }
		local own = solve(item, { place = place, owned = { optic_4x_tube = 1 }, all = false })
		local tiles = actions(own.sheet, "part")
		assert(#tiles == 1 and tiles[1].action.arg.part == "optic_4x_tube")
		local every = actions(solve(item, { place = place, owned = { optic_4x_tube = 1 } }).sheet, "part")
		assert(#every > 5 and every[1].action.arg.part == "optic_4x_tube")
	end,

	["a part you don't have says what it costs, or why it can't be bought"] = function()
		local Quests = harness.shared("Progress/Quests")
		local stash = Inventory.new("@stash", uid())
		local marks = Inventory.new("marks", uid())
		marks.count = 5000
		assert(Inventory.add(stash, marks) == nil)
		local shop = PartShop.list(stash, {}, Quests.new(), 1000)
		local can, dear, locked = 0, 0, 0
		for id, sold in shop do
			assert(Gunsmith.part(id) and sold.price > 0 and sold.why ~= "")
			assert(sold.rich == (sold.price <= 5000), id)
			can += if sold.can and sold.rich then 1 else 0
			dear += if sold.can and not sold.rich then 1 else 0
			locked += if sold.can then 0 else 1
		end
		assert(can > 20 and dear > 5 and locked > 100, `{can} {dear} {locked}`)
		local item = gun()
		local more: any = { place = { holder = item.uid, slot = "optic" }, shop = shop, owned = {} }
		local out = solve(item, more)
		assert(has(out.sheet, "Buy for") and not has(out.sheet, "Click again"))
		-- What can be had comes before what can't.
		local worse = false
		for _, e in actions(out.sheet, "part") do
			local sold = shop[e.action.arg.part]
			assert(not (worse and sold and sold.can), "behind one that can't be bought")
			worse = worse or not (sold and sold.can)
		end
		for _, e in actions(out.sheet, "part") do
			local id = e.action.arg.part
			if shop[id] and shop[id].can then
				more.sure = id
				break
			end
		end
		assert(has(solve(item, more).sheet, "Click again to buy it"))
	end,

	["the list scrolls to its end and hidden tiles can't be clicked"] = function()
		local item = gun()
		local place = { holder = item.uid, slot = "optic" }
		local out = solve(item, { place = place })
		assert(out.most > 0)
		local last = solve(item, { place = place, scroll = out.most })
		local lowest = 0
		for _, e in actions(last.sheet, "part") do
			lowest = math.max(lowest, e.y + e.h)
		end
		assert(lowest <= 1080 and lowest > 990, tostring(lowest))
		local middle = solve(item, { place = place, scroll = 60 })
		for y = 61, 180, 3 do
			local action = Sheet.at(middle.sheet, 1500, y)
			assert(action == nil or action.name ~= "part", "clicked through the header")
		end
	end,

	["hovering a part shows the change, and doesn't change the gun"] = function()
		local item = gun()
		local before = Layout.stats(item)
		local place = { holder = item.uid, slot = "muzzle" }
		local hover = { part = "supp_556", holder = item.uid, slot = "muzzle", count = 1 }
		local out = solve(item, { place = place, hover = hover })
		assert(Layout.stats(item)[6].text == before[6].text)
		for _, e in out.sheet do
			assert(e.text ~= before[6].text, "the noise stayed the same")
		end
		-- With room for it there is what it was, too.
		local wide = solve(item, { place = place, hover = hover, width = 2560 })
		assert(has(wide.sheet, `{before[6].text}  >  `))
	end,

	["every gun can be opened, bare and with its parts"] = function()
		for _, def in Items.list do
			if def.gun and Guns.get(def.id) then
				local item = Inventory.new(def.id, uid())
				assert(#solve(item).sheet > 0, def.id)
				Gunsmith.factory(item, uid)
				assert(#solve(item).sheet > 0, def.id)
			end
		end
	end,

	["says what is missing"] = function()
		assert(has(solve(Inventory.new("ar556_sentry", uid())).sheet, "Won't fire without"))
		assert(not has(solve(gun()).sheet, "Won't fire without"))
	end,

	["a part dropped on a gun finds its place, and comes off again"] = function()
		local me, item = Inventory.new("@person", uid()), gun()
		me.parts = { primary = item }
		local sight = Inventory.new("optic_dot_micro", uid())
		local ask = Moves.fit(me.uid, sight, me.uid, item)
		assert(
			ask.problem == nil and ask.args[4] == item.uid and ask.args[5] == "optic",
			tostring(ask.problem)
		)
		Gunsmith.swap(item, item.uid, "optic", sight)
		local found = false
		for _, choice in Moves.choices({ [me.uid] = me }, me.uid, me.uid, item) do
			if choice.ask.name == "fit" and choice.ask.args[5] == "optic" then
				found = choice.ask.args[2] == nil
			end
		end
		assert(found)
		assert(Moves.fit(me.uid, Inventory.new("ammo_556_fmj", uid()), me.uid, item).problem == "slot")
	end,

	["what a quest wants stands over the numbers, green once the gun has it"] = function()
		local item = gun()
		local function order(sort: string, most: number): any
			return {
				{ name = "To measure", task = { kind = "build", sort = sort, most = { weight = most } } },
			}
		end
		local function tone(orders: any): any
			for _, e in solve(item, { orders = orders }).sheet do
				if e.text and string.find(e.text, "or less", 1, true) then
					return e.colour
				end
			end
			return nil
		end
		local Look = harness.shared("Menu/Look")
		assert(tone(order("rifle", 20)) == Look.good and tone(order("rifle", 0.5)) == Look.text)
		assert(tone(order("pistol", 20)) == nil, "a rifle was held against an order for a pistol")
	end,
}
