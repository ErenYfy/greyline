--!strict
-- What a round still does further away. The server's hits use these numbers,
-- and so do the graphs on the screens.
local Projectile = require("./Projectile")
local Types = require("./Types")

local Ballistics = {}

Ballistics.STUDS = 3.57 -- per metre
local FAR_DAMAGE = 0.5 -- share of the damage a round keeps when all its speed is gone

-- 0 to 1: how much of its muzzle speed a round still has.
function Ballistics.damage(damage: number, speed: number): number
	return damage * (FAR_DAMAGE + (1 - FAR_DAMAGE) * speed)
end

-- The speed left after this many metres, as a share.
function Ballistics.speedAt(gun: Types.Gun, roundSpeed: number, metres: number): number
	local start = gun.muzzleSpeed * roundSpeed
	-- Air takes the same share every second, so over distance it's a straight line.
	return math.clamp(1 - Projectile.DRAG * metres * Ballistics.STUDS / start, 0, 1)
end

return Ballistics
