--!strict
-- Weapon wear, heat and malfunctions. Pure module.
--
--   durability  0-100 (nil on an item = 100); falls a little with every shot,
--               faster when hot and with armor-piercing rounds
--   heat        0-1; rises per shot (WeaponStats.heatPerShot), cools at COOL_RATE/s
--   malfunction chance per shot is ~0 above 85 durability at low heat and
--               climbs steeply below 60 durability or above 0.8 heat

local Ammo = require("./Ammo")
local Types = require("./Types")
local Weapons = require("./Weapons")

local WeaponCondition = {}

WeaponCondition.COOL_RATE = 0.12 -- heat per second
WeaponCondition.OVERHEAT = 0.8 -- heat above which the gun misbehaves

local FIX_TIME: { [Types.Malfunction]: number } = { misfeed = 0.9, jam = 2.6 }
-- Share of malfunctions that are hard jams (the rest are misfeeds).
local JAM_SHARE = 0.2
local MAX_CHANCE = 0.5

-- Durability and heat after one shot of `ammoId`.
function WeaponCondition.afterShot(
	stats: Weapons.WeaponStats,
	durability: number,
	heat: number,
	ammoId: string
): (number, number)
	local ammo = Ammo.get(ammoId)
	-- Hot barrels wear up to 3x faster; hard-cored rounds wear the bore a bit more.
	local heatWear = 1 + 2 * math.clamp((heat - 0.6) / 0.4, 0, 1)
	local ammoWear = if ammo ~= nil then 1 + math.max(0, ammo.penetration - 30) / 100 else 1
	local newDurability = math.max(0, durability - stats.durabilityPerShot * heatWear * ammoWear)
	local newHeat = math.min(1, heat + stats.heatPerShot)
	return newDurability, newHeat
end

function WeaponCondition.cool(heat: number, dt: number): number
	return math.max(0, heat - WeaponCondition.COOL_RATE * dt)
end

-- Chance (0-1) that the next shot malfunctions. `magCount` is the number of
-- rounds in the magazine: a packed long magazine feeds slightly worse.
function WeaponCondition.malfunctionChance(durability: number, heat: number, magCount: number?): number
	local chance = 0
	if durability < 85 then
		chance += 0.002 * math.min(1, (85 - durability) / 25)
	end
	if durability < 60 then
		chance += 0.06 * ((60 - math.max(durability, 0)) / 60) ^ 1.6
	end
	if heat > WeaponCondition.OVERHEAT then
		chance += 0.05 * ((math.min(heat, 1) - WeaponCondition.OVERHEAT) / (1 - WeaponCondition.OVERHEAT)) ^ 2
	end
	if magCount ~= nil and magCount > 20 then
		chance += 0.00005 * (magCount - 20)
	end
	return math.clamp(chance, 0, MAX_CHANCE)
end

-- `roll` is uniform in [0, 1). Misfeeds are common, jams rare.
function WeaponCondition.rollMalfunction(chance: number, roll: number): Types.Malfunction?
	if roll >= chance then
		return nil
	end
	if roll < chance * JAM_SHARE then
		return "jam"
	end
	return "misfeed"
end

-- Seconds to clear a malfunction; ergonomics 50 is the base, 100 is 25% faster.
function WeaponCondition.fixTime(kind: Types.Malfunction, ergonomics: number): number
	local ergo = math.clamp(ergonomics, 0, 100)
	return FIX_TIME[kind] * (1.25 - 0.5 * ergo / 100)
end

-- Fire rate multiplier: 1 normally, down to 0.85 at full heat.
function WeaponCondition.heatFireRateMultiplier(heat: number): number
	if heat <= WeaponCondition.OVERHEAT then
		return 1
	end
	local t = (math.min(heat, 1) - WeaponCondition.OVERHEAT) / (1 - WeaponCondition.OVERHEAT)
	return 1 - 0.15 * t
end

-- Spread multiplier: 1 up to half heat, rising to 1.6 at full heat.
function WeaponCondition.heatSpreadMultiplier(heat: number): number
	if heat <= 0.5 then
		return 1
	end
	local t = (math.min(heat, 1) - 0.5) / 0.5
	return 1 + 0.6 * t * t
end

return table.freeze(WeaponCondition)
