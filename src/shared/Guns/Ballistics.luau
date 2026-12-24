--!strict
-- What a round still does further away. The server's hits use these numbers,
-- and so do the graphs on the screens.
local Types = require("./Types")

local Ballistics = {}

Ballistics.STUDS = 3.57 -- per metre
local SOUND = 340 * 3.57 -- studs per second
local SLOW_DRAG = 0.35 -- a bullet slower than sound meets this much of the drag
local SILENCED = 0.6 -- loudness from where on the crack of the bullet is what is left
local NO_CRACK = 0.5
local FAR_DAMAGE = 0.5 -- share of the damage a round keeps when all its speed is gone

-- 0 to 1: how much of its muzzle speed a round still has.
function Ballistics.damage(damage: number, speed: number): number
	return damage * (FAR_DAMAGE + (1 - FAR_DAMAGE) * speed)
end

-- The share of its speed a bullet loses each second.
function Ballistics.drag(gun: Types.Gun, speed: number): number
	return gun.drag * (if speed < SOUND then SLOW_DRAG else 1)
end

-- The speed left after this many metres, as a share.
function Ballistics.speedAt(gun: Types.Gun, roundSpeed: number, metres: number): number
	local start = gun.muzzleSpeed * roundSpeed
	-- Air takes the same share every second, so over distance it's a straight line.
	return math.clamp(1 - Ballistics.drag(gun, start) * metres * Ballistics.STUDS / start, 0, 1)
end

-- How loud a shot is with this round. A silencer can't do anything about the
-- crack of a bullet faster than sound, so a slow round is a lot quieter with one.
function Ballistics.loud(gun: Types.Gun, roundSpeed: number): number
	local loud = gun.loud or 1
	local slow = gun.muzzleSpeed * roundSpeed < SOUND
	return if loud < SILENCED and slow then loud * NO_CRACK else loud
end

return Ballistics
