--!strict
-- The whole raid server with fake players: real guns, gear, saves and health.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Inventory = harness.shared("Inventory")
local Items = harness.shared("Items")
local Vector3 = harness.Vector3

local HERE = Vector3.new(0, 3, 0)
local FMJ = { damage = 42, penetration = 32, armorDamage = 0.4 }
local FORWARD = Vector3.new(0, 0, 1)

local function start(): (any, any, any, any)
	local world = Server.new()
	world.roll = 0.99 -- no bleeding or broken bones unless a spec wants them
	world.boot({ Range = { build = function() end, hit = function() end } })
	local player = world.join(1, HERE)
	world.pass(0.3)
	local health, inventory = world.load("Health"), world.load("InventoryServer")
	assert(health.alive(player.Character) and inventory.person(player), "not in the raid")
	inventory.person(player).parts.armor = nil -- specs dress them themselves
	local deaths = {}
	health.onDeath(function(character, death)
		table.insert(deaths, { character = character, death = death })
	end)
	world.deaths = deaths
	return world, health, inventory, player
end

local function body(world: any, player: any): any
	return world.last(player, "HealthState")[1]
end

local function shoot(health: any, character: any, partName: string, shot: any?): boolean
	local part = character:FindFirstChild(partName)
	return health.hit(part, part.Position - Vector3.new(0, 0, part.Size.Z / 2), FORWARD, shot or FMJ)
end

-- Puts a new item on the player, throwing something out if there's no room.
local function carry(inventory: any, player: any, id: string): any
	local person = inventory.person(player)
	for _, grid in person.grids do
		table.clear(grid)
	end
	local item = Inventory.new(id, `test_{id}`)
	if item.count == nil and Items.get(id).size.h > 1 then
		-- Pockets are small, so it goes in place of the rig.
		person.parts.rig = item
	else
		assert(Inventory.stow(person, item) == nil, `no room for {id}`)
	end
	return item
end

