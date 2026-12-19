--!strict
-- Resolve one round. The caller applies armor loss and body damage.

local Ammo = require("./Ammo")
local Health = require("./Health")
local HitZones = require("./HitZones")
local Types = require("./Types")

export type ArmorState = { def: Types.ArmorDef, durability: number }

export type HitOutcome = {
	penetrated: boolean,
	ricochet: boolean,
	bodyDamage: number,
	armorLoss: number,
	lightBleedChance: number,
	heavyBleedChance: number,
	fractureChance: number,
}

local Ballistics = {}

function Ballistics.resolve(
	ammo: Ammo.AmmoStats,
	part: Types.BodyPart,
	armor: ArmorState?,
	rng: () -> number,
	zone: Types.HitZone?
): HitOutcome
	local outcome: HitOutcome = {
		penetrated = true,
		ricochet = false,
		bodyDamage = ammo.damage,
		armorLoss = 0,
		lightBleedChance = 0,
		heavyBleedChance = 0,
		fractureChance = 0,
	}

	if armor and armor.durability > 0 and HitZones.covers(armor.def, part, zone) then
		local def = armor.def
		local durFrac = math.clamp(armor.durability / def.durability, 0, 1)
		local protection = def.class * 10 * (0.4 + 0.6 * durFrac)
		if def.ricochet and rng() < def.ricochet * math.clamp(1 - ammo.penetration / 80, 0, 1) then
			outcome.penetrated = false
			outcome.ricochet = true
			outcome.bodyDamage = 0
			outcome.armorLoss = ammo.armorDamage * 0.5
			return outcome
		end

		local chance = math.clamp(0.5 + (ammo.penetration - protection) / 20, 0.03, 0.97)
		if rng() >= chance then
			outcome.penetrated = false
			outcome.bodyDamage = ammo.damage * (0.08 + 0.03 * (6 - def.class))
			outcome.armorLoss = ammo.armorDamage * 0.85
			return outcome
		end

		outcome.bodyDamage = ammo.damage * (1 - 0.25 * math.clamp(protection / 60, 0, 1))
		outcome.armorLoss = ammo.armorDamage
	end

	local damage = outcome.bodyDamage
	outcome.lightBleedChance = math.min(0.9, math.clamp(damage / 110, 0, 0.5) * ammo.bleed)
	outcome.heavyBleedChance = math.min(0.5, math.clamp(damage / 380, 0, 0.22) * ammo.bleed)
	if part == "leftArm" or part == "rightArm" or part == "leftLeg" or part == "rightLeg" then
		outcome.fractureChance = math.clamp(damage / 240, 0, 0.3) * ammo.fracture
	end
	return outcome
end

function Ballistics.toHitInfo(outcome: HitOutcome): Health.HitInfo
	return {
		damage = outcome.bodyDamage,
		lightBleedChance = outcome.lightBleedChance,
		heavyBleedChance = outcome.heavyBleedChance,
		fractureChance = outcome.fractureChance,
	}
end

return table.freeze(Ballistics)
