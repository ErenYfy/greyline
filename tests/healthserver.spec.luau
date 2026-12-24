--!strict
-- The whole health system on a simulated server.
local harness = require("./harness")
local server = require("./healthworld")
local Vector3 = harness.Vector3

local FMJ = { damage = 42, penetration = 32, armorDamage = 0.4 }
local FORWARD = Vector3.new(0, 0, 1)

type Setup = {
	world: server.World,
	health: any,
	player: any,
	soldier: any,
	bullet: any, -- the listener GunServer would call
	items: { any },
	spent: { any },
	deaths: { any },
	roll: (value: number) -> (),
}

local function setup(): Setup
	local spawned: any, bullet: any = nil, nil
	local chance = 1
	local world = server.world({
		roll = function()
			return chance
		end,
		Characters = {
			onSpawn = function(listener)
				spawned = listener
			end,
		},
		GunServer = {
			onHit = function(listener)
				bullet = listener
			end,
			lower = function() end,
		},
	})
	local health = world.require("Health")
	health.start()
	local soldier = server.character(world.workspace)
	local player = { Character = soldier, Name = "Tester" }
	spawned(player, soldier)
	local items, spent, deaths = {}, {}, {}
	health.setPockets({
		list = function()
			return items
		end,
		spent = function(_, item, empty)
			table.insert(spent, { item = item, empty = empty })
			if empty then
				table.remove(items, table.find(items, item) :: number)
			end
		end,
	})
	health.onDeath(function(character, death)
		table.insert(deaths, { character = character, death = death })
	end)
	return {
		world = world,
		health = health,
		player = player,
		soldier = soldier,
		bullet = bullet,
		items = items,
		spent = spent,
		deaths = deaths,
		roll = function(value)
			chance = value
		end,
	}
end

local function shoot(s: Setup, partName: string, shot: any?, offset: any?): boolean
	local part = s.soldier:FindFirstChild(partName)
	local at = part.Position + (offset or Vector3.new(0, 0, -part.Size.Z / 2))
	return s.health.hit(part, at, FORWARD, shot or FMJ)
end