return {
	["a body that stays up against a wall slides down it, then lies still"] = function()
		local world, health, _, victim = start()
		local body = victim.Character
		while health.alive(body) do
			shoot(health, body, "Head")
		end
		local chest = body:FindFirstChild("UpperTorso")
		world.pass(0.5)
		assert(chest.CustomPhysicalProperties == nil, "nobody slides while they fall")
		world.pass(0.7)
		assert(chest.CustomPhysicalProperties.Friction < 0.1, "stuck to the wall")
		world.pass(2)
		assert(chest.CustomPhysicalProperties == nil, "would slide for ever")
	end,
	["one player shoots another dead with real bullets and loot stays"] = function()
		local world, _, inventory, victim = start()
		local killer = world.join(2, Vector3.new(0, 3, 30))
		world.pass(0.3)
		local torso = victim.Character:FindFirstChild("UpperTorso")
		local corpse = victim.Character
		world.wall = function(from: any, move: any)
			if from.Z >= 0.5 and from.Z + move.Z < 0.5 and torso.Parent then
				return { Instance = torso, Position = Vector3.new(0, 3.2, 0.5) }
			end
			return nil
		end
		local uid = inventory.person(victim).uid
		for _ = 1, 3 do
			world.ask(killer, "GunFire", Vector3.new(0, 3, 29), Vector3.new(0, 0, -1))
			world.pass(0.2)
		end
		assert(#world.deaths == 1, `{#world.deaths} deaths`)
		local death = world.deaths[1].death
		assert(death.by == killer.Character and death.player == victim and death.zone == "thorax")
		assert(death.cause == "shot" and string.find(death.weapon, "AR%-556"))
		local told = world.last(victim, "HealthDied")
		local tale = told[4]
		assert(told[1] == "shot" and tale.name == "Player2" and tale.weapon == death.weapon)
		assert(tale.level == 1, "how far whoever shot them is")
		assert(tale.metres == 8 and string.find(tale.from, "south"), `{tale.metres} {tale.from}`)
		assert(tale.you.thorax >= 1 and next(tale.them) == nil and tale.others == 0)
		assert(inventory.person(victim) == nil and world.last(victim, "InventoryRoot")[1] == uid)
		-- A new life, while the body stays.
		world.pass(3)
		world.ask(victim, "RaidLeave")
		world.pass(1)
		assert(victim.Character ~= corpse and corpse.Parent.Name == "Bodies")
		assert(world.load("Health").alive(victim.Character))
		assert(body(world, victim).parts.thorax.hp == 90)
	end,
	["a shot reaches the right zone and the owner's screen"] = function()
		local world, health, _, player = start()
		assert(shoot(health, player.Character, "LeftUpperArm"))
		assert(body(world, player).parts.leftArm.hp == 13)
		assert(world.last(player, "HealthState")[2] == 42)
	end,
	["dying happens once"] = function()
		local world, health, _, player = start()
		local soldier = player.Character
		shoot(health, soldier, "Head")
		assert(#world.deaths == 1 and not health.alive(soldier) and player.humanoid.Health == 0)
		assert(not shoot(health, soldier, "Head"), "shot a dead body")
		world.pass(2)
		assert(#world.deaths == 1 and player.Character == nil)
	end,
	["resetting and quitting count as dying and leave a body"] = function()
		local world, _, inventory, player = start()
		player.humanoid.Health = 0
		assert(#world.deaths == 1 and world.deaths[1].death.cause == "other")
		assert(inventory.person(player) == nil)
		local quitter = world.join(2, HERE)
		world.pass(0.3)
		local soldier = quitter.Character
		world.quit(quitter)
		assert(#world.deaths == 2 and soldier.Parent.Name == "Bodies")
	end,
	["worn armor protects and wears out"] = function()
		local world, health, inventory, player = start()
		local person, real = inventory.person(player), Items.get
		Items.get = function(id)
			if id == "test_plate" then
				return { id = id, armor = { class = 6, durability = 80, zones = { "thorax" } } }
			end
			return real(id)
		end
		local plate: any = { uid = "p", id = "test_plate" }
		person.parts.armor = plate
		local ok, problem = pcall(shoot, health, player.Character, "UpperTorso")
		Items.get = real
		assert(ok, problem)
		assert(body(world, player).parts.thorax.hp > 80 and plate.durability < 80)
	end,
	["a hit on worn gear counts for the body behind it"] = function()
		local world, health, _, player = start()
		local pouch = instances.new("Part", "Pouch", instances.new("Model", "Vest", player.Character))
		assert(health.hit(pouch, Vector3.new(0.2, 3.2, -0.8), FORWARD, FMJ))
		assert(body(world, player).parts.thorax.hp == 48)
	end,
	["bleeding out gives the kill to whoever shot"] = function()
		local world, health, _, player = start()
		local killer = instances.character(world.workspace)
		world.roll = 0
		local shot = { damage = 42, penetration = 32, armorDamage = 0.4, by = killer, weapon = "Rifle" }
		shoot(health, player.Character, "UpperTorso", shot)
		assert(body(world, player).parts.thorax.heavy and #world.deaths == 0)
		world.pass(60)
		local death = world.deaths[1].death
		assert(death.cause == "bleeding" and death.by == killer and death.weapon == "Rifle")
	end,
	["a bandage takes its time, then stops the bleeding and is gone"] = function()
		local world, _, inventory, player = start()
		body(world, player).parts.leftArm.light = true
		carry(inventory, player, "bandage")
		world.ask(player, "HealthUse", "test_bandage")
		assert(player.Character:GetAttribute("HandsBusy") == "health")
		world.pass(2.5)
		assert(body(world, player).parts.leftArm.light)
		world.pass(1)
		assert(not body(world, player).parts.leftArm.light)
		assert(not Inventory.contains(inventory.person(player), "test_bandage"))
		assert(player.Character:GetAttribute("HandsBusy") == nil)
	end,
	["a surgery kit works straight from its special slot"] = function()
		local world, _, inventory, player = start()
		local person = inventory.person(player)
		local kit = Inventory.new("surgery_kit", "test_kit")
		assert(Inventory.put(person, kit, { holder = person.uid, slot = "special2" }) == nil)
		body(world, player).parts.leftArm.hp = 0
		world.ask(player, "HealthUse") -- the heal key finds it by itself
		world.pass(15)
		assert(body(world, player).parts.leftArm.hp > 0 and kit.uses == 2)
		assert(person.parts.special2 == kit)
		kit.uses = 1
		body(world, player).parts.leftArm.hp = 0
		world.ask(player, "HealthUse", "test_kit")
		world.pass(15)
		assert(body(world, player).parts.leftArm.hp > 0 and person.parts.special2 == nil, "used up")
	end,
	["no shooting with a bandage in hand"] = function()
		local world, _, inventory, player = start()
		body(world, player).parts.leftArm.light = true
		carry(inventory, player, "bandage")
		local guns, shots = world.load("GunServer"), 0
		guns.onShot(function()
			shots += 1
		end)
		world.pass(0.3) -- the gun comes up
		world.ask(player, "HealthUse")
		world.ask(player, "GunFire", HERE, Vector3.new(0, 0, -1))
		assert(shots == 0)
		world.ask(player, "HealthCancel")
		world.ask(player, "GunFire", HERE, Vector3.new(0, 0, -1))
		assert(shots == 1)
	end,
	["stopping early or throwing it away heals nothing"] = function()
		local world, _, inventory, player = start()
		body(world, player).parts.leftArm.light = true
		carry(inventory, player, "bandage")
		world.ask(player, "HealthUse")
		world.pass(1)
		world.ask(player, "HealthCancel")
		world.pass(4)
		assert(body(world, player).parts.leftArm.light)
		assert(Inventory.contains(inventory.person(player), "test_bandage"))
		world.ask(player, "HealthUse")
		Inventory.remove(inventory.person(player), "test_bandage")
		world.pass(4)
		assert(body(world, player).parts.leftArm.light)
	end,
	["a med kit keeps the rest of its points"] = function()
		local world, _, inventory, player = start()
		body(world, player).parts.stomach.hp = 45
		local kit = carry(inventory, player, "medkit_field")
		assert(kit.uses == 300)
		world.ask(player, "HealthUse")
		world.pass(5)
		assert(body(world, player).parts.stomach.hp == 75 and kit.uses == 270)
		assert(Inventory.contains(inventory.person(player), kit.uid))
	end,
	["food fills up and is gone"] = function()
		local world, _, inventory, player = start()
		body(world, player).water = 20
		carry(inventory, player, "energy_voltra")
		world.ask(player, "HealthUse", "test_energy_voltra")
		world.pass(4)
		assert(body(world, player).water > 49)
		assert(not Inventory.contains(inventory.person(player), "test_energy_voltra"))
	end,
	["nonsense from a client does nothing"] = function()
		local world, _, inventory, player = start()
		body(world, player).parts.leftArm.light = true
		carry(inventory, player, "bandage")
		for _, bad in { 5, {}, true, string.rep("x", 500), "someone else's item" } :: { any } do
			world.pass(1)
			world.ask(player, "HealthUse", bad)
		end
		world.pass(1)
		world.ask(player, "HealthUse", "test_bandage", "tail")
		assert(player.Character:GetAttribute("HandsBusy") == nil)
	end,
	["broken legs are written where movement reads them"] = function()
		local world, health, _, player = start()
		world.roll = 0
		shoot(health, player.Character, "LeftLowerLeg")
		local soldier = player.Character
		assert(soldier:GetAttribute("HurtSpeed") < 1 and soldier:GetAttribute("HurtNoSprint"))
		assert(math.abs(soldier:GetAttribute("Limp")) > 0.5 and soldier:GetAttribute("Wound"))
		assert(soldier:GetAttribute("HurtShake") > 1)
	end,
	["falling off a roof hurts the legs"] = function()
		local world, _, _, player = start()
		local root = player.humanoid.RootPart
		root.Position = Vector3.new(0, 30, 0)
		world.pass(1)
		local y, speed = 30, 0
		while y > 3 do
			speed += 196 / 30
			y = math.max(3, y - speed / 30)
			root.Position = Vector3.new(0, y, 0)
			world.pass(1 / 30)
		end
		world.pass(1)
		local parts = body(world, player).parts
		assert(parts.leftLeg.hp < 45 and parts.rightLeg.hp < 45 and parts.thorax.hp == 90)
	end,
	["enemies use the same system without a player"] = function()
		local world, health, _, player = start()
		local enemy = instances.character(world.workspace)
		health.add(enemy)
		local from: any = nil
		health.onHurt(function(character, by)
			from = if character == enemy then by else from
		end)
		local shot = { damage = 42, penetration = 32, armorDamage = 0.4, by = player.Character }
		world.roll = 0
		health.damage(enemy, "stomach", shot)
		assert(from == player.Character and health.condition(enemy).bleeding)
		health.patch(enemy, 0.05)
		local state = health.condition(enemy)
		assert(not state.bleeding and state.health > 0.94 and state.health < 1)
		health.damage(enemy, "head", shot)
		assert(#world.deaths == 1 and world.deaths[1].death.player == nil)
		assert(enemy.Parent.Name == "Bodies" and health.alive(player.Character))
	end,
}
