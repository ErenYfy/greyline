--!strict
local harness = require("./harness")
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
	["every open place has its own point that can be clicked, from any side"] = function()
		local item = gun()
		for _, size in { { 1920, 1080 }, { 1280, 720 }, { 3440, 1440 } } do
			for _, yaw in { 14, 90, 180, -60 } do
				local out = solve(item, {
					width = size[1],
					height = size[2],
					look = { yaw = yaw, pitch = -6, near = 1 },
				})
				local found: { [string]: boolean } = {}
				for _, e in actions(out.sheet, "place") do
					if e.round then
						local action = Sheet.at(out.sheet, e.x + e.w / 2, e.y + e.h / 2)
						assert(action, "covered")
						found[action.arg.holder .. action.arg.slot] = true
						assert(
							e.x >= 0 and e.x + e.w <= size[1] and e.y >= 0 and e.y + e.h <= size[2],
							"off the screen"
						)
					end
				end
				for _, spot in Gunsmith.spots(item) do
					if not spot.closed then
						assert(found[spot.holder.uid .. spot.slot.name], `no point for {spot.path} at {yaw}`)
					end
				end
			end
		end
	end,

	["free places are specks until the mouse comes near, and the list slides over the room"] = function()
		local item = gun()
		local function points(more: any): (number, number)
			local big, small = 0, 0
			for _, e in actions(solve(item, more).sheet, "place") do
				if e.round and e.w >= 20 then
					big += 1
				elseif e.round then
					small += 1
				end
			end
			return big, small
		end
		local far, specks = points({ mouse = harness.Vector2.new(5, 5) })
		local all = points({})
		assert(specks > 5 and far >= 5 and all > far)
		local near = points({ mouse = harness.Vector2.new(1130, 270) })
		assert(near > far, "nothing came up near the mouse")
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
		assert(Layout.stats(item)[5].text == before[5].text)
		assert(not has(out.sheet, before[5].text), "the noise stayed the same")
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
}
