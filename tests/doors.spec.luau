--!strict
-- Doors with fake players, and searching one thing after another.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Doors = harness.shared("Map/Doors")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Search = harness.shared("Inventory/Search")
local Sketch = harness.shared("Map/Sketch")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local function leaf(door: any): any
	return door:FindFirstChild("Leaf").CFrame
end

local function raid(looks: { any }): (any, any, { any })
	local world = Server.new()
	local spawn = instances.new("Part", "PlayerSpawn", world.workspace)
	spawn.CFrame, spawn.Position = CFrame.new(0, 0, 0), Vector3.new(0, 0, 0)
	spawn:AddTag("PlayerSpawn")
	local sketch = Sketch.new(0, 0, 0)
	for i, look in looks do
		sketch:door("inner_door", i * 100, 0, 0, 0, look)
	end
	for _, mark in sketch.marks do
		local part = instances.new("Part", mark.tag, world.workspace)
		part.CFrame = CFrame.new(mark.at[1], mark.at[2], mark.at[3])
		for name, value in mark.attributes do
			part:SetAttribute(name, value)
		end
		part:AddTag(mark.tag)
	end
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player = world.join(1)
	world.pass(1)
	local doors = {}
	for _, thing in world.workspace:GetDescendants() do
		if thing:HasTag("Door") then
			table.insert(doors, thing)
		end
	end
	table.sort(doors, function(a, b)
		return leaf(a).Position.X < leaf(b).Position.X
	end)
	return world, player, doors
end

local function stand(world: any, player: any, x: number, z: number)
	local at = Vector3.new(x, 3, z)
	player.Character:PivotTo(CFrame.new(at))
	world.load("Characters").moved(player, at)
	world.pass(1)
end

