--!strict
-- Injuries that stay after a raid: the rules, then a raid and the lobby after it.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Body = harness.shared("Health/Body")
local Injuries = harness.shared("Health/Injuries")
local Levels = harness.shared("Progress/Levels")
local Money = harness.shared("Economy/Money")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local RANGE = { build = function() end, hit = function() end }
local TUNNEL = Vector3.new(800, 5, 0)

local function marker(world: any, tag: string, at: any): any
	local part = instances.new("Part", tag, world.workspace)
	part.CFrame, part.Position, part.Size = at, at.Position, Vector3.new(20, 14, 20)
	part:AddTag(tag)
	return part
end

-- A raid with a player of this level, and what is saved of them.
local function raid(level: number, injuries: any?): (any, any, any)
	local world = Server.new()
	world.roll = 0
	for i = 1, 8 do
		marker(world, "PlayerSpawn", CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(0, 0, -700))
	end
	marker(world, "Extract", CFrame.new(TUNNEL)):SetAttribute("Id", "rail_tunnel")
	world.saved.player_1 = { injuries = injuries }
	world.boot({ Range = RANGE })
	local player = world.join(1)
	local saved = world.saved.player_1
	saved.progress.xp = Levels.start(level)
	world.pass(0.5)
	return world, player, saved
end

local function hurtIn(world: any, player: any): any
	return world.load("Health").body(player.Character)
end

local function getOut(world: any, player: any)
	player.Character:PivotTo(CFrame.new(TUNNEL))
	world.load("Characters").moved(player, TUNNEL)
	world.pass(12)
	assert(world.last(player, "RaidResult")[1].outcome == "extracted")
end

