--!strict
-- Finding, dropping and searching on the whole raid server with fake players.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Worn = harness.shared("Wear/Worn")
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
	["a dead player's gun lies beside them until it is taken, and shows what is still on it"] = function()
		local world, inventory, player = start()
		local corpse = player.Character
		local gun = inventory.person(player).parts.primary
		player.humanoid.Health = 0
		world.pass(0.6)
		local beside = corpse:FindFirstChild("HeldGun")
		assert(beside, "the gun is gone though it can still be taken")
		local other = world.join(2, HERE)
		local uid = tagged(world)[1]:GetAttribute("Root")
		world.pass(0.3)
		world.ask(other, "InventoryAsk", "look", uid)
		world.pass(5)
		local before = beside:GetAttribute("Build")
		gun.parts.optic = nil
		world.pass(0.4)
		assert(corpse:FindFirstChild("HeldGun") == beside and beside:GetAttribute("Build") ~= before)
		world.ask(other, "InventoryAsk", "pick", uid, gun.uid)
		assert(inventory.person(other).parts.secondary == gun)
		world.pass(0.4)
		assert(corpse:FindFirstChild("HeldGun") == nil, "there are two of it")
	end,
	["what somebody takes off a dead player is off the body for everyone"] = function()
		local world, inventory, player = start()
		local corpse = player.Character
		local person = inventory.person(player)
		person.parts.helmet = { uid = "dead-h", id = "helmet_varrow_hc" }
		person.parts.rig = { uid = "dead-r", id = "rig_split6" }
		local pack = Inventory.new("pack_assault", "dead-p")
		local bandage: any = { x = 0, y = 0, turned = false, item = { uid = "dead-b", id = "bandage" } }
		table.insert((pack.grids :: any)[1], bandage)
		person.parts.backpack = pack
		world.pass(0.4)
		player.humanoid.Health = 0
		world.pass(0.6)
		local function worn(id: string): boolean
			return table.find(Worn.read(corpse:GetAttribute("Worn")), id) ~= nil
		end
		assert(worn("helmet_varrow_hc") and worn("rig_split6"), "undressed by dying")
		local other = world.join(2, HERE)
		local uid = tagged(world)[1]:GetAttribute("Root")
		world.pass(0.3)
		local mine = inventory.person(other)
		mine.parts.helmet, mine.parts.rig = nil, nil
		world.ask(other, "InventoryAsk", "look", uid)
		world.pass(5)
		world.ask(other, "InventoryAsk", "pick", uid, "dead-h")
		world.pass(0.4)
		assert(mine.parts.helmet and mine.parts.helmet.uid == "dead-h", "not taken")
		assert(not worn("helmet_varrow_hc") and worn("rig_split6"), corpse:GetAttribute("Worn"))
		assert(table.find(Worn.read(other.Character:GetAttribute("Worn")), "helmet_varrow_hc"))
		assert(corpse:GetAttribute("PackEmptied") == nil)
		world.ask(other, "InventoryAsk", "pick", uid, "dead-b")
		world.pass(0.4)
		assert(corpse:GetAttribute("PackEmptied") == 2, "an empty pack looks full")
		world.ask(other, "InventoryAsk", "pick", uid, "dead-r")
		world.pass(0.4)
		assert(not worn("rig_split6"), "the rig is there twice")
		mine.parts.backpack = nil
		world.ask(other, "InventoryAsk", "pick", uid, "dead-p")
		world.pass(0.4)
		assert(not worn("pack_assault") and corpse:GetAttribute("PackEmptied") == nil)
	end,
	["what is dropped at a wall stays on this side, and not on top of the last thing"] = function()
		local world, _, player = start()
		-- A wall right ahead of them, at Z -1.5.
		world.wall = function(from: any, move: any)
			local to = from + move
			if from.Z > -1.5 and to.Z < -1.5 then
				local share = (-1.5 - from.Z) / move.Z
				return { Position = from + move * share, Normal = Vector3.new(0, 0, 1) }
			elseif move.Y < 0 and math.abs(move.X) + math.abs(move.Z) < 0.01 then
				return { Position = Vector3.new(from.X, 0, from.Z), Normal = Vector3.new(0, 1, 0) }
			end
			return nil
		end
		local loot = world.load("Loot")
		local body = player.Character:FindFirstChild("HumanoidRootPart").CFrame
		for i = 1, 5 do
			loot.drop({ uid = `drop{i}`, id = "ar556_sentry" }, body)
		end
		local marks = tagged(world)
		assert(#marks == 5)
		for i, one in marks do
			assert(one.Position.Z > -1.5, `behind the wall: {one.Position}`)
			local half = one.CFrame.RightVector * 1.6
			assert(one.Position.Z - math.abs(half.Z) > -1.6, "through the wall")
			for j = i + 1, #marks do
				assert((marks[j].Position - one.Position).Magnitude > 0.9, "on top of each other")
			end
		end
		-- Whoever is near is told out of which hands it fell, but not who comes later.
		world.pass(0.1)
		local function falling(who: any): number
			local count = 0
			for _, args in world.told(who, "LootNear") do
				for _, thing in args[1] do
					assert(thing.turned)
					count += if thing.from then 1 else 0
				end
			end
			return count
		end
		assert(falling(player) == 5, falling(player))
		world.pass(1.5)
		local late = world.join(2, HERE)
		world.pass(1)
		assert(#world.told(late, "LootNear") > 0 and falling(late) == 0)
	end,
	["what is dropped at an edge doesn't stick out over it, through a banister"] = function()
		local world, _, player = start()
		-- The floor ends at Z -2.6, the next one is six studs down.
		world.wall = function(from: any, move: any)
			if move.Y < 0 and math.abs(move.X) + math.abs(move.Z) < 0.01 then
				return {
					Position = Vector3.new(from.X, if from.Z < -2.6 then -6 else 0, from.Z),
					Normal = Vector3.yAxis,
				}
			end
			return nil
		end
		local loot = world.load("Loot")
		local body = player.Character:FindFirstChild("HumanoidRootPart").CFrame
		for i = 1, 6 do
			loot.drop({ uid = `drop{i}`, id = "ar556_sentry" }, body)
		end
		for _, one in tagged(world) do
			local half = one.CFrame.RightVector * 1.6
			assert(one.Position.Z - math.abs(half.Z) > -2.65, `over the edge: {one.CFrame}`)
		end
	end,
}
