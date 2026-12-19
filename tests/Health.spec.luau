--!strict
local Health = require("../src/shared/Health")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function near(actual: number, expected: number)
	T.truthy(math.abs(actual - expected) < 1e-8, `expected {expected}, got {actual}`)
end

local function getPart(state: Health.HealthState, part: Types.BodyPart): Health.PartState
	return state.parts[part]
end

-- All three thresholds are 0.5. Check skipped rolls as well as extra ones.
local function hit(
	state: Health.HealthState,
	part: Types.BodyPart,
	damage: number,
	rolls: { number }
): Health.HitResult
	local index = 0
	local result = Health.applyHit(
		state,
		part,
		{
			damage = damage,
			heavyBleedChance = 0.5,
			lightBleedChance = 0.5,
			fractureChance = 0.5,
		},
		10,
		function()
			index += 1
			return assert(rolls[index], "unexpected effect roll")
		end
	)
	T.eq(index, #rolls, "effect rolls")
	return result
end

return {
	{
		name = "starts with seven healthy parts and 440 HP",
		run = function()
			local state = Health.new()
			T.truthy(table.isfrozen(Health.PARTS))
			T.eq(table.concat(Health.PARTS, ","), "head,thorax,stomach,leftArm,rightArm,leftLeg,rightLeg")
			local maxima = { 35, 85, 70, 60, 60, 65, 65 }
			for i, part: Types.BodyPart in Health.PARTS do
				local target = state.parts[part]
				T.eq(target.hp, maxima[i], part)
				T.eq(target.max, maxima[i], part)
				T.falsy(target.lightBleed or target.heavyBleed or target.fracture)
			end
			local hp, maximum = Health.total(state)
			T.eq(hp, 440)
			T.eq(maximum, 440)
			T.eq(state.energy, 100)
			T.eq(state.hydration, 100)
			T.eq(state.painUntil, 0)
			T.eq(state.painkillerUntil, 0)
			T.falsy(Health.isDead(state))
			T.falsy(Health.inPain(state, 0))
		end,
	},
	{
		name = "maps R6 and R15 hitboxes and ignores other names",
		run = function()
			local groups: { [string]: { string } } = {
				head = { "Head" },
				thorax = { "UpperTorso", "Torso", "HumanoidRootPart" },
				stomach = { "LowerTorso" },
				leftArm = { "LeftUpperArm", "LeftLowerArm", "LeftHand", "Left Arm" },
				rightArm = { "RightUpperArm", "RightLowerArm", "RightHand", "Right Arm" },
				leftLeg = { "LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "Left Leg" },
				rightLeg = { "RightUpperLeg", "RightLowerLeg", "RightFoot", "Right Leg" },
			}
			for part, names in groups do
				for _, name in names do
					T.eq(Health.partFromHitbox(name), part, name)
				end
			end
			T.eq(Health.partFromHitbox("Handle"), nil)
			T.eq(Health.partFromHitbox("head"), nil)
		end,
	},
	{
		name = "a lethal thorax hit kills once without spilling and freezes hits and ticks",
		run = function()
			local state = Health.new()
			local result = hit(state, "thorax", 100, { 1, 1 })
			T.truthy(result.died)
			T.truthy(Health.isDead(state))
			T.eq(table.concat(result.newEffects), "destroyed")
			T.eq(getPart(state, "thorax").hp, 0)
			local again = hit(state, "head", 40, {})
			T.falsy(again.died)
			T.eq(#again.newEffects, 0)
			T.falsy(Health.tick(state, 10, 20))
			T.eq(state.energy, 100)
			T.eq(state.hydration, 100)
			T.eq(Health.total(state), 355)
		end,
	},
	{
		name = "arm spills only overflow then spills the entire next hit without rolls",
		run = function()
			local state = Health.new()
			local first = hit(state, "leftArm", 80, { 1, 1, 1 })
			T.eq(table.concat(first.newEffects), "destroyed")
			T.eq(getPart(state, "leftArm").hp, 0)
			for _, name: Types.BodyPart in Health.PARTS do
				if name ~= "leftArm" then
					local target = state.parts[name]
					near(target.hp, target.max - 14 / 6)
				end
			end
			local second = hit(state, "leftArm", 30, {})
			T.eq(#second.newEffects, 0)
			near(getPart(state, "head").hp, 35 - 35 / 6)
			near(Health.total(state), 345)
		end,
	},
	{
		name = "spill can kill but shares never cascade",
		run = function()
			local state = Health.new()
			getPart(state, "head").hp = 1
			getPart(state, "rightArm").hp = 1
			T.truthy(hit(state, "stomach", 130, { 1, 1 }).died)
			T.eq(getPart(state, "head").hp, 0)
			T.eq(getPart(state, "rightArm").hp, 0)
			T.eq(getPart(state, "thorax").hp, 78)
			T.eq(getPart(state, "rightLeg").hp, 58)
		end,
	},
	{
		name = "rolls heavy before light and fracture and reports only new effects",
		run = function()
			local state = Health.new()
			local arm = getPart(state, "rightArm")
			local first = hit(state, "rightArm", 1, { 0.1, 0.2 })
			T.eq(table.concat(first.newEffects, ","), "heavyBleed,fracture")
			T.truthy(arm.heavyBleed and arm.fracture)
			T.falsy(arm.lightBleed)
			local second = hit(state, "rightArm", 1, { 0, 0, 0 })
			T.eq(table.concat(second.newEffects), "lightBleed")
			T.truthy(arm.lightBleed)
			T.eq(#hit(state, "rightArm", 1, { 0, 0, 0 }).newEffects, 0)
			local last = hit(state, "leftLeg", 65, { 0.5, 0.1, 0.9 })
			T.eq(table.concat(last.newEffects, ","), "lightBleed,destroyed")
		end,
	},
	{
		name = "zero damage skips pain and rolls, torso hits skip fractures",
		run = function()
			local state = Health.new()
			T.eq(#hit(state, "leftLeg", 0, {}).newEffects, 0)
			T.eq(state.painUntil, 0)
			hit(state, "thorax", 5, { 0.8, 0.1 })
			T.truthy(getPart(state, "thorax").lightBleed)
			T.falsy(getPart(state, "thorax").fracture)
			T.eq(state.painUntil, 25)
			T.truthy(Health.inPain(state, 24))
			T.falsy(Health.inPain(state, 25))
			state.painUntil = 50
			hit(state, "stomach", 1, { 0 })
			T.eq(state.painUntil, 50)
		end,
	},
	{
		name = "tick stacks both bleeds and drains energy and hydration",
		run = function()
			local state = Health.new()
			local leg = getPart(state, "rightLeg")
			leg.lightBleed = true
			leg.heavyBleed = true
			T.falsy(Health.tick(state, 10, 10))
			near(leg.hp, 49)
			near(state.energy, 99.5)
			near(state.hydration, 99.3)
			near(Health.total(state), 424)
		end,
	},
	{
		name = "bleeding on a destroyed limb spills and can kill on tick",
		run = function()
			local state = Health.new()
			local leg = getPart(state, "leftLeg")
			leg.hp = 0
			leg.heavyBleed = true
			getPart(state, "head").hp = 1
			T.truthy(Health.tick(state, 10, 10))
			near(getPart(state, "thorax").hp, 85 - 1.4)
			T.falsy(Health.tick(state, 10, 20))
		end,
	},
	{
		name = "starvation and dehydration split full damage over surviving parts",
		run = function()
			local state = Health.new()
			getPart(state, "leftLeg").hp = 0
			state.energy = 0
			state.hydration = 1
			Health.tick(state, 10, 10)
			near(getPart(state, "head").hp, 35 - 1.5 / 6)
			Health.tick(state, 10, 20)
			T.eq(state.energy, 0)
			T.eq(state.hydration, 0)
			near(Health.total(state), 375 - 1.5 - 4.5)
			Health.eat(state, 25, 150)
			T.eq(state.energy, 25)
			T.eq(state.hydration, 100)
			Health.eat(state, -50, -5)
			T.eq(state.energy, 0)
			T.eq(state.hydration, 95)
		end,
	},
	{
		name = "single-use treatments respect targets, part order and resources",
		run = function()
			local state = Health.new()
			local arm = getPart(state, "rightArm")
			local head = getPart(state, "head")
			arm.lightBleed = true
			head.lightBleed = true
			arm.heavyBleed = true
			arm.fracture = true
			T.eq(Health.bandage(state, "thorax"), 0)
			T.eq(Health.useMed(state, { kind = "bandage", resource = 1 }, 0, 0), 0)
			T.eq(Health.useMed(state, { kind = "bandage", resource = 1 }, 1, 0), 1)
			T.falsy(head.lightBleed)
			T.truthy(arm.lightBleed)
			T.eq(Health.bandage(state, "rightArm"), 1)
			T.eq(Health.bandage(state), 0)
			T.eq(Health.useMed(state, { kind = "tourniquet", resource = 1 }, 1, 0), 1)
			T.falsy(arm.heavyBleed)
			T.truthy(arm.fracture)
			T.eq(Health.useMed(state, { kind = "splint", resource = 1 }, 1, 0, "rightArm"), 1)
			T.falsy(arm.fracture)
		end,
	},
	{
		name = "medkit prioritizes the selected part then heals in order and skips destroyed parts",
		run = function()
			local state = Health.new()
			local head = getPart(state, "head")
			local chest = getPart(state, "thorax")
			local arm = getPart(state, "leftArm")
			local leg = getPart(state, "rightLeg")
			head.hp = 30
			chest.hp = 75
			arm.hp = 0
			leg.hp = 60
			T.eq(Health.useMed(state, { kind = "medkit", resource = 100 }, 12, 0, "rightLeg"), 12)
			T.eq(leg.hp, 65)
			T.eq(head.hp, 35)
			T.eq(chest.hp, 77)
			T.eq(Health.medkit(state, 100), 8)
			T.eq(arm.hp, 0)
			T.eq(Health.medkit(state, 10), 0)
		end,
	},
	{
		name = "medkit spends 15 extra on a healed part only when affordable",
		run = function()
			local state = Health.new()
			local arm = getPart(state, "leftArm")
			arm.hp = 55
			arm.lightBleed = true
			arm.heavyBleed = true
			T.eq(Health.medkit(state, 19), 5)
			T.truthy(arm.lightBleed)
			T.eq(Health.medkit(state, 20), 0)
			arm.hp = 55
			T.eq(Health.medkit(state, 20), 20)
			T.falsy(arm.lightBleed)
			T.truthy(arm.heavyBleed)
		end,
	},
	{
		name = "surgery restores one HP, reduces max and clears injuries only on destroyed nonvitals",
		run = function()
			local state = Health.new()
			T.eq(Health.surgery(state, "leftLeg"), 0)
			getPart(state, "head").hp = 0
			getPart(state, "thorax").hp = 0
			T.eq(Health.surgery(state, "head"), 0)
			T.eq(Health.surgery(state, "thorax"), 0)
			local leg = getPart(state, "leftLeg")
			leg.hp = 0
			leg.fracture = true
			leg.heavyBleed = true
			leg.lightBleed = true
			T.eq(Health.useMed(state, { kind = "surgery", resource = 2 }, 1, 0), 1)
			T.eq(leg.hp, 1)
			T.eq(leg.max, 45)
			T.falsy(leg.fracture or leg.heavyBleed or leg.lightBleed)
			leg.hp = 0
			leg.max = 1
			T.eq(Health.surgery(state, "leftLeg"), 1)
			T.eq(leg.max, 1)
		end,
	},
	{
		name = "painkillers mask pain without removing arm penalties",
		run = function()
			local state = Health.new()
			T.eq(Health.swayMultiplier(state, 0), 1)
			getPart(state, "leftArm").fracture = true
			T.truthy(Health.inPain(state, 10))
			local right = getPart(state, "rightArm")
			right.hp = 0
			right.fracture = true
			near(Health.swayMultiplier(state, 10), 1.35 * 1.6 * 1.25)
			T.eq(Health.useMed(state, { kind = "painkiller", resource = 1 }, 1, 10), 1)
			T.falsy(Health.inPain(state, 249))
			near(Health.swayMultiplier(state, 249), 1.35 * 1.6)
			T.truthy(Health.inPain(state, 250))
			Health.useMed(state, { kind = "painkiller", resource = 1, duration = 20 }, 1, 250)
			T.eq(state.painkillerUntil, 270)
		end,
	},
	{
		name = "leg damage and dehydration stack while exhaustion only prevents sprint",
		run = function()
			local state = Health.new()
			T.truthy(Health.canSprint(state))
			state.energy = 0
			T.falsy(Health.canSprint(state))
			T.eq(Health.moveSpeedMultiplier(state, 0), 1)
			state.energy = 100
			state.hydration = 0
			T.falsy(Health.canSprint(state))
			near(Health.moveSpeedMultiplier(state, 0), 0.9)
			state.hydration = 100
			getPart(state, "leftLeg").fracture = true
			T.falsy(Health.canSprint(state))
			near(Health.moveSpeedMultiplier(state, 0), 0.8)
			getPart(state, "rightLeg").hp = 0
			state.hydration = 0
			near(Health.moveSpeedMultiplier(state, 0), 0.8 * 0.7 * 0.9)
			getPart(state, "leftLeg").hp = 0
			near(Health.moveSpeedMultiplier(state, 0), 0.7 * 0.7 * 0.9)
			Health.splint(state)
			state.hydration = 100
			T.falsy(Health.canSprint(state))
			T.truthy(Health.inPain(state, 0))
		end,
	},
	{
		name = "snapshots round copied HP and expose current pain flags",
		run = function()
			local state = Health.new()
			hit(state, "head", 1.26, { 0 })
			Health.painkiller(state, 10, 5)
			local snapshot = Health.snapshot(state, 14)
			local part: Types.BodyPart = "head"
			local head = snapshot.parts[part]
			T.eq(head.hp, 33.7)
			T.eq(head.max, 35)
			T.truthy(head.heavyBleed)
			T.falsy(snapshot.dead or snapshot.pain)
			T.truthy(snapshot.painkiller)
			T.truthy(Health.snapshot(state, 15).pain)
			head.hp = 0
			near(getPart(state, "head").hp, 33.74)
		end,
	},
}
