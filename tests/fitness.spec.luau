--!strict
-- Stamina, carrying weight and skills: the rules, then on a real server.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Movement = harness.shared("Movement")
local Skills = harness.shared("Progress/Skills")
local Stamina = harness.shared("Stamina")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local function doing(more: { [string]: any }?): any
	local all: any = { sprinting = false, jumped = false, aiming = false, load = 0, legs = 1, slow = false }
	for key, value in more or {} do
		all[key] = value
	end
	return all
end

-- Seconds of sprinting until there's no breath left.
local function sprintTime(more: { [string]: any }?): number
	local s, time = Stamina.new(), 0
	local what = doing(more)
	what.sprinting = true
	while Stamina.canSprint(s) do
		Stamina.step(s, 0.05, what)
		time += 0.05
		assert(time < 200)
	end
	return time
end

local function raid(): (any, any, any)
	local world = Server.new()
	local part = instances.new("Part", "PlayerSpawn", world.workspace)
	part.CFrame, part.Position = CFrame.new(0, 0, 0), Vector3.new(0, 0, 0)
	part:AddTag("PlayerSpawn")
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player = world.join(1)
	world.pass(0.6)
	return world, player, world.saved.player_1.progress.skills
end

-- Moves a player along at this speed, as their own client would.
local function walk(world: any, player: any, speed: number, seconds: number)
	for _ = 1, seconds * 10 do
		local at = player.humanoid.RootPart.Position + Vector3.new(speed / 10, 0, 0)
		player.Character:PivotTo(CFrame.new(at))
		world.pass(0.1)
	end
end

local function level(skills: any, id: string, to: number)
	skills[id] = { points = Skills.start(to), day = 1e6 }
end

