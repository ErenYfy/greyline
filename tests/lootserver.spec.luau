--!strict
-- Finding, dropping and searching on the whole raid server with fake players.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Vector3, CFrame = harness.Vector3, harness.CFrame

local HERE = Vector3.new(0, 3, 0)

local function start(kinds: { string }?, space: any?): (any, any, any)
	local world = Server.new()
	for i, kind in kinds or {} do
		local point = instances.new("Part", "Point", world.workspace)
		point.CFrame = CFrame.new(0, 1, i)
		point.Position = point.CFrame.Position
		point:SetAttribute("Kind", kind)
		point:SetAttribute("Space", space)
		point:AddTag("LootPoint")
	end
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player = world.join(1, HERE)
	world.pass(0.3)
	return world, world.load("InventoryServer"), player
end

local function tagged(world: any): { any }
	return world.tagged("Loot")
end

return {
	["loot points get filled, and what you take is gone for the next one"] = function()
		local world, inventory, player = start({ "crate", "weapon" })
		local marks = tagged(world)
		assert(#marks == 2, `{#marks} things`)
		for _, mark in marks do
			local uid = mark:GetAttribute("Root")
			world.ask(player, "InventoryAsk", "look", uid)
			local root = world.last(player, "InventoryRoot")[2]
			assert(root.uid == uid)
			if mark:GetAttribute("Item") ~= "@crate" then
				local item = root.grids[1][1].item
				assert(Items.get(item.id) and item.found)
				-- Make room, then take it.
				local person = inventory.person(player)
				person.parts.primary, person.grids = nil, { {}, {}, {}, {} }
				world.ask(player, "InventoryAsk", "pick", uid, item.uid)
				if world.last(player, "InventoryNo") == nil then
					assert(#tagged(world) == 1, "the marker goes away")
				end
			end
		end
	end,
	["a thing on a table lies exactly there and can be taken"] = function()
		local world, _, player = start({ "crate" })
		local point = world.tagged("LootPoint")[1]
		assert(point:GetAttribute("Space") == nil)
		assert(tagged(world)[1]:GetAttribute("Laid") == nil, "only on a chosen spot")
		world, _, player = start(table.create(12, "medical"), Vector3.new(1.5, 1.2, 1.3))
		local marks = tagged(world)
		assert(#marks > 2, `{#marks} things`)
		world.pass(1)
		local told = 0
		for _, args in world.told(player, "LootNear") do
			for _, thing in args[1] do
				assert(thing.laid)
				harness.near(thing.at.Position.Y, 1.2, 1e-4)
				told += 1
			end
		end
		assert(told == #marks, `{told} of {#marks}`)
		world.ask(player, "InventoryAsk", "look", marks[1]:GetAttribute("Root"))
		assert(world.last(player, "InventoryRoot")[2].uid == marks[1]:GetAttribute("Root"))
	end,
	["whoever walks about knows of all that is near, and forgets what is far"] = function()
		local world, _, player = start()
		local loot, spots = world.load("Loot"), {}
		for x = -300, 300, 37 do
			for z = -300, 300, 41 do
				loot.drop(Inventory.new("bandage", `b_{x}_{z}`), CFrame.new(x, 3, z))
				table.insert(spots, Vector3.new(x, 0.2, z))
			end
		end
		for _, at in
			{ Vector3.new(-3, 3, 4), Vector3.new(90, 3, -127), Vector3.new(-201, 3, -64), Vector3.zero }
		do
			instances.move(player.Character, CFrame.new(at))
			world.load("Characters").moved(player, at)
			world.pass(0.6)
			local known, near, kept = {}, 0, 0
			for _, args in world.told(player, "LootNear") do
				for uid, thing in args[1] do
					known[uid] = thing.at.Position
				end
				for _, uid in args[2] do
					known[uid] = nil
				end
			end
			for _, place in spots do
				near += if (place - at).Magnitude <= 100 then 1 else 0
			end
			for _, place in known do
				local away = (place - at).Magnitude
				assert(away <= 130, `still knows of something {away} studs away`)
				kept += if away <= 100 then 1 else 0
			end
			assert(kept == near and near > 10, `knows of {kept} of {near} things`)
		end
	end,
	["a dropped gun lies on the floor and can be taken back"] = function()
		local world, inventory, player = start()
		world.wall = function(from: any, move: any)
			local down = math.abs(move.X) + math.abs(move.Z) < 0.01 and move.Y < 0
			return if down then { Instance = {}, Position = Vector3.new(from.X, 0, from.Z) } else nil
		end
		local person = inventory.person(player)
		local gun = person.parts.primary
		world.ask(player, "InventoryAsk", "drop", gun.uid)
		local marks = tagged(world)
		assert(#marks == 1 and marks[1]:GetAttribute("Item") == gun.id)
		harness.near(marks[1].CFrame.Position.Y, 0.2, 1e-4)
		world.ask(player, "InventoryAsk", "pick", marks[1]:GetAttribute("Root"), gun.uid)
		assert(person.parts.primary == gun and #tagged(world) == 0)
	end,
	["a body can still be searched after it's cleared away"] = function()
		local world, inventory, player = start()
		local corpse = player.Character
		local gun = inventory.person(player).parts.primary
		player.humanoid.Health = 0
		local marks = tagged(world)
		assert(#marks == 1 and marks[1] == corpse:FindFirstChild("HumanoidRootPart"))
		local uid = marks[1]:GetAttribute("Root")
		corpse:Destroy()
		marks = tagged(world)
		assert(#marks == 1 and marks[1]:GetAttribute("Root") == uid, "a marker takes over")
		local other = world.join(2, HERE)
		world.pass(0.3)
		world.ask(other, "InventoryAsk", "look", uid)
		world.pass(5)
		world.ask(other, "InventoryAsk", "pick", uid, gun.uid)
		assert(inventory.person(other).parts.secondary == gun)
	end,
}
