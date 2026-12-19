--!strict
-- Recoil, sway, ADS timing and spread from a weapon's handling. Pure module.
-- Angles are in degrees.

local Types = require("./Types")
local WeaponCondition = require("./WeaponCondition")

type Handling = Types.Handling
type Stance = Types.Stance

local Recoil = {}

-- First shots of a burst kick less; the pattern then climbs to PATTERN_PEAK.
local FIRST_SHOTS: { number } = { 0.6, 0.8, 0.95 }
local PATTERN_STEP = 0.035
local PATTERN_PEAK = 1.25

local STANCE_SWAY: { [Stance]: number } = { stand = 1, crouch = 0.7, prone = 0.4 }
local STANCE_SPREAD: { [Stance]: number } = { stand = 1, crouch = 0.85, prone = 0.65 }

-- (pitch, yaw) kick for shot `shotIndex` (1 = first of a burst). `roll` is
-- uniform in [0, 1) and picks the left/right drift; |yaw| <= recoilHorizontal.
function Recoil.kick(handling: Handling, shotIndex: number, roll: number): (number, number)
	local index = math.max(1, math.floor(shotIndex))
	local factor = FIRST_SHOTS[index] or math.min(PATTERN_PEAK, 1 + PATTERN_STEP * (index - #FIRST_SHOTS))
	local pitch = handling.recoilVertical * factor
	-- Random side push plus a slow weave so long bursts snake within the cone.
	local side = 0.7 * (math.clamp(roll, 0, 1) * 2 - 1) + 0.3 * math.sin(index * 1.3)
	local yaw = handling.recoilHorizontal * side
	return pitch, yaw
end

-- Degrees per second the camera settles back after a kick.
function Recoil.recoverRate(handling: Handling): number
	return 6 + 0.1 * handling.ergonomics
end

-- Sway amplitude in degrees. `armStamina` is 0-1 (1 = fresh), `injury` 0-1
-- (arm damage and pain), heavier and less ergonomic guns sway more.
function Recoil.swayAmplitude(
	handling: Handling,
	armStamina: number,
	injury: number,
	aiming: boolean,
	stance: Stance
): number
	local base = (0.2 + 0.06 * handling.weight) * (1.4 - 0.8 * handling.ergonomics / 100)
	local tired = 1 + 2 * (1 - math.clamp(armStamina, 0, 1)) ^ 2
	local hurt = 1 + 1.5 * math.clamp(injury, 0, 1)
	local aim = if aiming then 0.5 else 1
	return base * tired * hurt * aim * STANCE_SWAY[stance]
end

-- Seconds from hip to fully aimed.
function Recoil.adsTime(handling: Handling, armInjured: boolean): number
	return handling.adsTime * (if armInjured then 1.5 else 1)
end

-- Cone (degrees) the server applies to a shot. Pass the weapon's `adsSpread`
-- when aiming and its hip `spread` otherwise. Hip fire gets better with
-- ergonomics and a laser; moving, standing and heat make it worse.
function Recoil.spread(
	statsSpread: number,
	handling: Handling,
	aiming: boolean,
	moving: boolean,
	stance: Stance,
	heat: number
): number
	-- Barrels change the weapon's own accuracy (Handling.spread).
	local cone = statsSpread * handling.spread
	if not aiming then
		cone *= 1.2 - 0.4 * handling.ergonomics / 100
		if handling.laser then
			cone *= 0.8
		end
	end
	if moving then
		cone *= if aiming then 1.6 else 1.35
	end
	return cone * STANCE_SPREAD[stance] * WeaponCondition.heatSpreadMultiplier(heat)
end

return table.freeze(Recoil)
