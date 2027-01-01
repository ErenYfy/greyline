--!strict
-- The whole raid server with enemies in it: they appear, walk, see, shoot real
-- bullets that hurt, die and leave their things. Only physics is made up.
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Items = harness.shared("Items")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local block, marker, start = field.block, field.marker, field.new

local function boot(world: any)
	world.boot({ Range = { build = function() end, hit = function() end } })
end

local function enemies(world: any): { any }
	local folder = world.workspace:FindFirstChild("Enemies")
	local list = {}
	for _, model in if folder then folder:GetChildren() else {} do
		if world.load("Health").alive(model) then
			table.insert(list, model)
		end
	end
	return list
end

-- 60 studs from the first of them, where the others stand furthest away: close
-- up, they would be in the way of everybody's bullets.
local function meeting(world: any): any
	local list = enemies(world)
	local best, widest = nil, -1
	for i = 0, 7 do
		local way = Vector3.new(math.sin(i * math.pi / 4), 0, math.cos(i * math.pi / 4))
		local at = list[1].PrimaryPart.Position + way * 60
		local room = math.huge
		for _, model in list do
			room = math.min(room, (model.PrimaryPart.Position - at).Magnitude)
		end
		if room > widest + 1 then
			best, widest = at, room
		end
	end
	return best
end

local function patrols(world: any, zone: string, around: any)
	for _, off in { { 30, 0 }, { 0, 30 }, { -30, 0 }, { 0, -30 } } do
		marker(world, "EnemyPatrol", around + Vector3.new(off[1], 0, off[2]), { Zone = zone })
	end
end

local function wound(world: any, model: any, by: any, times: number)
	for _ = 1, times do
		world
			.load("Health")
			.damage(model, "thorax", { damage = 60, penetration = 60, armorDamage = 0.4, by = by })
	end
end

local function put(world: any, player: any, at: any)
	instances.move(player.Character, CFrame.new(at))
	world.load("Characters").moved(player, at)
end

-- One spawn point, one player far enough away, and time for the first wave.
local function raid(playerAt: any, enemyAt: any, walls: { Block }?, seed: number?): (any, any)
	local world = start(walls or {}, seed)
	marker(world, "EnemySpawn", enemyAt, { Zone = "Yard", Danger = 0.9 })
	patrols(world, "Yard", enemyAt)
	boot(world)
	local player = world.join(1, playerAt)
	world.pass(1.5)
	return world, player
end

