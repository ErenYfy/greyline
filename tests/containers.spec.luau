--!strict
-- Furniture that is searched: how it opens, on the whole raid server with fake
-- players, and what the screen makes of it.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Containers = harness.shared("Map/Containers")
local Inventory = harness.shared("Inventory")
local InventoryLayout = harness.shared("Menu/InventoryLayout")
local Items = harness.shared("Items")
local LootRoll = harness.shared("Inventory/LootRoll")
local Roots = harness.shared("Inventory/Roots")
local Search = harness.shared("Inventory/Search")
local Vector3, CFrame = harness.Vector3, harness.CFrame

local HERE = Vector3.new(0, 3, 0)

local function start(): (any, any, any, string)
	local world = Server.new()
	local model = instances.new("Model", "Cupboard", world.workspace)
	model.GetPivot = function()
		return CFrame.new(0, 0, -5)
	end
	model:SetAttribute("Kind", "cupboard")
	model:SetAttribute("Scale", 3.93)
	model:AddTag("Container")
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player = world.join(1, HERE)
	world.pass(0.3)
	local marks = world.tagged("Loot")
	assert(#marks == 1, `{#marks} things`)
	return world, model, player, marks[1]:GetAttribute("Root")
end

local function newUid(): () -> string
	local n = 0
	return function()
		n += 1
		return `u{n}`
	end
end

local function view(world: any, player: any, uid: string): any
	for i = #world.sent, 1, -1 do
		local message = world.sent[i]
		if message.to == player and message.name == "InventoryRoot" and message.args[1] == uid then
			return message.args[2]
		end
	end
	return nil
end

local function count(root: any): number
	local all = 0
	for _, grid in root.grids do
		all += #grid
	end
	return all
end

return {
	["every kind has a leaf and room for each of its grids"] = function()
		for name, kind in Containers.kinds do
			local grids = Roots[kind.root].grids
			assert(#grids == #kind.spaces and #grids == #kind.order and #grids == #kind.loot, name)
			for g, space in kind.spaces do
				assert(kind.leaves[space.leaf] and table.find(kind.order, g), `{name} {g}`)
				for y = 0, grids[g].h - 1 do
					for x = 0, grids[g].w - 1 do
						local at = Containers.spot(kind, g, grids[g].w, x, y, 1, 1)
						assert(at.X > space.from and at.X < space.to, `{name} {g}: {at}`)
					end
				end
			end
			for leaf, data in kind.leaves do
				assert(data.name == leaf and #data.sound > 0)
				assert(Containers.ease(data, 0) == 0 and Containers.ease(data, 9) == 1)
				assert(Containers.ease(data, 0.5) > 0.2 and Containers.ease(data, 0.5) < 0.9)
				-- It ends where it rests, without a jump.
				local over = Containers.over(data)
				harness.near(Containers.ease(data, over - 1e-4), 1, 0.01)
				harness.near(Containers.ease(data, 0.9999), Containers.ease(data, 1.0001), 0.01)
			end
			for i = 2, #kind.first do
				assert(kind.first[i].after > kind.first[i - 1].after)
			end
		end
	end,
	["whatever lies in furniture stays between its boards"] = function()
		for name, kind in Containers.kinds do
			assert(Containers.holds(kind.root) and not Containers.holds("@person"))
			local grids = Roots[kind.root].grids
			for g, space in kind.spaces do
				local cols, rows = grids[g].w, grids[g].h
				for i = 1, cols * rows * 3 do
					local x, y = i % cols, i % rows
					local w, h = math.min(cols - x, 1 + i % 3), math.min(rows - y, 1 + i % 2)
					-- From a cartridge to a vest, some long, some tall.
					local size =
						Vector3.new(0.05 + i * 13 % 7 * 0.1, 0.05 + i * 5 % 6 * 0.08, 0.05 + i * 11 % 8 * 0.1)
					local at, scale = Containers.fit(kind, g, cols, { x = x, y = y, w = w, h = h }, {
						{ x = (x + w) % cols, y = y, w = 1, h = 1 },
					}, size, 0.5 - i % 5 * 0.2)
					assert(scale > 0.1 and scale <= 1, `{name} {scale}`)
					assert(size.Y * scale <= space.tall + 1e-6, `{name} {g}: too tall`)
					for _, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1) } do
						for _, side in { 1, -1 } do
							local p = at * (corner * size * (scale * side / 2))
							assert(p.X > space.from - 1e-6 and p.X < space.to + 1e-6, `{name} {g}: {p}`)
							assert(p.Z > space.back - 1e-6 and p.Z < space.front + 1e-6, `{name} {g}: {p}`)
						end
					end
				end
			end
		end
	end,
	["a lid goes up, an oven door comes down and a suitcase falls open on the ground"] = function()
		local function at(kind: string, leaf: string, point: any): any
			return Containers.moved(Containers.kinds[kind].leaves[leaf], 1) * point
		end
		local case = at("flatcase", "Bottom", Vector3.new(0, 0.2, 0.27))
		assert(case.Y > 0.5 and case.Z < -0.25, tostring(case))
		for _, kind in { "chest", "longbox" } do
			local front = at(kind, "Lid", Vector3.new(0, 0.44, 0.2))
			assert(front.Y > 0.6 and front.Z < -0.2, `{kind}: {front}`)
		end
		local top = at("stove", "Door1", Vector3.new(0, 0.7, 0.3))
		assert(top.Y < 0.42 and top.Z > 0.6, tostring(top))
		-- Its two outer sides are down, its two insides are up.
		local front, back =
			at("suitcase", "Top", Vector3.new(0, 0.3, 0.11)),
			at("suitcase", "Bottom", Vector3.new(0, 0.3, -0.12))
		assert(front.Z > 0.25 and back.Z < -0.25)
		assert(math.abs(front.Y) < 0.03 and math.abs(back.Y) < 0.03, `{front} {back}`)
		assert(at("suitcase", "Top", Vector3.new(0, 0.3, 0.02)).Y > front.Y)
	end,
	["every piece of furniture holds what belongs in it"] = function()
		local random = math.random
		local function each(kind: string, check: (def: any) -> boolean)
			local data, found = Containers.kinds[kind], 0
			for _ = 1, 200 do
				local root = LootRoll.furniture(data.root, data.loot, newUid(), random)
				for _, grid in root.grids do
					for _, placed in grid do
						found += 1
						local def = Items.get(placed.item.id)
						assert(check(def), `{def.id} in a {kind}`)
					end
				end
			end
			assert(found > 60, `{found} things in 200 of {kind}`)
		end
		each("stove", function(def)
			return def.food ~= nil or def.id == "tea_tin"
		end)
		each("suitcase", function(def)
			return not def.gun and not def.armor and not def.magazine
		end)
		each("linen", function(def)
			return not def.food and not def.gun and not def.armor
		end)
		each("dresser", function(def)
			return not def.food and not def.gun
		end)
		each("longbox", function(def)
			return not def.food
		end)
	end,
	["food is behind the doors and small things are in the drawers"] = function()
		local random = harness.random and harness.random(4) or math.random
		local food, all, empty = 0, 0, 0
		for _ = 1, 300 do
			local root = LootRoll.furniture("@cupboard", Containers.kinds.cupboard.loot, newUid(), random)
			for g, grid in root.grids do
				for _, placed in grid do
					local def = Items.get(placed.item.id)
					if g >= 3 then
						all += 1
						food += if def.food then 1 else 0
					else
						assert(not def.food, `{placed.item.id} in a drawer`)
						assert(def.size.w * def.size.h <= 2, `{placed.item.id} is big for a drawer`)
					end
				end
			end
			empty += if count(root) == 0 then 1 else 0
		end
		assert(food / all > 0.5, `{food} of {all}`)
		assert(empty < 60, `{empty} of 300 had nothing at all`)
	end,
	["it is shut until somebody opens it, then opens part by part"] = function()
		local world, model, player, uid = start()
		assert(model:GetAttribute("Door1") == nil)
		assert(#world.told(player, "ContainerShows") == 0, "a shut one tells what's in it")
		world.ask(player, "InventoryAsk", "look", uid)
		local first, second = model:GetAttribute("Door1"), model:GetAttribute("Door2")
		assert(first and second and second > first, "both doors, one after the other")
		assert(model:GetAttribute("Drawer1") == nil)
		world.pass(1)
		assert(count(view(world, player, uid)) == 0, "found before the doors are open")
		assert(view(world, player, uid).searching)
		world.pass(40)
		local all = view(world, player, uid)
		assert(model:GetAttribute("Drawer1") and model:GetAttribute("Drawer2"))
		assert(model:GetAttribute("Drawer2") > model:GetAttribute("Drawer1"))
		assert(not all.searching and all.finding == nil)
		local told = world.told(player, "ContainerShows")
		assert(#told[#told][2] == count(all), "what stands in it isn't what was found")
	end,
	["a drawer that is searched goes back in, so that the shelves can be seen"] = function()
		local world, model, player, uid = start()
		world.ask(player, "InventoryAsk", "look", uid)
		world.pass(40)
		local first, second = model:GetAttribute("Drawer1Back"), model:GetAttribute("Drawer2Back")
		assert(first and second and second > first, "one is still out")
		assert(first >= model:GetAttribute("Drawer1") and model:GetAttribute("Door1Back") == nil)
		local leaf = Containers.kinds.cupboard.leaves.Drawer1
		assert(Containers.openness(leaf, nil, nil) == 0 and Containers.openness(leaf, 9, nil) == 1)
		harness.near(Containers.openness(leaf, 9, 0), 1, 1e-6)
		harness.near(Containers.openness(leaf, 9, 9), leaf.back, 1e-6)
	end,
	["whoever goes away leaves the drawers shut"] = function()
		local world, model, player, uid = start()
		world.ask(player, "InventoryAsk", "look", uid)
		world.pass(0.5)
		world.ask(player, "InventoryAsk", "leave", uid)
		world.pass(40)
		assert(model:GetAttribute("Door1") and model:GetAttribute("Drawer1") == nil)
		-- And goes on where they stopped.
		world.ask(player, "InventoryAsk", "look", uid)
		world.pass(40)
		assert(model:GetAttribute("Drawer2") and not view(world, player, uid).searching)
	end,
	["the next one finds it open, searches for themselves and sees what's gone"] = function()
		local world, model, player, uid = start()
		local inventory = world.load("InventoryServer")
		world.ask(player, "InventoryAsk", "look", uid)
		world.pass(40)
		local opened = model:GetAttribute("Door1")
		local all = view(world, player, uid)
		local taken: any = nil
		for _, grid in all.grids do
			taken = taken or (grid[1] and grid[1].item)
		end
		local other = world.join(2, HERE + Vector3.new(1, 0, 0))
		world.pass(1)
		local told = world.told(other, "ContainerShows")
		assert(#told >= 1 and #told[#told][2] == count(all), "they don't see what stands there")
		if taken then
			inventory.person(player).grids = { {}, {}, {}, {} }
			world.ask(player, "InventoryAsk", "pick", uid, taken.uid)
			told = world.told(other, "ContainerShows")
			assert(#told[#told][2] == count(all) - 1, "it still stands there")
		end
		world.ask(other, "InventoryAsk", "look", uid)
		assert(count(view(world, other, uid)) == 0)
		world.pass(40)
		assert(model:GetAttribute("Door1") == opened, "opened twice")
		assert(not view(world, other, uid).searching)
	end,
	["a player is told where the next thing is, never what it is"] = function()
		local root = Inventory.new("@cupboard", "box")
		local item = Inventory.new("ration_can", "secret")
		assert(Inventory.put(root, item, { holder = "box", grid = 3, x = 1, y = 1, turned = false }) == nil)
		local finding = Search.finding(root, item, 0.8, 100)
		local before = Search.view(root, {}, finding)
		assert(before.finding.x == 1 and before.finding.grid == 3 and before.finding.till == 100.8)
		local function clean(thing: any)
			for key, value in thing do
				assert(value ~= "secret" and value ~= "ration_can", key)
				if type(value) == "table" then
					clean(value)
				end
			end
		end
		clean(before)
		local after = Search.view(root, { secret = true })
		assert(Search.found(before, after).uid == "secret" and Search.found(after, after) == nil)
		assert(Search.found(before, before) == nil)
	end,
	["each thing takes its own time, and a big dear one longer than a tin"] = function()
		local tin, gun = Inventory.new("ration_can", "a"), Inventory.new("vk47_bastion", "a")
		assert(Search.time(gun) > Search.time(tin) * 1.4)
		assert(Search.time(gun, true) < Search.time(tin), "a gun on a body is there to see")
		assert(Search.time(tin) == Search.time(tin))
		local times = {}
		for i = 1, 20 do
			times[Search.time(Inventory.new("ration_can", `t{i}`))] = true
		end
		local different = 0
		for time in times do
			different += 1
			assert(time > 0.3 and time < 1)
		end
		assert(different > 10)
	end,
	["the screen puts drawers over doors and marks where something is being found"] = function()
		local root = Inventory.new("@cupboard", "box")
		local item = Inventory.new("ration_can", "x")
		assert(Inventory.put(root, item, { holder = "box", grid = 4, x = 1, y = 1, turned = false }) == nil)
		local shown = Search.view(root, {}, Search.finding(root, item, 1, 0))
		local layout = InventoryLayout.solve({
			width = 1920,
			height = 1080,
			person = Inventory.new("@person", "me"),
			others = { shown },
			scroll = { worn = 0, carried = 0, other = 0 },
		})
		local zones = {}
		for _, zone in layout.zones do
			if zone.root == "box" then
				zones[zone.grid] = zone
			end
		end
		assert(zones[1].y == zones[2].y and zones[3].y == zones[4].y and zones[3].y > zones[1].y)
		assert(zones[1].x == zones[3].x and zones[2].x == zones[4].x)
		local w, h = Inventory.size(item, false)
		local finding = layout.finding
		assert(finding.x == zones[4].x + layout.cell and finding.y == zones[4].y + layout.cell)
		assert(finding.w == w * layout.cell and finding.h == h * layout.cell)
	end,
}
