--!strict
-- Cheaters are put back, refused and written down. Honest players with a bad
-- connection aren't.
local fs = require("@lune/fs")
local harness = require("./harness")
local instances = require("./instances")
local Legs = require("./legs")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Suspicion = harness.shared("Suspicion")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local HERE = Vector3.new(0, 3, 0)

local function start(at: any?, places: string?): (any, any)
	local world = Server.new()
	world.workspace:SetAttribute("Places", places)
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
	["every message is there once"] = function()
		-- Of two with one name a client may find the one the server doesn't use.
		local seen = {}
		local list = string.match(fs.readFile("src/shared/Net.luau"), "local NAMES: { Name } = (%b{})")
		for name in string.gmatch(assert(list, "no list"), '"(%w+)"') do
			assert(not seen[name], `{name} is there twice`)
			seen[name] = true
		end
	end,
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
	["who falls through a gap in the map stands on its edge again, unhurt"] = function()
		local world, player = start()
		local wide, deep = 8, false
		world.wall = function(from: any, move: any)
			local over = math.abs(from.X) < wide
			local level = if over then (if deep then -60 else nil) else 0
			if move.Y >= 0 or level == nil or from.Y < level or from.Y + move.Y > level then
				return nil
			end
			return { Instance = wall, Position = Vector3.new(from.X, level, from.Z), Normal = Vector3.yAxis }
		end
		local function fall(): any
			local y, speed = 3, 0
			instances.move(player.Character, CFrame.new(20, 3, 0))
			world.load("Characters").moved(player, at(player))
			world.pass(0.5)
			for x = 19, 7, -1 do
				instances.move(player.Character, CFrame.new(x, 3, 0))
				world.pass(0.1)
			end
			local lowest = 3
			for _ = 1, 24 do
				speed += 196.2 * 0.05
				y = at(player).Y - speed * 0.05
				if at(player).X > 7.5 or deep and y < -57 then
					break
				end
				instances.move(player.Character, CFrame.new(7, y, 0))
				world.pass(0.05)
				lowest = math.min(lowest, y)
			end
			world.pass(1)
			return lowest
		end
		assert(fall() < -35)
		harness.near(at(player).Y, 3, 0.1)
		assert(at(player).X >= 8 and at(player).X < 10, `at {at(player)}`)
		assert(world.load("Health").condition(player.Character).health == 1, "hurt")
		assert(count(world, player, "air") + count(world, player, "speed") == 0, "no cheat")
		-- A deep shaft with a floor is a fall like any other.
		deep = true
		fall()
		assert(at(player).Y < -40, "a real fall ends where it ends")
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
	["the canal of the old map helps nobody fly in the lower streets of the new town"] = function()
		for _, places in { "station_street,miners_flats,station", "" } do
			local world, player = start(Vector3.new(0, -12, 0), if places ~= "" then places else nil)
			for i = 1, 60 do
				instances.move(player.Character, CFrame.new(at(player).X, -12, 0))
				world.pass(0.05)
			end
			assert(
				(count(world, player, "air") > 0) == (places ~= ""),
				`{places}: {count(world, player, "air")}`
			)
		end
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
	["whoever climbs or vaults a wall is not pulled back"] = function()
		local Climb, Movement = harness.shared("Climb"), harness.shared("Movement")
		for _, height in { 1.8, 3, 3.6, 4.4, 5.6 } do
			for _, speed in { 0, Movement.WALK, Movement.SPRINT } do
				for _, thick in { 0.5, 8 } do
					for late = 0, 4 do
						local world, player = start()
						local boxes = {
							Legs.box(-200, -1, -200, 400, 1, 400),
							Legs.box(-50, 0, -30 - thick, 100, height, thick),
						}
						local cast = Legs.caster(boxes)
						world.wall = function(from: any, move: any)
							local hit = cast(from, move)
							return if hit then { Position = hit.at, Normal = hit.normal } else nil
						end
						local hip = Vector3.new(0, 3, 0)
						local z = -20
						local function put(feet: any)
							instances.move(player.Character, CFrame.new(feet + hip))
							world.pass(0.05)
						end
						instances.move(player.Character, CFrame.new(0, 3, z))
						world.load("Characters").moved(player, Vector3.new(0, 3, z))
						world.pass(0.05 * late) -- the checks fall somewhere else each time
						while z > -29 do
							z = math.max(-29, z - math.max(speed, 6) * 0.05)
							put(Vector3.new(0, 0, z))
						end
						local way = Climb.find(cast, Vector3.new(0, 0.05, z), Vector3.new(0, 0, -1), speed, 0)
						assert(way, `no way over {height}`)
						local t = 0
						while t < way.time do
							t = math.min(way.time, t + 0.05)
							put(Climb.at(way, t / way.time))
						end
						local feet, fell = way.to, 0
						local floor = if thick > 1 then height else 0
						for _ = 1, 30 do
							fell += 196.2 * 0.05
							feet = Vector3.new(0, math.max(floor, feet.Y - fell * 0.05), feet.Z)
							put(feet)
						end
						local away = (at(player) - feet - hip).Magnitude
						local what = `{way.kind} over {height} x {thick} at {speed}, {late}`
						assert(away < 0.1, `{what}: {away} studs off`)
						for _, kind in { "wall", "air", "speed" } do
							assert(count(world, player, kind) == 0, `{what}: {kind}`)
						end
					end
				end
			end
		end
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
	["a head that is far from its body sees, hears and shoots nothing there"] = function()
		local world, player = start()
		local other = world.join(2, Vector3.new(600, 3, 0))
		world.pass(1)
		rifle(world, player)
		local from
		world.load("GunServer").onShot(function(_, _, origin)
			from = origin
		end)
		local head = player.Character:FindFirstChild("Head")
		head.CFrame, head.Position = CFrame.new(595, 4.5, 0), Vector3.new(595, 4.5, 0)
		world.ask(player, "GunFire", Vector3.new(595, 4.5, 0), Vector3.new(1, 0, 0))
		assert(from == nil, "a shot from where only the head is")
		world.ask(player, "GunFire", at(player) + Vector3.new(0, 1.5, -2), Vector3.new(0, 0, -1))
		assert(from and (from - at(player)).Magnitude < 6)
		world.ask(other, "Callout", "medic")
		world.ask(other, "Callout", "contact")
		assert(#world.told(player, "Callout") == 0, "the ears are where the head is")
	end,
	["nobody far away is told where a light lies, a mine clicks or a bang really was"] = function()
		local world, player = start()
		local near, far = world.join(2, Vector3.new(0, 3, 60)), world.join(3, Vector3.new(2000, 3, 0))
		world.pass(1)
		world.unit = Vector3.xAxis
		local grenades = world.load("Grenades")
		grenades.throw(player.Character, "light_stick", HERE, Vector3.zero)
		grenades.throw(player.Character, "grenade_frag", HERE, Vector3.zero)
		grenades.throw(player.Character, "grenade_smoke", HERE, Vector3.zero)
		world.pass(8)
		local function heard(who: any): { [string]: number }
			local list = {}
			for _, told in world.told(who, "GrenadeBang") do
				list[told[2]] = (told[3] - HERE).Magnitude
			end
			return list
		end
		local close, off = heard(near), heard(far)
		assert(close.light_stick and close.grenade_frag and close.grenade_smoke)
		assert(close.grenade_frag < 5)
		assert(off.light_stick == nil and off.grenade_frag > 50 and off.grenade_smoke < 5)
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