return {
	["a raid without marked places has no enemies and no errors"] = function()
		local world = start({})
		boot(world)
		world.join(1, Vector3.new(0, 3, 0))
		world.pass(3)
		assert(#enemies(world) == 0)
	end,
	["groups arrive away from players, armed, and walk about"] = function()
		local world = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(12)
		local all = enemies(world)
		assert(#all == 8, `{#all} enemies for one player`)
		local before = {}
		for i, model in all do
			local holding = model:GetAttribute("Holding")
			assert(model:GetAttribute("Low"))
			if model:GetAttribute("Enemy") == "drifter" then
				assert(Items.get(holding).gun and model:FindFirstChild("HeldGun"), "no gun in its hands")
			else
				assert(string.find(model:GetAttribute("Act"), "^ready melee"), "no blade in its hands")
			end
			assert(string.find(model:GetAttribute("Worn"), "uniform_"), "no clothes")
			before[i] = model.PrimaryPart.Position
		end
		world.pass(15)
		local moved = 0
		for i, model in all do
			moved += if (model.PrimaryPart.Position - before[i]).Magnitude > 5 then 1 else 0
		end
		assert(moved >= 4, `only {moved} walked`)
	end,
	["nobody appears next to a player or in their view"] = function()
		local world = raid(Vector3.new(0, 3, 0), Vector3.new(100, 0, 0))
		world.pass(10)
		assert(#enemies(world) == 0, "too close")
		local open = raid(Vector3.new(0, 3, 0), Vector3.new(300, 0, 0))
		open.pass(10)
		assert(#enemies(open) == 0, "in plain sight")
		local wall = block("Wall", Vector3.new(148, 0, -200), Vector3.new(152, 20, 200))
		local hidden = raid(Vector3.new(0, 3, 0), Vector3.new(300, 0, 0), { wall })
		hidden.pass(10)
		assert(#enemies(hidden) > 0, "nobody behind the wall either")
	end,
	["an enemy that sees a player shoots them dead with real bullets"] = function()
		local wall = block("Wall", Vector3.new(148, 0, -20), Vector3.new(152, 20, 20))
		local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(260, 0, 0), { wall })
		world.pass(6)
		assert(#enemies(world) > 0)
		-- Steps out right in front of them.
		local corpse = player.Character
		put(world, player, meeting(world))
		local killer: any = nil
		world.load("Health").onDeath(function(character, death)
			if character == corpse then
				killer = death.by
			end
		end)
		for _ = 1, 60 do
			world.pass(0.5)
			if killer then
				break
			end
		end
		assert(killer and killer:GetAttribute("Enemy"), "the player lived")
		local shots = 0
		for _, message in world.sent do
			shots += if message.name == "GunFire" then 1 else 0
		end
		assert(shots >= 1 and shots < 400, `{shots} shots`)
	end,
	["an enemy whose gun jams clears it and shoots on"] = function()
		local Wear = harness.shared("Guns/Wear")
		local chance = Wear.chance
		Wear.chance = function()
			return 0.5
		end
		-- Revolvers and old shotguns have no bolt that jams.
		local kind = harness.shared("Ai/Kinds").get("drifter")
		local looks, guns, grenades = kind.looks, kind.guns, kind.grenades
		kind.looks, kind.guns = nil, { "vk47_bastion", "ar556_sentry" }
		kind.grenades = { 0, 0 } -- one of those would end it: only shots do nothing here
		local cleared, shot = {}, 0
		local ok, problem = pcall(function()
			local wall = block("Wall", Vector3.new(148, 0, -20), Vector3.new(152, 20, 20))
			local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(260, 0, 0), { wall })
			world.pass(6)
			local at = enemies(world)[1].PrimaryPart.Position + Vector3.new(0, 0, 60)
			world.load("GunServer").onShot(function()
				shot += 1
			end)
			-- Stands there and is shot at, and nothing comes of it.
			world.load("Health").hit = function()
				return true
			end
			world.load("Health").blast = function() end
			local busy: { [any]: any } = {}
			for _ = 1, 600 do
				put(world, player, at)
				-- Nobody shoots past a friend with a knife who stands right there.
				for _, model in enemies(world) do
					if model:GetAttribute("Holding") == nil then
						model.PrimaryPart.CFrame = CFrame.new(at + Vector3.new(0, 0, 150))
					end
				end
				world.pass(0.1)
				for _, model in enemies(world) do
					local now = model:GetAttribute("Reloading")
					local before = busy[model]
					if before and Wear.lost(before) and now == nil then
						cleared[before] = (cleared[before] or 0) + 1
					end
					busy[model] = now
				end
			end
		end)
		Wear.chance, kind.looks, kind.guns, kind.grenades = chance, looks, guns, grenades
		assert(ok, problem)
		local kinds, total = 0, 0
		for _, count in cleared do
			kinds += 1
			total += count
		end
		assert(kinds >= 2 and total >= 3 and shot > total, `{kinds} kinds, {total} cleared, {shot} shots`)
	end,
	["drifters leave one of their own alone, until they are shot at"] = function()
		local wall = block("Wall", Vector3.new(148, 0, -20), Vector3.new(152, 20, 20))
		local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(260, 0, 0), { wall })
		local drifters = world.load("Drifters")
		local turned = false
		drifters.friend = function(model: any, kind: string): boolean
			return model == player.Character and (kind == "drifter" or kind == "cutter") and not turned
		end
		drifters.turn = function(model: any)
			turned = turned or model == player.Character
		end
		world.pass(6)
		local first = enemies(world)[1]
		put(world, player, first.PrimaryPart.Position + Vector3.new(0, 0, 60))
		local function shots(): number
			local count = 0
			for _, message in world.sent do
				count += if message.name == "GunFire" then 1 else 0
			end
			return count
		end
		world.pass(15)
		assert(player.humanoid.Health == 100 and shots() == 0, "shot a friend")
		wound(world, first, player.Character, 1)
		assert(turned)
		world.pass(12)
		assert(shots() > 0, "nobody minded")
	end,
	["nobody jumps over a railing and down a floor, but takes the stairs"] = function()
		local world = start({})
		boot(world)
		local up, down = Vector3.new(0, 18, 0), Vector3.new(10, 0, 0)
		local stairs = {
			Vector3.new(30, 18, 0),
			Vector3.new(36, 13, 0),
			Vector3.new(42, 8, 0),
			Vector3.new(48, 3, 0),
			down,
		}
		local asked = 0
		world.path = function(_, _, agent)
			asked += 1
			return if agent.AgentCanJump then { down } else stairs
		end
		local Walker = world.load("Ai/Walker")
		local sent: any = nil
		local humanoid = {
			MoveTo = function(_, to: any)
				sent = to
			end,
		}
		local walker = Walker.new(humanoid :: any, { Position = up } :: any)
		Walker.step(walker, down, 0)
		assert(asked == 2 and sent == stairs[1], "took the short way down")
		-- With no other way it stays where it is.
		world.path = function()
			return { down }
		end
		walker = Walker.new(humanoid :: any, { Position = up } :: any)
		Walker.step(walker, down, 0)
		assert(walker.stuck, "jumped off")
	end,
	["where the way ends at the wrong side of a wall they give up"] = function()
		local world = start({})
		boot(world)
		local here = Vector3.new(0, 3, 0)
		world.path = function(from)
			return { from }
		end
		local Walker = world.load("Ai/Walker")
		local humanoid = { MoveTo = function() end }
		local function tried(goal: any): boolean
			local walker = Walker.new(humanoid :: any, { Position = here } :: any)
			for i = 0, 20 do
				Walker.step(walker, goal, world.now + i / 5)
			end
			return walker.stuck
		end
		assert(tried(Vector3.new(5, 0, 0)), "beyond the wall")
		assert(tried(Vector3.new(0, 4, 1)), "on the ledge above")
		assert(not tried(Vector3.new(1.5, 0, 1)), "as good as there")
	end,
	["a goal that moves on a bit doesn't turn them round"] = function()
		local world = start({})
		boot(world)
		local root: any = { Position = Vector3.zero, AssemblyLinearVelocity = Vector3.new(8, 0, 0) }
		local first, further = Vector3.new(30, 0, 0), Vector3.new(40, 0, 6)
		local round = { Vector3.new(0, 0, 0), Vector3.new(0, 0, 9), further }
		world.path = function(_, to)
			return if to == first then { Vector3.new(10, 0, 0), Vector3.new(20, 0, 0), first } else round
		end
		local Walker = world.load("Ai/Walker")
		local sent: any = nil
		local humanoid = {
			MoveTo = function(_, to: any)
				sent = to
			end,
		}
		local walker = Walker.new(humanoid :: any, root)
		Walker.step(walker, first, 0)
		root.Position = Vector3.new(8, 0, 0)
		Walker.step(walker, first, 0.2)
		Walker.step(walker, further, 0.4) -- the best way there leads round the other side
		assert(sent.X > 8, `turned back to {sent}`)
		-- On the last bit of it the rest is asked for.
		world.path = function()
			return { further }
		end
		root.Position = Vector3.new(19, 0, 0)
		Walker.step(walker, further, 0.6)
		Walker.step(walker, further, 0.8)
		assert(sent == further, `ends at {sent}`)
		assert(not walker.stuck, "stuck")
	end,
	["the way there tells whether a place lies behind them, not where it is"] = function()
		local world = start({})
		boot(world)
		local ahead, round = Vector3.new(0, 0, -40), Vector3.new(0, 0, 40)
		world.path = function(_, to)
			-- The one ahead is behind a wall: the way there leads back first.
			return if to == ahead
				then { Vector3.new(0, 0, 12), Vector3.new(20, 0, 12), ahead }
				elseif to == round then { Vector3.new(8, 0, -6), Vector3.new(20, 0, 20), round }
				else nil
		end
		local Walker, came = world.load("Ai/Walker"), Vector3.new(0, 0, -1)
		assert(Walker.leads(Vector3.zero, came, { ahead, round }) == 2, "walks back")
		assert(Walker.leads(Vector3.zero, came, { ahead }) == nil, "not even one leads on")
		assert(Walker.leads(Vector3.zero, came, { Vector3.new(90, 0, 0), round }) == 2, "no way there at all")
	end,
	["getting over a wall is heard on the server, by how fast the body rose"] = function()
		local Climb = harness.shared("Climb")
		local world = start({ block("Wall", Vector3.new(1.4, 0, -5), Vector3.new(2, 3, 5)) })
		boot(world)
		local player = world.join(1, Vector3.new(0, 3, 0))
		world.pass(1)
		local heard: { number } = {}
		world.load("Ai").hear = function(_, loudness)
			table.insert(heard, loudness)
		end
		local function cast(from: any, move: any): any
			return require("./legs").caster({
				{ from = Vector3.new(-50, -1, -50), to = Vector3.new(50, 0, 50) },
				{ from = Vector3.new(1.4, 0, -5), to = Vector3.new(2, 3, 5) },
			})(from, move)
		end
		local function over(speed: number): number
			put(world, player, Vector3.new(0, 3, 0))
			world.pass(0.5)
			table.clear(heard)
			local way = Climb.find(cast, Vector3.new(0, 0.05, 0), Vector3.new(1, 0, 0), speed, 0)
			local t = 0
			while t < way.time do
				t += 1 / 30
				local at = Climb.at(way, t / way.time) + Vector3.new(0, 3, 0)
				instances.move(player.Character, CFrame.new(at))
				world.pass(1 / 30)
			end
			assert(#heard == 1, `heard {#heard} times at {speed}`)
			return heard[1]
		end
		local run, still = over(18), over(0)
		assert(run > still * 1.4, `{run} {still}`)
	end,
	["hands at work are heard as well, and boots by what is under them"] = function()
		local Senses = harness.shared("Ai/Senses")
		local world = start({})
		boot(world)
		local player = world.join(1, Vector3.new(0, 3, 0))
		world.pass(1)
		local heard: { number } = {}
		world.load("Ai").hear = function(_, loudness)
			table.insert(heard, loudness)
		end
		local body = player.Character
		local function once(name: string, value: any): number?
			body:SetAttribute(name, value)
			world.pass(0.6)
			body:SetAttribute(name, nil)
			local loud = heard[1]
			world.pass(0.6)
			table.clear(heard)
			return loud
		end
		assert(once("Act", "treat bandage") == Senses.LOUDNESS.treat)
		assert(once("Act", "yield") == nil)
		assert(once("Prone", true) == Senses.LOUDNESS.gear)
		assert(once("Searching", true) == Senses.LOUDNESS.search)
		local eyes = world.load("Ai/Eyes")
		assert(eyes.floor(body:FindFirstChild("HumanoidRootPart")) ~= nil)
		local here = Vector3.new(0, 5, 0)
		-- One wall across the way at 20 studs, a stud thick.
		world.wall = function(from: any, move: any): any
			local part = (20 - from.X) / move.X
			local at = if move.X ~= 0 and part >= 0 and part <= 1 then from + move * part else nil
			return at
				and { Position = at, Instance = { Transparency = 0, Anchored = true, IsA = function() end } }
		end
		assert(eyes.walls(here, Vector3.new(15, 5, 0)) == 0)
		assert(eyes.walls(here, Vector3.new(30, 5, 0)) == 1)
		assert(eyes.walls(here, Vector3.new(300, 5, 0)) > 1, "a house far away")
	end,
	["a dead enemy leaves its things and stops thinking"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		local model = enemies(world)[1]
		local at = model.PrimaryPart.Position
		wound(world, model, player.Character, 4)
		assert(
			not world.load("Health").alive(model) and model:FindFirstChild("HumanoidRootPart"):HasTag("Loot")
		)
		assert(model.Parent.Name == "Bodies")
		world.pass(3)
		assert((model.PrimaryPart.Position - at).Magnitude < 0.01, "a dead man walks")
		-- The player can search it from next to it, and take the gun.
		instances.move(player.Character, CFrame.new(at + Vector3.new(3, 0, 0)))
		world.load("Characters").moved(player, at + Vector3.new(3, 0, 0))
		player.Character:SetAttribute("SkillSearch", 0.02)
		local uid = model:FindFirstChild("HumanoidRootPart"):GetAttribute("Root")
		world.ask(player, "InventoryAsk", "look", uid)
		-- A friend of the dead one may come and shoot, so look only as long as it takes.
		local gun: any = nil
		for _ = 1, 20 do
			world.pass(0.05)
			for _, message in world.sent do
				local seen = message.name == "InventoryRoot" and message.args[1] == uid and message.args[2]
				gun = gun or (seen and (seen.parts.primary or seen.parts.secondary or seen.parts.holster))
			end
			if gun then
				break
			end
		end
		assert(gun and Items.get(gun.id).gun)
	end,
	["armor on the dead is as battered as the shots left it"] = function()
		local drifter = harness.shared("Ai/Kinds").get("drifter")
		local looks = drifter.looks
		drifter.wears, drifter.looks = { armor = { "vest_heavy" } }, nil
		harness.shared("Ai/Bosses").CUTTER = 0
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		drifter.wears, drifter.looks = nil, looks
		harness.shared("Ai/Bosses").CUTTER = 0.14
		local model, health = enemies(world)[1], world.load("Health")
		local body: any = nil
		local inventory = world.load("InventoryServer")
		local open = inventory.open
		inventory.open = function(item: any, ...: any)
			body = item
			return open(item, ...)
		end
		local shots = 0
		while health.alive(model) and shots < 40 do
			shots += 1
			health.damage(
				model,
				"thorax",
				{ damage = 40, penetration = 20, armorDamage = 0.5, by = player.Character }
			)
		end
		local vest = body.parts.armor
		local new = Items.get("vest_heavy").armor.durability
		-- It started at 80 of 100 at least, and at most new.
		assert(vest.durability < new * 0.8 - shots * 2, `{vest.durability} of {new} after {shots}`)
	end,
	["being shot from far away wakes them all up and friends hear it"] = function()
		local world, player = raid(Vector3.new(-300, 3, 0), Vector3.new(250, 0, 0), {
			block("Wall", Vector3.new(-52, 0, -200), Vector3.new(-48, 20, 200)),
		})
		world.pass(5)
		local hit = enemies(world)[1]
		wound(world, hit, player.Character, 1)
		world.pass(1.5)
		local doing = hit:GetAttribute("Doing")
		assert(doing ~= "patrol" and doing ~= "follow", `it just goes on: {doing}`)
	end,
	["they run from grenades and are blinded by flashes"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		put(world, player, Vector3.new(-150, 3, 0)) -- near enough for them to think quickly
		world.pass(1.2)
		local model = enemies(world)[1]
		local grenades = world.load("Grenades")
		local at = model.PrimaryPart.Position
		grenades.throw(model, "grenade_frag", at + Vector3.new(4, 0, 0), Vector3.zero)
		world.pass(2)
		assert(model:GetAttribute("Doing") == "dodge", model:GetAttribute("Doing"))
		assert((model.PrimaryPart.Position - at).Magnitude > 12)
		world.pass(4)
		assert(model:GetAttribute("Doing") ~= "dodge" and world.load("Health").alive(model))
		local head = model:FindFirstChild("Head").Position
		-- From all sides: it walks on until the bang, and may look anywhere.
		for _, side in { Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis } do
			grenades.throw(player.Character, "grenade_flash", head + side * 20, Vector3.zero)
		end
		world.pass(2.2)
		assert(model:GetAttribute("Doing") == "blind", model:GetAttribute("Doing"))
	end,
	["they throw the grenades they carry, one at a time"] = function()
		local drifter = harness.shared("Ai/Kinds").get("drifter")
		local usual = drifter.grenades
		drifter.grenades = { 3, 3 }
		local wall = block("Wall", Vector3.new(148, 0, -20), Vector3.new(152, 20, 20))
		local thrown, acted = 0, false
		for seed = 1, 6 do
			local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(260, 0, 0), { wall }, seed)
			world.pass(6)
			local first = enemies(world)[1]
			-- Shot at from behind the wall, then nobody to be seen.
			put(world, player, Vector3.new(140, 3, 0))
			for _, model in enemies(world) do
				world
					.load("Health")
					.damage(
						model,
						"leftArm",
						{ damage = 5, penetration = 60, armorDamage = 0, by = player.Character }
					)
			end
			for _ = 1, 150 do
				world.pass(0.2)
				for _, model in enemies(world) do
					acted = acted or string.find(model:GetAttribute("Act") or "", "^pull grenade") ~= nil
				end
			end
			assert(first)
			for _, message in world.sent do
				thrown += if message.name == "GrenadeFly" then 1 else 0
			end
		end
		drifter.grenades = usual
		assert(thrown > 0 and thrown < 60 and acted, `{thrown} thrown, {acted}`)
	end,
	["who looks the other way, or into the dark, doesn't know of a gun"] = function()
		local world, player = raid(Vector3.new(0, 3, 0), Vector3.new(0, 0, -200))
		local Alarm = world.load("Ai/Alarm")
		local who, at = player.Character, player.Character.PrimaryPart.Position
		instances.move(who, CFrame.lookAt(at, at - Vector3.zAxis))
		local ahead, behind = at - Vector3.zAxis * 60, at + Vector3.zAxis * 60
		local now = world.now + 100
		world.workspace:SetAttribute("Dark", false)
		assert(Alarm.unaware(who, behind, true, now) and not Alarm.unaware(who, ahead, false, now), "by day")
		world.workspace:SetAttribute("Dark", true)
		assert(Alarm.unaware(who, ahead, false, now) and not Alarm.unaware(who, ahead, true, now), "at night")
		Alarm.mark(who, now)
		assert(not Alarm.unaware(who, behind, true, now + 5), "after a shot")
		assert(Alarm.unaware(who, behind, true, now + 30), "long after it")
		assert(
			not Alarm.unaware(enemies(world)[1] or instances.new("Model", "x"), behind, true, now),
			"enemies"
		)
	end,
	["who gives up puts the hands in the air for everyone to see"] = function()
		local drifter = harness.shared("Ai/Kinds").get("drifter")
		local usual = drifter.breaks
		drifter.breaks = 1
		-- Nobody goes home only because the others are dead.
		local characters, leaves = harness.shared("Ai/Characters").all, {}
		for id, character in characters do
			leaves[id], character.leaves = character.leaves, 0
		end
		harness.shared("Ai/Bosses").CUTTER = 0
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0), nil, 2)
		harness.shared("Ai/Bosses").CUTTER = 0.14
		world.pass(5)
		local health = world.load("Health")
		local model = enemies(world)[1]
		for i, other in enemies(world) do
			if i > 1 then
				health.damage(other, "head", { damage = 500, penetration = 60, armorDamage = 0, by = nil })
			end
		end
		local ahead = model.PrimaryPart.CFrame.LookVector
		instances.move(player.Character, CFrame.new(model.PrimaryPart.Position + ahead * 18))
		world.load("Characters").moved(player, model.PrimaryPart.Position + ahead * 18)
		-- It has to know who is there; from nowhere it just runs.
		for _ = 1, 30 do
			if model:GetAttribute("Doing") ~= "patrol" then
				break
			end
			world.pass(0.1)
		end
		for _, zone in { "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" } do
			health.damage(
				model,
				zone,
				{ damage = 59.5, penetration = 60, armorDamage = 0.4, by = player.Character }
			)
		end
		for _ = 1, 12 do
			if health.condition(model).health > 0.3 then
				health.damage(
					model,
					"rightLeg",
					{ damage = 8, penetration = 60, armorDamage = 0, by = player.Character }
				)
			end
		end
		assert(health.alive(model))
		world.pass(0.4)
		drifter.breaks = usual
		for id, character in characters do
			character.leaves = leaves[id]
		end
		local voice = tostring(model:GetAttribute("Voice"))
		assert(string.find(voice, "^surrender %d+$"), voice)
		assert(model:GetAttribute("Act") == "yield" and model:GetAttribute("HandsBusy") == "yield")
		health.damage(
			model,
			"leftArm",
			{ damage = 1, penetration = 60, armorDamage = 0, by = player.Character }
		)
		world.pass(1)
		assert(string.find(model:GetAttribute("Voice"), "^flee") and model:GetAttribute("Act") == nil)
	end,
	["whoever dies falls, whatever held them until then"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		local model = enemies(world)[1]
		model.PrimaryPart.Anchored = true
		wound(world, model, player.Character, 4)
		assert(not world.load("Health").alive(model), "should be dead")
		assert(not model.PrimaryPart.Anchored, "dead, and still held by the hips")
	end,
	["they patch themselves up"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		world.pass(5)
		local health = world.load("Health")
		local model = enemies(world)[1]
		for _, zone in { "stomach", "leftArm", "rightArm", "leftLeg", "rightLeg" } do
			health.damage(model, zone, { damage = 55, penetration = 60, armorDamage = 0.4, by = nil })
		end
		assert(health.alive(model), "that should not kill")
		local before = health.condition(model).health
		instances.move(player.Character, CFrame.new(-800, 3, 0))
		world.pass(20)
		assert(health.condition(model).health > before + 0.1, `{before} to {health.condition(model).health}`)
		-- The one bandage he had is used up: whoever searches him doesn't find it.
		local body: any, left = nil, 0
		local inventory = world.load("InventoryServer")
		local open = inventory.open
		inventory.open = function(item: any, ...: any)
			body = item
			return open(item, ...)
		end
		wound(world, model, player.Character, 4)
		assert(body and not health.alive(model))
		harness.shared("Inventory").walk(body, function(item: any)
			left += if item.id == "bandage" then 1 else 0
			return false
		end)
		assert(left == 0, `{left} bandages left`)
	end,
	["a crouched soldier sinks and gets up again, feet on the ground"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		local character = player.Character
		local root = character:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local knee = character:FindFirstChild("LeftLowerLeg"):FindFirstChild("LeftKnee")
		local up, straight = root.C0, knee.C0
		world.ask(player, "Stance", "crouch", 0)
		assert(up.Y - root.C0.Y > 1 and knee.C0 ~= straight)
		world.ask(player, "Stance", "stand", 0)
		assert(root.C0 == up and knee.C0 == straight)
	end,
	["lying down and leaning are seen by others, nonsense isn't"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		local character = player.Character
		local root = character:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local up = root.C0
		world.ask(player, "Stance", "stand", 1)
		assert(character:GetAttribute("Lean") == 1 and not character:GetAttribute("Crouched"))
		world.ask(player, "Stance", "stand", -0.375)
		assert(character:GetAttribute("Lean") == -0.375, "by degrees")
		world.ask(player, "Stance", "prone", 1)
		assert(character:GetAttribute("Prone") and character:GetAttribute("Crouched"))
		assert(character:GetAttribute("Lean") == 0 and root.C0.LookVector.Y < -0.99, "not lying down")
		for _, bad in { { "fly", 0 }, { "stand", 5 }, { "stand", 0 / 0 }, { true }, {} } :: { any } do
			world.ask(player, "Stance", bad[1], bad[2])
			assert(character:GetAttribute("Prone"))
		end
		world.ask(player, "Stance", "stand", 0)
		assert(root.C0 == up and not character:GetAttribute("Prone"))
	end,
	["others see how deep a crouch is and a step to the side"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		local character = player.Character
		local root = character:FindFirstChild("LowerTorso"):FindFirstChild("Root")
		local up = root.C0
		world.ask(player, "Stance", "crouch", 0, 1, 0)
		local low = root.C0.Y
		world.ask(player, "Stance", "crouch", 0, 0.25, 0)
		assert(root.C0.Y < up.Y and root.C0.Y > low and not character:GetAttribute("Crouched"))
		for _, bad in { { 0, 0 }, { 2, 0 }, { 0 / 0, 0 }, { "deep", 0 }, { 1, 3 }, { 1, "left" } } :: { any } do
			world.ask(player, "Stance", "crouch", 0, bad[1], bad[2])
			assert(character:GetAttribute("CrouchDepth") == 0.25)
		end
		world.ask(player, "Stance", "stand", 0, 1, 1)
		assert(root.C0.X - up.X > 1 and root.C0.Y == up.Y, "no step to the right")
		world.ask(player, "Stance", "stand", 0, 1, 0)
		assert(root.C0 == up)
	end,
	["looking up is checked before others see it"] = function()
		local world, player = raid(Vector3.new(-500, 3, 0), Vector3.new(250, 0, 0))
		for _, nonsense in { 0 / 0, 1e9, "up", {} } :: { any } do
			world.ask(player, "Look", nonsense)
			assert(player.Character:GetAttribute("Pitch") == nil)
		end
		world.ask(player, "Look", 40)
		assert(player.Character:GetAttribute("Pitch") == 40)
	end,
}
