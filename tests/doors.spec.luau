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
	["a locked door says what it takes"] = function()
		assert(string.find(Doors.why(true, nil), "Signal Box"))
		assert(string.find(Doors.why(false, "Number 9 work room key"), "Number 9 work room key", 1, true))
		assert(Doors.why(false, nil) == "Shut")
	end,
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
		assert(#noises == 5 and noises[1] == "eased" and noises[5] == "hand")
	end,
	["a boot opens what a hand would, faster and for everybody to hear"] = function()
		local world, player, doors = raid({ {}, { swing = 1 }, {} })
		local door = doors[1]
		local noises, hits = {}, {}
		world.load("Doors").onUse(function(_, _, how)
			table.insert(noises, how)
		end)
		world.load("Doors").onBurst(function(hit)
			hits = { hit(Vector3.new(102, 3, -2)), hit(Vector3.new(102, 3, 2)), hit(Vector3.new(108, 3, -2)) }
		end)
		stand(world, player, 102, 7)
		world.ask(player, "DoorUse", door, "kick")
		world.pass(1.2)
		assert(not door:GetAttribute("Open") and #noises == 0, "no leg is that long")
		stand(world, player, 102, 3)
		world.ask(player, "DoorUse", door, "kick")
		assert(player.Character:GetAttribute("HandsBusy") == "kick" and not door:GetAttribute("Open"))
		world.pass(0.5)
		assert(door:GetAttribute("Turn") == -Doors.WIDE or leaf(door).Position.Z < -1, "it flew at them")
		assert(door:GetAttribute("Bursts") == 1 and not door:GetAttribute("Broken"))
		assert(hits[1] == 1 and hits[2] == 0 and hits[3] == 0)
		world.pass(1)
		assert(player.Character:GetAttribute("HandsBusy") == nil)
		-- One that opens towards them takes two, and its lock is gone then.
		local other = doors[2]
		stand(
			world,
			player,
			202,
			if leaf(other):PointToObjectSpace(Vector3.new(202, 3, 3)).Z > 0 then -3 else 3
		)
		world.ask(player, "DoorUse", other, "kick")
		world.pass(1.2)
		assert(other:GetAttribute("Kicks") == 1 and not other:GetAttribute("Open"))
		world.ask(player, "DoorUse", other, "kick")
		world.pass(1.2)
		assert(other:GetAttribute("Bursts") == 1 and other:GetAttribute("Broken"))
		world.ask(player, "DoorUse", other)
		assert(math.abs(other:GetAttribute("Turn")) == Doors.LOOSE, "a broken one falls shut")
		assert(table.concat(noises, " ") == "burst kick burst hand", table.concat(noises, " "))
	end,
	["a door with a key holds, a barred one gives after a few kicks, not with a broken leg"] = function()
		local world, player, doors = raid({ {}, { key = "key_yard_office" }, {} })
		stand(world, player, 202, 3)
		for _ = 1, 8 do
			world.ask(player, "DoorUse", doors[2], "kick")
			world.pass(1.2)
		end
		assert(doors[2]:GetAttribute("Locked") and doors[2]:GetAttribute("Kicks") == 8, "no key needed")
		assert(Doors.gives(doors[1]) and not Doors.gives(doors[2]))
		doors[2]:SetAttribute("Weak", true)
		assert(Doors.gives(doors[2]))
		doors[3]:SetAttribute("Locked", true)
		world.load("Doors").push(Vector3.new(302, 3, 3), Vector3.new(0, 0, -1))
		assert(doors[3]:GetAttribute("Open"), "an enemy is stuck behind his own bar")
		local door = doors[1]
		door:SetAttribute("Locked", true)
		stand(world, player, 102, 3)
		player.Character:SetAttribute("HurtNoSprint", true)
		world.ask(player, "DoorUse", door, "kick")
		world.pass(1.2)
		assert(door:GetAttribute("Kicks") == nil)
		player.Character:SetAttribute("HurtNoSprint", false)
		local kicks = 0
		while door:GetAttribute("Locked") and kicks < 10 do
			world.ask(player, "DoorUse", door, "kick")
			world.pass(1.2)
			kicks += 1
		end
		assert(kicks >= 3 and kicks <= 5, `{kicks} kicks`)
		assert(door:GetAttribute("Broken") and door:FindFirstChild("Leaf").CollisionGroup == "Doors")
		for _, draw in { 0, 0.5, 0.999, 1 } do
			local takes = Doors.kicks("wood", true, false, draw)
			assert(takes >= 3 and takes <= 5)
			assert(Doors.kicks("metal", true, false, draw) == nil, "steel gave")
			assert(Doors.kicks("metal", false, false, draw) == 1)
		end
	end,
	["an enemy in a fight comes in with the boot first"] = function()
		local world, _, doors = raid({ {} })
		local enemy = instances.new("Model", "Enemy", world.workspace)
		assert(world.load("Doors").push(Vector3.new(102, 3, 3), Vector3.new(0, 0, -1), enemy))
		assert(doors[1]:GetAttribute("Bursts") == 1 and enemy:GetAttribute("Kicks") == 1)
	end,
	["half the doors are found shut, and pairs agree"] = function()
		local shut, cracks, wide = 0, 0, 0
		for i = 0, 999 do
			local turn = Doors.found(-74, i / 1000)
			assert(turn <= 0 and turn >= -74)
			if turn == 0 then
				shut += 1
			elseif turn > -Doors.ASIDE then
				cracks += 1
				assert(turn <= -6 and turn >= -25, `a crack of {turn}`)
			else
				wide += 1
			end
		end
		assert(shut == 500 and cracks > 100 and wide > 250)
		assert(Doors.found(40, 0) == 40, "one the map leaves half open")
		for _ = 1, 3 do
			local world = Server.new()
			world.dice = math.random
			local wideLeaf = Doors.leaf("inner_door").size[1]
			for _, at in
				{ CFrame.new(0, 0, 0), CFrame.new(2 * wideLeaf + 0.1, 0, 0) * CFrame.Angles(0, math.pi, 0) }
			do
				local part = instances.new("Part", "DoorPoint", world.workspace)
				part.CFrame = at
				part:SetAttribute("Prop", "inner_door")
				part:SetAttribute("Ajar", 80)
				part:AddTag("DoorPoint")
			end
			world.boot({ Range = { build = function() end, hit = function() end } })
			local turns = {}
			for _, thing in world.workspace:GetDescendants() do
				if thing:HasTag("Door") then
					table.insert(turns, thing:GetAttribute("Turn"))
				end
			end
			assert(#turns == 2 and turns[1] == turns[2], "one shut and one open")
		end
	end,
	["nobody sees through a shut door, but wood is thin"] = function()
		local world, player, doors = raid({ {} })
		local Eyes = world.load("Ai/Eyes")
		local from, to = Vector3.new(102, 4, 5), Vector3.new(102, 4, -5)
		local part = doors[1]:FindFirstChild("Leaf")
		world.wall = function(at: any, move: any, params: any): any
			local share = -at.Z / move.Z
			if table.find(params.FilterDescendantsInstances or {}, part) or share <= 0 or share > 1 then
				return nil
			end
			return if doors[1]:GetAttribute("Turn") == 0
				then { Instance = part, Position = at + move * share, Normal = Vector3.zAxis }
				else nil
		end
		assert(not Eyes.clear(from, to), "it looks through the wood")
		assert(Eyes.thin(from, to))
		assert(not Eyes.thin(from, Vector3.new(102, 4, 3)), "nothing in between at all")
		stand(world, player, 102, 3)
		world.ask(player, "DoorUse", doors[1], "kick")
		world.pass(1)
		assert(doors[1]:GetAttribute("Open") and Eyes.clear(from, to))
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
		assert(keys == 12)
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