local function body(s: Setup): any
	local sent = s.world.sent("HealthState")
	return sent[#sent][2]
end

return {
	["a shot reaches the right zone and the owner's screen"] = function()
		local s = setup()
		assert(shoot(s, "LeftUpperArm"))
		assert(body(s).parts.leftArm.hp == 13 and body(s).parts.thorax.hp == 90)
		local sent = s.world.sent("HealthState")
		assert(sent[#sent][1] == s.player and sent[#sent][3] == 42)
	end,
	["a bullet from a gun does its ammo's damage"] = function()
		local s = setup()
		local torso = s.soldier:FindFirstChild("UpperTorso")
		local shooter = server.character(s.world.workspace)
		local hit = {
			shooter = { Character = shooter },
			gun = harness.shared("Guns").get("ar556_sentry"),
			result = { Instance = torso, Position = Vector3.new(0, 3.2, -0.5) },
			direction = FORWARD,
			speed = 3140,
			ammo = harness.shared("Items").get("ammo_556_fmj"),
		}
		s.bullet(hit)
		assert(body(s).parts.thorax.hp == 48, body(s).parts.thorax.hp)
		s.bullet(hit)
		s.bullet(hit)
		local death = s.deaths[1].death
		assert(death.by == shooter and death.cause == "shot" and death.zone == "thorax")
		assert(death.player == s.player and string.find(death.weapon, "AR%-556"))
	end,
	["dying drops the body once and leaves it in the world"] = function()
		local s = setup()
		shoot(s, "Head")
		assert(#s.deaths == 1 and not s.health.alive(s.soldier))
		assert(s.soldier:FindFirstChildOfClass("Humanoid").Health == 0)
		assert(not shoot(s, "Head"), "shot a dead body")
		s.world.pass(2)
		assert(s.player.Character == nil and s.soldier.Parent.Name == "Bodies")
		assert(#s.deaths == 1 and #s.world.sent("HealthDied") == 1)
	end,
	["resetting counts as dying"] = function()
		local s = setup()
		s.soldier:FindFirstChildOfClass("Humanoid").Health = 0
		assert(#s.deaths == 1 and s.deaths[1].death.cause == "other")
	end,
	["armor protects and wears out on the real item"] = function()
		local s = setup()
		local defs = harness.shared("Items")
		local plate = { uid = "p", id = "test_plate" }
		local real = defs.get
		defs.get = function(id)
			if id == "test_plate" then
				return { id = id, armor = { class = 6, durability = 80, zones = { "thorax" } } }
			end
			return real(id)
		end
		s.health.setArmor(s.soldier, { plate })
		defs.get = real
		shoot(s, "UpperTorso")
		assert(body(s).parts.thorax.hp > 80 and (plate :: any).durability < 80)
	end,
	["a hit on worn gear counts for the body behind it"] = function()
		local s = setup()
		local pouch = server.instance("Part", "Pouch", server.instance("Model", "Vest", s.soldier))
		assert(s.health.hit(pouch, Vector3.new(0.2, 3.2, -0.8), FORWARD, FMJ))
		assert(body(s).parts.thorax.hp == 48)
	end,
	["bleeding out gives the kill to whoever shot"] = function()
		local s = setup()
		local killer = server.character(s.world.workspace)
		s.roll(0)
		local shot = { damage = 42, penetration = 32, armorDamage = 0.4, by = killer, weapon = "Rifle" }
		shoot(s, "UpperTorso", shot)
		assert(body(s).parts.thorax.heavy and #s.deaths == 0)
		s.world.pass(60)
		local death = s.deaths[1].death
		assert(death.cause == "bleeding" and death.by == killer and death.weapon == "Rifle")
	end,
	["a bandage takes its time, then stops the bleeding and is gone"] = function()
		local s = setup()
		body(s).parts.leftArm.light = true
		table.insert(s.items, { uid = "b1", id = "bandage" })
		s.world.ask("HealthUse", s.player, "b1")
		assert(s.soldier:GetAttribute("HandsBusy") == true)
		s.world.pass(2.5)
		assert(body(s).parts.leftArm.light)
		s.world.pass(1)
		assert(not body(s).parts.leftArm.light and #s.items == 0 and s.spent[1].empty)
		assert(s.soldier:GetAttribute("HandsBusy") == nil)
	end,
	["stopping early uses nothing up"] = function()
		local s = setup()
		body(s).parts.leftArm.light = true
		table.insert(s.items, { uid = "b1", id = "bandage" })
		s.world.ask("HealthUse", s.player)
		s.world.pass(1)
		s.world.ask("HealthCancel", s.player)
		s.world.pass(5)
		assert(body(s).parts.leftArm.light and #s.items == 1 and #s.spent == 0)
	end,
	["throwing the item away while using it doesn't heal"] = function()
		local s = setup()
		body(s).parts.leftArm.light = true
		table.insert(s.items, { uid = "b1", id = "bandage" })
		s.world.ask("HealthUse", s.player, "b1")
		table.clear(s.items)
		s.world.pass(5)
		assert(body(s).parts.leftArm.light)
	end,
	["a med kit keeps its points, food fills up"] = function()
		local s = setup()
		body(s).parts.stomach.hp = 45
		body(s).water = 20
		local med: any = { uid = "k", id = "medkit_field" }
		table.insert(s.items, med)
		table.insert(s.items, { uid = "w", id = "water_bottle" })
		s.world.ask("HealthUse", s.player)
		s.world.pass(5)
		assert(body(s).parts.stomach.hp == 75 and med.uses == 270 and #s.items == 2)
		s.world.ask("HealthUse", s.player, "w")
		s.world.pass(5)
		assert(body(s).water > 78 and #s.items == 1)
	end,
	["nonsense from a client does nothing"] = function()
		local s = setup()
		body(s).parts.leftArm.light = true
		table.insert(s.items, { uid = "b1", id = "bandage" })
		for _, bad in { 5, {}, true, string.rep("x", 500), "someone else's item" } :: { any } do
			s.world.pass(1)
			s.world.ask("HealthUse", s.player, bad)
		end
		s.world.pass(1)
		s.world.ask("HealthUse", s.player, "b1", "tail")
		assert(s.soldier:GetAttribute("HandsBusy") == nil)
	end,
	["broken legs are written where movement reads them"] = function()
		local s = setup()
		s.roll(0)
		shoot(s, "LeftLowerLeg")
		assert(s.soldier:GetAttribute("HurtSpeed") < 1 and s.soldier:GetAttribute("HurtNoSprint"))
		assert(s.soldier:GetAttribute("HurtShake") > 1)
	end,
	["falling off a roof hurts the legs"] = function()
		local s = setup()
		local root = s.soldier:FindFirstChild("HumanoidRootPart")
		root.Position = Vector3.new(0, 40, 0)
		s.world.pass(1)
		local y, speed = 40, 0
		while y > 3 do
			speed += 196 / 30
			y = math.max(3, y - speed / 30)
			root.Position = Vector3.new(0, y, 0)
			s.world.pass(1 / 30)
		end
		s.world.pass(1)
		local legs = body(s).parts
		assert(legs.leftLeg.hp < 40 and legs.rightLeg.hp < 40 and legs.thorax.hp == 90)
	end,
	["enemies use the same system without a player"] = function()
		local s = setup()
		local enemy = server.character(s.world.workspace)
		s.health.add(enemy)
		local from: any = nil
		s.health.onHurt(function(character, by)
			from = if character == enemy then by else from
		end)
		local shot = { damage = 42, penetration = 32, armorDamage = 0.4, by = s.soldier }
		s.health.damage(enemy, "stomach", shot)
		assert(from == s.soldier and s.health.condition(enemy).share < 1)
		s.health.damage(enemy, "head", shot)
		assert(#s.deaths == 1 and s.deaths[1].death.player == nil and s.health.alive(s.soldier))
		s.world.pass(1)
		assert(enemy.Parent.Name == "Bodies")
	end,
	["leaving forgets everything"] = function()
		local s = setup()
		s.soldier:Destroy()
		assert(not s.health.alive(s.soldier))
		s.world.pass(2)
		assert(#s.deaths == 0)
	end,
}