return {
	["sprinting takes breath, more with a load, less with the skill"] = function()
		local plain = sprintTime()
		harness.near(plain, 20, 1)
		assert(sprintTime({ load = 1 }) < plain * 0.65)
		assert(sprintTime({ legs = 1.4 }) > plain * 1.3)
	end,
	["out of breath means a pause, not one more step"] = function()
		local s = Stamina.new()
		Stamina.step(s, 100, doing({ sprinting = true }))
		assert(not Stamina.canSprint(s) and not Stamina.canJump(s))
		local time = 0
		while not Stamina.canSprint(s) do
			Stamina.step(s, 0.05, doing())
			time += 0.05
		end
		assert(time > 2.5 and time < 7, `{time}`)
		local hungry = Stamina.new()
		Stamina.step(hungry, 100, doing({ sprinting = true }))
		for _ = 1, time / 0.05 do
			Stamina.step(hungry, 0.05, doing({ slow = true }))
		end
		assert(not Stamina.canSprint(hungry))
	end,
	["too much on the back makes walking and getting up cost breath"] = function()
		local function after(seconds: number, more: { [string]: any }): number
			local s = Stamina.new()
			for _ = 1, seconds / 0.05 do
				Stamina.step(s, 0.05, doing(more))
			end
			return s.legs
		end
		assert(after(60, { load = 0.7, walking = 1 }) == 100, "a good load is fine")
		local full = after(30, { load = 1, walking = 1 })
		assert(full > 20 and full < 60, `{full}`)
		assert(after(30, { load = 0.85, walking = 1 }) > full)
		assert(after(30, { load = 1, walking = 0 }) == 100 and after(30, { load = 1, walking = 0.4 }) == 100)
		assert(after(0.05, { load = 0.5, rose = 1 }) == 100 and after(0.05, { load = 1, rose = 1 }) < 90)
		harness.near(100 - after(0.05, { climbed = 10 }), 10, 1e-6)
		harness.near(100 - after(0.05, { climbed = 10, load = 1 }), 18, 1e-6)
	end,
	["arms get tired from aiming and then shake"] = function()
		local s = Stamina.new()
		assert(Stamina.shake(s) == 0)
		Stamina.step(s, 10, doing({ aiming = true }))
		assert(Stamina.shake(s) == 0, "too soon")
		Stamina.step(s, 20, doing({ aiming = true }))
		assert(Stamina.shake(s) > 1)
		Stamina.step(s, 5, doing())
		assert(Stamina.shake(s) == 0)
	end,
	["a heavy load slows down and at some point stops sprinting"] = function()
		local light = Stamina.load(12, 1)
		assert(light.speed == 1 and light.share == 0 and light.sprint)
		local heavy = Stamina.load(45, 1)
		assert(heavy.speed < 0.9 and heavy.sprint)
		assert(Stamina.load(45, 1.3).speed > heavy.speed)
		assert(not Stamina.load(60, 1).sprint and Stamina.load(60, 1).speed == Stamina.load(90, 1).speed)
	end,
	["skills go up slower and slower and stop at the top"] = function()
		for n = 0, Skills.MAX - 1 do
			assert(Skills.levelOf(Skills.start(n)) == n and Skills.start(n + 1) > Skills.start(n))
		end
		assert(Skills.levelOf(1e9) == Skills.MAX)
		local saved = {}
		Skills.train(saved, "medic", 1e9, 0, 5)
		assert(saved.medic.points == Skills.start(Skills.MAX))
		for _, def in Skills.list do
			assert(Skills.effect({}, def.id) == 1)
			local best = { [def.id] = { points = 1e9, day = 0 } }
			harness.near(Skills.effect(best, def.id), def.best, 1e-6)
		end
	end,
	["one long raid of training slows down"] = function()
		local saved = {}
		local given = Skills.train(saved, "recoil", Skills.FRESH, 0, 5)
		assert(saved.recoil.points == Skills.FRESH)
		given = Skills.train(saved, "recoil", 100, given, 5)
		harness.near(saved.recoil.points, Skills.FRESH + 100 * Skills.TIRED, 1e-6)
		assert(given == Skills.FRESH + 100)
	end,
	["skills get rusty, but only so far"] = function()
		local saved = { hands = { points = Skills.start(12), day = 100 } }
		Skills.rust(saved, 103)
		assert(saved.hands.points == Skills.start(12), "rusty after three days")
		Skills.rust(saved, 105)
		local two = saved.hands.points
		assert(two == Skills.start(12) - 40)
		Skills.rust(saved, 105)
		assert(saved.hands.points == two, "paid twice for the same days")
		Skills.rust(saved, 900)
		assert(saved.hands.points == Skills.start(10))
	end,
	["running trains Endurance, walking doesn't"] = function()
		local world, player, skills = raid()
		walk(world, player, Movement.WALK, 5)
		assert(skills.endurance == nil)
		walk(world, player, Movement.SPRINT, 10)
		harness.near(skills.endurance.points, 180 / 40, 1.5)
	end,
	["a sprint without end is stopped by the server"] = function()
		local world, player = raid()
		walk(world, player, Movement.SPRINT, 30)
		assert(not player.Character:GetAttribute("LoadNoSprint"), "stopped an honest player")
		walk(world, player, Movement.SPRINT, 25)
		local at = player.humanoid.RootPart.Position
		walk(world, player, Movement.SPRINT, 10)
		assert((player.humanoid.RootPart.Position - at).Magnitude < 170)
		walk(world, player, 0, 8)
		assert(not player.Character:GetAttribute("LoadNoSprint"))
	end,
	["a heavy bag slows a player and trains Strength"] = function()
		local world, player, skills = raid()
		local character = player.Character
		assert(character:GetAttribute("LoadSpeed") > 0.95)
		local person = world.load("InventoryServer").person(player)
		local bag = Inventory.new("@crate", "bag")
		for i = 1, 8 do
			-- More than fits, only for the weight.
			local bar = Inventory.new("melee_ram30", `bar{i}`)
			table.insert(bag.grids[1], { x = 0, y = 0, turned = false, item = bar })
		end
		person.parts.backpack = bag
		world.pass(1)
		local slow = character:GetAttribute("LoadSpeed")
		assert(slow < 1 and Movement.hurt(character).speed == slow)
		level(skills, "strength", 50)
		world.pass(1)
		assert(character:GetAttribute("LoadSpeed") > slow)
		skills.strength = nil
		walk(world, player, 8, 10)
		assert(skills.strength.points > 0 and skills.endurance == nil)
	end,
	["treating wounds and loading by hand get faster with their skills"] = function()
		local world, player, skills = raid()
		local health = world.load("Health")
		local inventory = world.load("InventoryServer")
		local person = inventory.person(player)
		local function treat(): number
			health.damage(player.Character, "leftArm", { damage = 20, penetration = 90, armorDamage = 0 })
			table.clear(person.grids[1])
			table.insert(
				person.grids[1],
				{ x = 0, y = 0, turned = false, item = Inventory.new("medkit_pocket", "kit") }
			)
			world.pass(1)
			world.ask(player, "HealthUse", "kit")
			return world.last(player, "HealthUse")[2]
		end
		local slow = treat()
		world.pass(slow + 0.5)
		assert(skills.medic.points > 0)
		level(skills, "medic", 49)
		skills.medic.points = Skills.start(50) - 1
		world.load("Fitness").train(player, "medic", 5) -- a new level counts at once
		assert(string.find(world.last(player, "ProgressNews")[1], "Medic"))
		local fast = treat()
		harness.near(fast / slow, 0.7, 0.01)
	end,
	["hits with a gun train Recoil Control, your own wounds don't"] = function()
		local world, player, skills = raid()
		local enemy = instances.character(world.workspace)
		local health = world.load("Health")
		health.add(enemy)
		local shot = { damage = 5, penetration = 90, armorDamage = 0, by = player.Character }
		health.damage(player.Character, "leftArm", shot)
		assert(skills.recoil == nil)
		health.damage(enemy, "leftArm", shot)
		assert(skills.recoil.points > 0)
	end,
}
