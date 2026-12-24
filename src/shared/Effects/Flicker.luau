--!strict
-- How failing lamps and fires waver. The same for everybody at the same time.
local Flicker = {}

local BAD = 0.12 -- share of the lamps with a loose contact
local TURN = 997 -- whole numbers of it stay exact

-- 0 to 1, always the same for a place.
function Flicker.seed(x: number, y: number, z: number): number
	local wild = math.sin(x * 12.9898 + y * 37.719 + z * 78.233) * 43758.5453
	return wild - math.floor(wild)
end

function Flicker.bad(seed: number): boolean
	return seed < BAD
end

local function dice(a: number, b: number): number
	local wild = math.sin(a * 12.9898 + b * 78.233) * 43758.5453
	return wild - math.floor(wild)
end

-- Share of a bad lamp's light: mostly on, now and then it stutters for a moment.
function Flicker.lamp(now: number, seed: number): number
	local spell = math.floor(now / 1.6) % TURN
	if dice(spell, seed) > 0.3 then
		return 1
	end
	local beat = math.floor(now * 22) % TURN
	return if dice(beat, seed + 0.37) > 0.45 then 0.85 else 0.08
end

-- Share of a fire's light: never still, never out.
function Flicker.fire(now: number, seed: number): number
	local t = (now % 1000) + seed * 60
	return 1 + 0.13 * math.sin(t * 7.3) + 0.09 * math.sin(t * 12.7 + 1.3) + 0.06 * math.sin(t * 23.1 + 4.1)
end

return Flicker