return {
	["only what is badly hurt stays, and never for a beginner"] = function()
		local body = Body.new()
		body.parts.stomach.hp = 70 -- of 75
		body.parts.leftLeg.hp, body.parts.rightArm.broken = 0, true
		body.parts.head.light = true
		local state = Injuries.after(body, 20, 100)
		assert(state.parts.stomach == nil and state.parts.head == nil)
		assert(state.parts.leftLeg.share == 0.3 and state.parts.leftLeg.broken == nil)
		assert(state.parts.rightArm.share == 1 and state.parts.rightArm.broken)
		assert(next(Injuries.after(body, Injuries.FREE, 100).parts) == nil)
		assert(next(Injuries.after(Body.new(), 20, 100).parts) == nil)
	end,
	["they heal with time, faster with a medical room, and the clock tells the truth"] = function()
		local body = Body.new()
		body.parts.leftLeg.hp, body.parts.leftLeg.broken = 35, true
		local state = Injuries.after(body, 20, 1000)
		for _, speed in { 1, 2 } do
			local left = Injuries.left(state, 1000, speed)
			assert(left > 0 and left <= 3600 / speed)
			assert(next(Injuries.now(state, 1000 + left - 5, speed).parts), "too early")
			assert(next(Injuries.now(state, 1000 + left + 1, speed).parts) == nil, "too late")
			assert(Injuries.left(state, 1000 + left + 1, speed) == 0)
		end
		local first, later = Injuries.price(state), Injuries.price(Injuries.now(state, 1600, 1))
		assert(first > later and later > 0, "waiting makes it cheaper")
		assert(Injuries.price(Injuries.new()) == 0)
		-- A clock that runs behind on another server.
		assert(Injuries.now(state, 900, 1).parts.leftLeg.share == state.parts.leftLeg.share)
	end,
	["hunger and thirst go home too, a meal is part of the treatment"] = function()
		local body = Body.new()
		body.water, body.energy = 30, 90
		local state = Injuries.after(body, 20, 1000)
		assert(Injuries.words(state)[1] == "Thirsty" and Injuries.price(state) > 0)
		assert(math.abs(Injuries.left(state, 1000, 1) - 450) < 1, "until it's no trouble any more")
		local later = Injuries.now(state, 1000 + 10 * 60, 1)
		assert(later.water == 70 and later.energy == nil)
		assert(#Injuries.words(later) == 0 and Injuries.price(later) == 0)
		assert(Injuries.body(later).water == 70 and Injuries.body(later).energy == 100)
		assert(Injuries.body({ at = 0, parts = {}, water = 5 }).water == 50)
		assert(Injuries.after(body, Injuries.FREE, 0).water == nil, "not for a beginner")
		assert(Injuries.after(nil, 20, 0).water == 70)
	end,
	["a lost stomach makes thirsty five times as fast"] = function()
		local fine, hit = Body.new(), Body.new()
		hit.parts.stomach.hp = 0
		for _, body in { fine, hit } do
			Body.tick(body, 60, { hunger = 1, thirst = 1 })
		end
		assert(math.abs((100 - hit.water) / (100 - fine.water) - 5) < 1e-6)
		assert(math.abs((100 - hit.energy) / (100 - fine.energy) - 5) < 1e-6)
	end,
	["nobody starts a raid half dead"] = function()
		local body =
			Injuries.body({ at = 0, parts = { thorax = { share = 0.3 }, leftLeg = { share = 0.3 } } })
		assert(not body.dead and body.parts.thorax.hp == Body.MAX.thorax * 0.6)
		assert(body.parts.leftLeg.hp == Body.MAX.leftLeg * 0.3 and not Body.bleeding(body))
	end,
	["what hurts in a raid is saved on the way out"] = function()
		local world, player, saved = raid(20)
		world
			.load("Health")
			.damage(player.Character, "leftArm", { damage = 30, penetration = 99, armorDamage = 0, bleed = 0 })
		local share = hurtIn(world, player).parts.leftArm.hp / Body.MAX.leftArm
		assert(share < 0.9)
		hurtIn(world, player).water = 50
		getOut(world, player)
		assert(saved.injuries.water < 50 and saved.injuries.water > 45)
		assert(math.abs(saved.injuries.parts.leftArm.share - share) < 0.01)
	end,
	["after dying everything hurts a bit, and not below level 6"] = function()
		for level, count in { [20] = 7, [3] = 0 } do
			local world, player, saved = raid(level)
			player.Character:FindFirstChildOfClass("Humanoid").Health = 0
			world.pass(0.2)
			local found = 0
			for _ in saved.injuries.parts do
				found += 1
			end
			assert(found == count, `level {level}: {found}`)
		end
	end,
	["somebody hurt starts hurt, and is told so"] = function()
		local world, player = raid(20, { at = 2e9, parts = { rightLeg = { share = 0.5, broken = true } } })
		local leg = hurtIn(world, player).parts.rightLeg
		assert(leg.broken and math.abs(leg.hp - Body.MAX.rightLeg / 2) < 0.1)
		assert(player.Character:GetAttribute("HurtNoSprint") == true)
		assert(world.last(player, "HealthState")[1].parts.rightLeg.broken)
	end,
	["the lobby treats them once, for the right price"] = function()
		local world = Server.new()
		local injuries = { at = 2e9, parts = { rightLeg = { share = 0.5, broken = true } } }
		world.saved.player_1 = { injuries = injuries }
		world.boot({}, "hideout")
		local player = world.join(1)
		world.pass(0.5)
		local saved = world.saved.player_1
		assert(world.last(player, "Injuries")[1].parts.rightLeg)
		local before, price = Money.has(saved.stash), Injuries.price(injuries)
		assert(price > 800)
		world.ask(player, "Injuries")
		assert(Money.has(saved.stash) == before - price and next(saved.injuries.parts) == nil)
		world.ask(player, "Injuries")
		assert(Money.has(saved.stash) == before - price)
		-- Or only one part, for its own price. The other goes on healing.
		world.pass(3)
		saved.injuries = { at = 2e9, parts = { rightLeg = { share = 0.5 }, head = { share = 0.4 } } }
		local leg, all = Injuries.price(saved.injuries, "rightLeg"), Injuries.price(saved.injuries)
		assert(leg + Injuries.price(saved.injuries, "head") == all and leg > 0)
		before = Money.has(saved.stash)
		world.ask(player, "Injuries", "tail")
		assert(Money.has(saved.stash) == before)
		world.ask(player, "Injuries", "rightLeg")
		assert(Money.has(saved.stash) == before - leg)
		assert(saved.injuries.parts.rightLeg == nil and saved.injuries.parts.head.share == 0.4)
		-- Without the money nothing happens.
		saved.injuries = injuries
		Money.take(saved.stash, Money.has(saved.stash))
		world.pass(2)
		world.ask(player, "Injuries")
		assert(next(saved.injuries.parts), "for free")
	end,
}
