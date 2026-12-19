--!strict
local Ammo = require("../src/shared/Ammo")
local Ballistics = require("../src/shared/Ballistics")
local Health = require("../src/shared/Health")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local hp = assert(Ammo.get("ammo_9mm_hp"))
local fmj = assert(Ammo.get("ammo_556_fmj"))
local ap = assert(Ammo.get("ammo_556_ap"))

local function near(actual: number, expected: number)
	T.truthy(math.abs(actual - expected) < 1e-8, `expected {expected}, got {actual}`)
end

local function armor(class: number, zone: Types.BodyPart, ricochet: number?): Ballistics.ArmorState
	return {
		def = { class = class, durability = 100, zones = { zone }, ricochet = ricochet },
		durability = 100,
	}
end

local function resolve(
	ammo: Ammo.AmmoStats,
	part: Types.BodyPart,
	piece: Ballistics.ArmorState?,
	rolls: { number }
): Ballistics.HitOutcome
	local index = 0
	local outcome = Ballistics.resolve(ammo, part, piece, function()
		index += 1
		return assert(rolls[index], "unexpected armor roll")
	end)
	T.eq(index, #rolls, "armor rolls")
	return outcome
end

local function noEffects(outcome: Ballistics.HitOutcome)
	T.eq(outcome.lightBleedChance, 0)
	T.eq(outcome.heavyBleedChance, 0)
	T.eq(outcome.fractureChance, 0)
end

return {
	{
		name = "unarmored hits deal full damage and convert to health hit info",
		run = function()
			local outcome = resolve(hp, "leftArm", nil, {})
			T.truthy(outcome.penetrated)
			T.falsy(outcome.ricochet)
			T.eq(outcome.bodyDamage, 44)
			T.eq(outcome.armorLoss, 0)
			near(outcome.lightBleedChance, 44 / 110 * 1.5)
			near(outcome.heavyBleedChance, 44 / 380 * 1.5)
			near(outcome.fractureChance, 44 / 240 * 0.6)
			local hit = Ballistics.toHitInfo(outcome)
			T.eq(hit.damage, outcome.bodyDamage)
			T.eq(hit.lightBleedChance, outcome.lightBleedChance)
			T.eq(hit.heavyBleedChance, outcome.heavyBleedChance)
			T.eq(hit.fractureChance, outcome.fractureChance)
		end,
	},
	{
		name = "resolved hits feed damage and individual effect chances into health",
		run = function()
			local state = Health.new()
			local outcome = resolve(hp, "rightLeg", nil, {})
			-- 0.3 beats the light bleed threshold alone.
			local result = Health.applyHit(state, "rightLeg", Ballistics.toHitInfo(outcome), 0, function()
				return 0.3
			end)
			T.eq(table.concat(result.newEffects, ","), "lightBleed")
			T.eq(Health.total(state), 396)
			local headshot = resolve(fmj, "head", nil, {})
			local lethal = Health.applyHit(state, "head", Ballistics.toHitInfo(headshot), 1, function()
				return 1
			end)
			T.truthy(lethal.died)
			T.eq(table.concat(lethal.newEffects), "destroyed")
		end,
	},
	{
		name = "uncovered zones and depleted armor skip both armor rolls",
		run = function()
			local helmet = armor(5, "head", 1)
			local uncovered = resolve(hp, "thorax", helmet, {})
			T.truthy(uncovered.penetrated)
			T.eq(uncovered.bodyDamage, hp.damage)
			T.eq(uncovered.armorLoss, 0)
			helmet.durability = 0
			local depleted = resolve(hp, "head", helmet, {})
			T.truthy(depleted.penetrated)
			T.eq(depleted.bodyDamage, hp.damage)
			T.eq(depleted.armorLoss, 0)
			T.truthy(depleted.lightBleedChance > 0)
		end,
	},
	{
		name = "high penetration defeats class 2 and effects use reduced body damage",
		run = function()
			local vest = armor(2, "thorax")
			table.insert(vest.def.zones, "leftArm")
			local outcome = resolve(ap, "leftArm", vest, { 0.9 })
			T.truthy(outcome.penetrated)
			T.falsy(outcome.ricochet)
			local damage = 38 * (1 - 0.25 * 20 / 60)
			near(outcome.bodyDamage, damage)
			T.eq(outcome.armorLoss, 8)
			T.eq(vest.durability, 100)
			near(outcome.lightBleedChance, damage / 110 * 0.7)
			near(outcome.heavyBleedChance, damage / 380 * 0.7)
			near(outcome.fractureChance, damage / 240 * 1.1)
		end,
	},
	{
		name = "class 5 blocks low penetration with blunt damage and no wounds",
		run = function()
			local outcome = resolve(hp, "rightArm", armor(5, "rightArm"), { 0.1 })
			T.falsy(outcome.penetrated or outcome.ricochet)
			near(outcome.bodyDamage, 44 * 0.11)
			near(outcome.armorLoss, 2 * 0.85)
			noEffects(outcome)
		end,
	},
	{
		name = "wear lowers protection and excess durability is capped",
		run = function()
			local vest = armor(4, "thorax")
			-- 34 penetration vs 40 protection gives 20%, vs 28 gives 80%.
			T.falsy(resolve(fmj, "thorax", vest, { 0.5 }).penetrated)
			vest.durability = 50
			local worn = resolve(fmj, "thorax", vest, { 0.5 })
			T.truthy(worn.penetrated)
			near(worn.bodyDamage, 44 * (1 - 0.25 * 28 / 60))
			T.falsy(resolve(fmj, "thorax", vest, { 0.81 }).penetrated)
			vest.durability = 150
			local overfull = resolve(fmj, "thorax", vest, { 0.19 })
			T.truthy(overfull.penetrated)
			near(overfull.bodyDamage, 44 * (1 - 0.25 * 40 / 60))
		end,
	},
	{
		name = "helmet checks ricochet first and skips penetration on success",
		run = function()
			local helmet = armor(4, "head", 0.5)
			-- 8 penetration reduces the ricochet threshold to 0.45.
			local glance = resolve(hp, "head", helmet, { 0.44 })
			T.truthy(glance.ricochet)
			T.falsy(glance.penetrated)
			T.eq(glance.bodyDamage, 0)
			T.eq(glance.armorLoss, 1)
			noEffects(glance)
			local through = resolve(hp, "head", helmet, { 0.46, 0.01 })
			T.falsy(through.ricochet)
			T.truthy(through.penetrated)
			helmet.def.ricochet = 0
			T.falsy(resolve(hp, "head", helmet, { 0, 0.9 }).ricochet)
		end,
	},
	{
		name = "penetration chances stay between 3 and 97 percent",
		run = function()
			local weak = armor(2, "thorax")
			local strong = armor(5, "thorax")
			T.truthy(resolve(hp, "thorax", strong, { 0.029 }).penetrated)
			T.falsy(resolve(hp, "thorax", strong, { 0.03 }).penetrated)
			T.truthy(resolve(ap, "thorax", weak, { 0.969 }).penetrated)
			T.falsy(resolve(ap, "thorax", weak, { 0.97 }).penetrated)
		end,
	},
	{
		name = "only arms and legs can fracture",
		run = function()
			local limbs: { Types.BodyPart } = { "leftArm", "rightArm", "leftLeg", "rightLeg" }
			local torsoAndHead: { Types.BodyPart } = { "head", "thorax", "stomach" }
			for _, part: Types.BodyPart in limbs do
				near(resolve(fmj, part, nil, {}).fractureChance, 44 / 240)
			end
			for _, part: Types.BodyPart in torsoAndHead do
				T.eq(resolve(fmj, part, nil, {}).fractureChance, 0, part)
			end
		end,
	},
	{
		name = "caps base chances before multipliers and caps final bleed chances",
		run = function()
			local round = table.clone(fmj)
			round.damage = 300
			round.fracture = 1.5
			local base = resolve(round, "leftLeg", nil, {})
			T.eq(base.lightBleedChance, 0.5)
			T.eq(base.heavyBleedChance, 0.22)
			near(base.fractureChance, 0.45)
			round.bleed = 3
			local boosted = resolve(round, "leftLeg", nil, {})
			T.eq(boosted.lightBleedChance, 0.9)
			T.eq(boosted.heavyBleedChance, 0.5)
		end,
	},
}