return {
	["a door opens away from whoever opens it"] = function()
		local world, player, doors = raid({ {}, { swing = 1 }, { ajar = 40 } })
		local door = doors[1]
		assert(#doors == 3 and door:GetAttribute("Material") == "wood" and not door:GetAttribute("Open"))
		world.ask(player, "DoorUse", door)
		assert(not door:GetAttribute("Open"), "from far away")
		stand(world, player, 102, 4)
		local shut = leaf(door).Position
		world.ask(player, "DoorUse", door)
		assert(door:GetAttribute("Open"))
		assert(leaf(door).Position.Z < shut.Z - 1, "it hits who opened it")
		world.ask(player, "DoorUse", door)
		assert(door:GetAttribute("Open"), "still swinging")
		world.pass(1)
		world.ask(player, "DoorUse", door)
		assert((leaf(door).Position - shut).Magnitude < 1e-3)
		stand(world, player, 102, -4)
		world.ask(player, "DoorUse", door)
		assert(leaf(door).Position.Z > shut.Z + 1)
		stand(world, player, 202, 4)
		world.ask(player, "DoorUse", doors[2])
		local one = doors[2]:GetAttribute("Turn")
		world.pass(1)
		world.ask(player, "DoorUse", doors[2])
		stand(world, player, 202, -4)
		world.ask(player, "DoorUse", doors[2])
		assert(doors[2]:GetAttribute("Turn") == one and one == Doors.WIDE)
		assert(doors[3]:GetAttribute("Open") and doors[3]:GetAttribute("Turn") == 40)
	end,
	["a door can be eased open a crack, and shut again"] = function()
		local world, player, doors = raid({ {}, {} })
		local door = doors[1]
		local noises = {}
		world.load("Doors").onUse(function(_, _, eased)
			table.insert(noises, eased)
		end)
		stand(world, player, 102, 4)
		world.ask(player, "DoorUse", door, "ease")
		assert(door:GetAttribute("Slow"))
		world.pass(0.4)
		world.ask(player, "DoorUse", door, "stop")
		world.pass(0.5)
		local crack = door:GetAttribute("Turn")
		assert(math.abs(crack) > 8 and math.abs(crack) < 30, `stands at {crack}`)
		assert(crack < 0 or leaf(door).Position.Z < 0, "it opened toward them")
		assert(door:GetAttribute("Open") and not door:GetAttribute("Slow"))
		world.pass(0.5)
		assert(door:GetAttribute("Turn") == crack, "it moves by itself")
		-- A bit further, right after.
		world.ask(player, "DoorUse", door, "ease")
		world.pass(0.2)
		world.ask(player, "DoorUse", door, "stop")
		world.pass(0.2)
		assert(math.abs(door:GetAttribute("Turn")) > math.abs(crack))
		-- Later, holding shuts it.
		world.pass(4)
		world.ask(player, "DoorUse", door, "ease")
		world.pass(2)
		assert(door:GetAttribute("Turn") == 0 and not door:GetAttribute("Open"))
		assert(not door:GetAttribute("Slow"), "it's shut, nobody holds it")
		-- A tap on a crack opens it all the way.
		world.ask(player, "DoorUse", door, "ease")
		world.pass(0.3)
		world.ask(player, "DoorUse", door, "stop")
		world.pass(1)
		world.ask(player, "DoorUse", door)
		assert(math.abs(door:GetAttribute("Turn")) == Doors.WIDE)
		assert(#noises == 5 and noises[1] and not noises[5])
	end,
	["whoever walks away lets go of the door, and a stranger can't stop it"] = function()
		local world, player, doors = raid({ {} })
		local door = doors[1]
		stand(world, player, 102, 4)
		world.ask(player, "DoorUse", door, "ease")
		world.pass(0.3)
		world.ask(world.join(2), "DoorUse", door, "stop")
		world.pass(0.2)
		assert(door:GetAttribute("Slow"))
		stand(world, player, 140, 4)
		local turn = door:GetAttribute("Turn")
		world.pass(1)
		assert(door:GetAttribute("Turn") == turn and not door:GetAttribute("Slow"))
	end,
	["a door has weight: it swings past, and falls shut into its frame"] = function()
		assert(Doors.swing(0, 94, 0) == 0 and Doors.swing(94, 0, 0) == 94)
		local most = 0
		for i = 0, 120 do
			most = math.max(most, Doors.swing(0, 94, i / 60))
		end
		assert(most > 95 and most < 100, `it goes to {most}`)
		assert(math.abs(Doors.swing(0, 94, 1.2) - 94) < 0.05)
		assert(Doors.swing(94, 0, Doors.TIME) == 0 and Doors.swing(94, 0, Doors.TIME - 0.05) > 5)
	end,
	["a locked door takes its key, once"] = function()
		local world, player, doors = raid({ { key = "key_yard_office" } })
		stand(world, player, 102, 4)
		local door = doors[1]
		world.ask(player, "DoorUse", door)
		assert(door:GetAttribute("Locked") and world.last(player, "DoorNo")[1] == door)
		world.load("Doors").push(Vector3.new(102, 3, 3), Vector3.new(0, 0, -1))
		assert(not door:GetAttribute("Open"), "an enemy opened a locked door")
		local person = world.load("InventoryServer").person(player)
		local key = Inventory.new("key_yard_office", "k")
		key.uses = 2
		person.parts.backpack = person.parts.backpack or Inventory.new("daypack", "bag")
		assert(Inventory.add(person.parts.backpack, key) == nil)
		world.pass(1)
		world.ask(player, "DoorUse", door)
		assert(door:GetAttribute("Open") and not door:GetAttribute("Locked") and key.uses == 1)
		assert(door:FindFirstChild("Leaf").CollisionGroup == "Doors", "enemies can follow now")
		world.pass(1)
		world.ask(player, "DoorUse", door)
		world.pass(1)
		world.ask(player, "DoorUse", door)
		assert(key.uses == 1, "it stays unlocked")
	end,
	["an enemy finds a door from every side, wherever it stands on the map"] = function()
		for turn = 0, 330, 30 do
			-- Doors at 100, 200 and 300 studs lie differently in the squares.
			local world, _, doors = raid({ {}, {}, {} })
			local push = world.load("Doors").push
			for _, door in doors do
				local way = CFrame.Angles(0, math.rad(turn), 0).LookVector
				push(leaf(door).Position - way * 4.8, way)
				assert(door:GetAttribute("Open"), `not found from {turn} degrees`)
			end
		end
	end,
	["enemies open doors on their way, and nonsense does nothing"] = function()
		local world, player, doors = raid({ {} })
		local door = doors[1]
		local push = world.load("Doors").push
		push(Vector3.new(102, 3, 3), Vector3.new(0, 0, 1))
		assert(not door:GetAttribute("Open"), "walking away from it")
		push(Vector3.new(102, 3, 3), Vector3.new(0, 0, -1))
		assert(door:GetAttribute("Open"))
		stand(world, player, 102, 4)
		for _, bad in { 1, "x", {}, true, player, world.workspace } :: { any } do
			world.pass(1)
			world.ask(player, "DoorUse", bad)
		end
		world.ask(player, "DoorUse", nil)
		assert(door:GetAttribute("Open"))
	end,
	["every kind of door has a leaf, every key can be used"] = function()
		for _, prop in { "glass_door", "inner_door", "steel_door" } do
			local leaf = Doors.leaf(prop)
			assert(leaf and leaf.size[1] > 3 and leaf.size[2] > 7 and leaf.middle[1] > 1)
		end
		assert(Doors.leaf("nothing") == nil)
		local keys = 0
		for _, def in Items.list do
			keys += if def.key then 1 else 0
		end
		assert(keys == 10)
	end,
	["things turn up one by one, the outside first"] = function()
		local crate = Inventory.new("@crate", "crate")
		local bag, inner, tin =
			Inventory.new("daypack", "bag"), Inventory.new("bandage", "in"), Inventory.new("bandage", "out")
		assert(Inventory.add(bag, inner) == nil)
		assert(Inventory.add(crate, bag) == nil and Inventory.add(crate, tin) == nil)
		local seen: { [string]: boolean } = {}
		local order = {}
		while Search.next(crate, seen) do
			local item = Search.next(crate, seen)
			table.insert(order, item.uid)
			local view = Search.view(crate, seen)
			assert(not Inventory.contains(view, item.uid), "shown too early")
			seen[item.uid] = true
			assert(Inventory.contains(Search.view(crate, seen), item.uid))
		end
		assert(#order == 3 and order[3] == "in")
		assert(Inventory.contains(crate, "in") and crate.searching == nil, "the real one changed")
		local view = Search.view(crate, { bag = true, out = true })
		assert(not view.searching)
		assert(Inventory.find(view, "bag").item.searching, "there's more in the bag")
	end,
}
