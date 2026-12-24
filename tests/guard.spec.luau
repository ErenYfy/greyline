--!strict
-- Cheaters are put back, refused and written down. Honest players with a bad
-- connection aren't.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Suspicion = harness.shared("Suspicion")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local HERE = Vector3.new(0, 3, 0)

local function start(at: any?): (any, any)
	local world = Server.new()
	world.roll = 0.99
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player = world.join(1, at or HERE)
	world.pass(0.5)
	player.Character.PivotTo = instances.move
	return world, player
end

local function record(world: any, player: any): any
	return world.load("Saves").data(player).watch
end

local function count(world: any, player: any, kind: string): number
	return record(world, player).counts[kind] or 0
end

local function at(player: any): any
	return player.Character.PrimaryPart.Position
end

-- A long wall along X at Z = 5, high as a house.
local wall = instances.new("Part")
wall.Size, wall.CFrame = Vector3.new(400, 20, 0.2), CFrame.new(0, 10, 5)
local function build(world: any)
	world.wall = function(from: any, move: any)
		if move.Y < 0 and math.abs(move.X) + math.abs(move.Z) < 0.01 then
			return if from.Y + move.Y <= 0
				then { Instance = wall, Position = Vector3.new(from.X, 0, from.Z), Normal = Vector3.yAxis }
				else nil
		end
		local share = (5 - from.Z) / move.Z
		if move.Z == 0 or share < 0 or share > 1 then
			return nil
		end
		return { Instance = wall, Position = from + move * share, Normal = Vector3.new(0, 0, -1) }
	end
end

local function rifle(world: any, player: any): any
	local gun = world.load("GunServer").held(player)
	assert(gun, "no gun in hand")
	return gun
end

local function files(folder: string, list: { string })
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			files(path, list)
		else
			table.insert(list, path)
		end
	end
end

