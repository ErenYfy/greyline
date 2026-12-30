--!strict
local harness = require("./harness")
local Facts = harness.shared("Items/Facts")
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
		guns = 1,
		index = 1,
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
	["only what is on the gun has a point, and every one can be hit"] = function()
		for _, def in Items.list do
			local data = def.gun and Guns.get(def.id)
			if data and Gunsmith.moddable(def.id) then
				local item = Inventory.new(def.id, uid())
				Gunsmith.factory(item, uid)
				for _, size in { { 1920, 1080 }, { 1024, 768 } } do
					local out = solve(item, { width = size[1], height = size[2], side = 0 })
					local points: { [string]: boolean } = {}
					for _, e in actions(out.sheet, "place") do
						local arg = e.action.arg
						local hit = Sheet.at(out.sheet, e.x + e.w / 2, e.y + e.h / 2)
						assert(hit and hit.arg.slot == arg.slot, `{def.id}: {arg.slot} is covered`)
						assert(e.w >= 8, `{def.id}: {arg.slot} is hard to hit, {e.w}`)
						assert(e.x > 0 and e.x < size[1] and e.y > 0 and e.y < size[2])
						points[arg.holder .. arg.slot] = true
					end
					for _, spot in Gunsmith.spots(item) do
						local wanted = not spot.closed
							and (spot.item ~= nil or spot.slot.must == true or spot.slot.name == "magazine")
						assert(
							(points[spot.holder.uid .. spot.slot.name] == true) == wanted,
							`{def.id}: {spot.path}`
						)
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

	["free places are listed when asked for, those you have something for first"] = function()
		local item = gun()
		local owned = { sling_strap = 1, tac_laser = 2 }
		local fits = Layout.fits(item, owned)
		assert(fits.sling == 1 and fits["handguard/left"] == 2 and fits.bayonet == 0)
		local out = solve(item, { adding = true, owned = owned, fits = fits })
		local rows, free = {}, 0
		for _, e in actions(out.sheet, "place") do
			if e.text then
				table.insert(rows, e)
				assert(#rows == 1 or e.y > rows[#rows - 1].y)
			end
		end
		for _, spot in Gunsmith.spots(item) do
			free += if spot.item == nil and not spot.closed then 1 else 0
		end
		assert(#rows == free, #rows)
		assert(has(out.sheet, "2 in your stash") and rows[1].text ~= "Bayonet")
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

	["the list slides over the room"] = function()
		local item = gun()
		local place = { holder = item.uid, slot = "optic" }
		local before = 1920
		for _, side in { 0, 0.5, 1 } do
			local out = solve(item, { place = place, side = side })
			assert(#actions(out.sheet, "part") > 0 == (side > 0))
			for _, e in out.sheet do
				if e.cover and e.y == 0 and e.h == 1080 then
					assert(e.x < before)
					before = e.x
				end
			end
		end
		assert(before == 1380, before)
	end,

	["parts you own come first, and the rest only shows when asked for"] = function()
		local item = gun()
		local place = { holder = item.uid, slot = "optic" }
		local own = solve(item, { place = place, owned = { optic_4x_tube = 1 }, all = false })
		local tiles = actions(own.sheet, "part")
		assert(#tiles == 1 and tiles[1].action.arg == "optic_4x_tube")
		local every = actions(solve(item, { place = place, owned = { optic_4x_tube = 1 } }).sheet, "part")
		assert(#every > 5 and every[1].action.arg == "optic_4x_tube")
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
		local action = Sheet.at(middle.sheet, 1500, 184)
		assert(action == nil, "clicked through the header")
	end,

	["hovering a part shows the change, and doesn't change the gun"] = function()
		local item = gun()
		local before = Layout.stats(item)
		local out = solve(item, {
			place = { holder = item.uid, slot = "muzzle" },
			hover = "supp_556",
		})
		assert(Layout.stats(item)[6].text == before[6].text)
		assert(not has(out.sheet, before[6].text), "the noise stayed the same")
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
