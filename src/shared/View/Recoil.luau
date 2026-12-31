--!strict
-- What one shot does to the camera and the gun. The random part comes from the
-- shot's number, so the same burst always climbs the same way.
local Movement = require("../Movement")
local Types = require("../Guns/Types")

export type Kick = {
	climb: number, -- radians, camera up
	side: number, -- radians, camera left (+) or right (-)
	back: number, -- studs, gun toward the shoulder
	tilt: number, -- radians, gun up
	yaw: number, -- radians, gun left (+) or right (-)
	roll: number, -- radians
}

local Recoil = {}

local STEADY: { [Movement.Stance]: number } = { stand = 1, crouch = 0.85, prone = 0.62 }
-- The first shots jump the most, then the shooter leans into it.
local LEANT, FIRST, OVER = 0.55, 0.65, 3 -- share left in the end, on top at first, in so many shots

-- Repeatable noise in -1..1.
local function noise(n: number): number
	local v = math.sin(n * 127.1 + 311.7) * 43758.5453
	return (v - math.floor(v)) * 2 - 1
end

function Recoil.shot(
	recoil: Types.Recoil,
	shotInBurst: number,
	aimed: number,
	stance: Movement.Stance,
	skill: number?
): Kick
	local steady = (1 + (recoil.aimed - 1) * aimed) * STEADY[stance] * (skill or 1)
	local lean = LEANT + FIRST * math.exp(-(shotInBurst - 1) / OVER)
	-- Slowly over to one side and back, with every shot a little off that way.
	local drift = math.sin(shotInBurst * 0.45 + recoil.grain * 2 * math.pi) * 0.55 + noise(shotInBurst) * 0.45
	return {
		climb = math.rad(recoil.climb * steady * lean * (1 + 0.15 * noise(shotInBurst + 50))),
		side = math.rad(recoil.side * steady * drift),
		back = recoil.kick * steady * (1 + 0.12 * noise(shotInBurst + 90)),
		tilt = math.rad(recoil.tilt * steady * (0.75 + 0.25 * lean) * (1 + 0.15 * noise(shotInBurst + 7))),
		yaw = math.rad(recoil.tilt * 0.4 * steady * noise(shotInBurst + 33)),
		roll = math.rad(recoil.tilt * 0.9 * steady * noise(shotInBurst + 20)),
	}
end

return Recoil