return {
	["what clients send is on the list, and the servers listen to all of it"] = function()
		local list = {}
		files("src/client", list)
		files("src/raid/client", list)
		files("src/hideout/client", list)
		local names = Server.new().net.fromClient
		local used = {}
		for _, path in list do
			local text = fs.readFile(path)
			-- GunController sends through `tell`, which is quiet on the hideout's range.
			for _, way in { 'Net%.event%("(%w+)"%)%s*:FireServer', '%f[%w]tell%("(%w+)"' } do
				for name in string.gmatch(text, way) do
					assert(names[name], `{name} in {path} isn't in FROM_CLIENT`)
					used[name] = true
				end
			end
		end
		for name in names do
			assert(used[name], `no client sends {name}`)
		end
	end,
	["a message only the server sends gets them removed"] = function()
		local world, player = start()
		world.ask(player, "HealthState", {})
		assert(player.kicked, "still here")
		assert(count(world, player, "forged") == 1)
	end,
	["a flood gets them removed, ten seconds of backlog don't"] = function()
		local world, player = start()
		for _ = 1, 400 do
			world.ask(player, "Look", 10)
		end
		assert(not player.kicked and record(world, player).score == 0)
		for _ = 1, 4000 do
			world.ask(player, "Look", 10)
		end
		assert(player.kicked)
	end,
	["nonsense is written down but kicks nobody"] = function()
		local world, player = start()
		for i = 1, 20 do
			world.ask(player, "InventoryAsk", "look", if i % 2 == 0 then 0 / 0 else string.rep("x", 5000))
			world.pass(1.1)
		end
		assert(count(world, player, "junk") > 10 and not player.kicked)
	end,
	["what honest players send is never nonsense"] = function()
		local world, player = start()
		world.ask(
			player,
			"TraderAsk",
			"sell",
			"halme",
			table.create(harness.shared("Traders/Deals").MOST_SOLD, "uid")
		)
		world.pass(1.1)
		world.ask(player, "LobbyAsk", "invite", 9_876_543_210) -- the id of a new account
		assert(count(world, player, "junk") == 0)
	end,
	["running too fast, flying and teleporting are undone and written down"] = function()
		local world, player = start()
		for i = 1, 60 do
			instances.move(player.Character, CFrame.new(at(player) + Vector3.new(2, 0, 0)))
			world.pass(0.05)
		end
		assert(count(world, player, "speed") > 0 and at(player).X < 100, `got to {at(player)}`)
		world, player = start()
		instances.move(player.Character, CFrame.new(400, 3, 0))
		world.pass(0.5)
		assert(at(player).X < 1 and count(world, player, "speed") == 1)
		for i = 1, 60 do
			instances.move(player.Character, CFrame.new(at(player) + Vector3.new(0, 0.6, 0)))
			world.pass(0.05)
		end
		assert(count(world, player, "air") > 0 and at(player).Y < 25 and not player.kicked)
	end,
	["a connection that hangs for two seconds costs an honest runner nothing"] = function()
		local world, player = start()
		local x = 0
		for i = 1, 400 do
			x += 18 / 20
			if i % 100 > 40 or i % 100 == 0 then
				instances.move(player.Character, CFrame.new(x, 3, 0))
			end
			world.pass(0.05)
			if i % 100 > 40 then
				assert(math.abs(at(player).X - x) < 0.01, `pulled back at {x}`)
			end
		end
		assert(record(world, player).score == 0)
	end,
	["nobody walks through a wall"] = function()
		local world, player = start()
		build(world)
		for i = 1, 40 do
			instances.move(player.Character, CFrame.new(at(player) + Vector3.new(0, 0, 0.5)))
			world.pass(0.05)
		end
		assert(at(player).Z < 5.01 and count(world, player, "wall") > 0, `at {at(player)}`)
	end,
	["nobody loots through a wall or from afar"] = function()
		local world, player = start()
		local inventory = world.load("InventoryServer")
		local places =
			{ near = Vector3.new(0, 1, 4), behind = Vector3.new(0, 1, 8), far = Vector3.new(90, 1, 0) }
		for name, place in places do
			local crate = Inventory.new("@crate", name)
			Inventory.add(crate, Inventory.new("bandage", `{name}1`))
			inventory.open(crate, function()
				return place
			end)
		end
		build(world)
		local function looked(name: string): boolean
			world.ask(player, "InventoryAsk", "look", name)
			local last = world.last(player, "InventoryRoot")
			return last ~= nil and last[2] ~= nil and last[2].uid == name
		end
		assert(looked("near") and not looked("behind") and not looked("far"))
		assert(count(world, player, "reach") == 1)
	end,
	["clients hear about loot nearby, and nothing else"] = function()
		local world, player = start()
		local loot = world.load("Loot")
		loot.drop(Inventory.new("bandage", "here"), CFrame.new(20, 3, 0))
		loot.drop(Inventory.new("bandage", "there"), CFrame.new(300, 3, 0))
		world.pass(1)
		local function knows(): { any }
			local known = {}
			for _, args in world.told(player, "LootNear") do
				for uid, thing in args[1] do
					known[uid] = thing
				end
				for _, uid in args[2] do
					known[uid] = nil
				end
			end
			local list = {}
			for _, thing in known do
				table.insert(list, thing)
			end
			return list
		end
		assert(#knows() == 1 and knows()[1].at.Position.X == 20)
		for _, thing in world.workspace:GetDescendants() do
			assert(not thing:HasTag("Loot"), "clients can see it in the world")
		end
		instances.move(player.Character, CFrame.new(300, 3, 0))
		world.load("Characters").moved(player, at(player))
		world.pass(1)
		assert(#knows() == 1 and knows()[1].at.Position.X == 300)
	end,
	["shots nobody could hear aren't sent to them"] = function()
		local world, player = start()
		local near, far = world.join(2, Vector3.new(0, 3, 100)), world.join(3, Vector3.new(9000, 3, 0))
		world.pass(1)
		rifle(world, player)
		world.ask(player, "GunFire", at(player) + Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1))
		world.pass(0.2)
		assert(#world.told(near, "GunFire") == 1 and #world.told(far, "GunFire") == 0)
	end,
	["a muzzle held round the corner shoots from the head"] = function()
		local world, player = start()
		rifle(world, player)
		local from
		world.load("GunServer").onShot(function(_, _, origin)
			from = origin
		end)
		local head = player.Character:FindFirstChild("Head").Position
		world.ask(player, "GunFire", head + Vector3.new(0.5, -0.5, -3), Vector3.new(0, 0, -1))
		assert(from.Z < head.Z - 2, "a normal shot leaves from the muzzle")
		world.pass(0.5)
		world.ask(player, "GunFire", head + Vector3.new(5, 0, -1), Vector3.new(0, 0, -1))
		assert((from - head).Magnitude < 0.01)
	end,
	["hitting people without looking at them, or without any recoil, is written down"] = function()
		local world, player = start()
		local victim = world.join(2, Vector3.new(0, 3, -60))
		world.pass(1)
		local gun = world.load("GunServer")
		rifle(world, player)
		local hits = 0
		gun.onHit(function()
			hits += 1
		end)
		world.wall = function(from: any, move: any)
			if math.abs(move.X) + math.abs(move.Z) < 0.01 then
				return { Instance = wall, Position = from + move, Normal = Vector3.yAxis } -- the ground
			end
			if from.Z > -60 and from.Z + move.Z <= -60 then
				return {
					Instance = victim.Character:FindFirstChild("LeftFoot"),
					Position = from,
					Normal = Vector3.zAxis,
				}
			end
			return nil
		end
		local function fire(turn: number)
			instances.move(player.Character, CFrame.new(at(player)) * CFrame.Angles(0, turn, 0))
			local head = player.Character:FindFirstChild("Head").Position
			world.ask(player, "GunFire", head + Vector3.new(0, 0, -2), Vector3.new(0, 0, -1))
			world.pass(1)
		end
		fire(0)
		fire(0.3)
		assert(
			hits == 2 and record(world, player).score == 0,
			`{hits} hits, {table.concat(record(world, player).notes, ", ")}`
		)
		fire(math.pi / 2)
		assert(count(world, player, "aim") == 1)
		assert(count(world, player, "steady") == 0)
		for _ = 1, 12 do
			world.ask(player, "GunFire", at(player) + Vector3.new(0, 1.5, 2), Vector3.new(0, 0, 1))
			world.pass(0.1)
		end
		assert(count(world, player, "steady") == 1 and not player.kicked)
	end,
	["one odd moment is forgotten, many add up"] = function()
		local one = Suspicion.new()
		assert(Suspicion.add(one, "speed", 0, 1) == nil)
		assert(Suspicion.score(one, 3600) < 0.1 and one.counts.speed == 1)
		local crossed = {}
		for i = 1, 40 do
			local level = Suspicion.add(one, "wall", 3600 + i, 1, "3 studs")
			if level then
				table.insert(crossed, level)
			end
		end
		assert(table.concat(crossed, " ") == "10 30", table.concat(crossed, " "))
		assert(#one.notes == 20)
	end,
}
