--!strict
-- How still the sights stand: low is steadier, breath held is steadier still,
-- and whoever held it too long or ran a moment ago pays for it.
local Movement = require("../Movement")

export type Breath = {
	left: number, -- 0 to 1
	holding: boolean,
	spent: boolean, -- ran out: not again before some of it is back
	wobble: number, -- how much the sights wander now, 1 is usual
}

local Steady = {}

local HOLDS = 5.5 -- seconds
local BACK = 7 -- seconds until all of it is back
local AGAIN = 0.35 -- of it, after running out
local HELD = 0.18 -- what is left of the wandering
local GASP = 1.8 -- how much there is right after running out
local CALMS, GASPS = 7, 1.1 -- how quickly it gets there, per second
Steady.COST = 5 -- arm stamina a second, on top of the gun

local STANCE: { [Movement.Stance]: number } = { stand = 1, crouch = 0.75, prone = 0.45 }
local PUFFED = 45 -- legs below this can't keep the chest still
local PUFF = 1.4 -- how much more it wanders with none left

function Steady.new(): Breath
	return { left = 1, holding = false, spent = false, wobble = 1 }
end

-- `wants` is the key, `legs` 0 to 100.
function Steady.step(b: Breath, dt: number, wants: boolean, legs: number)
	local able = not b.spent and legs > PUFFED / 2
	b.holding = wants and able and b.left > 0
	if b.holding then
		b.left = math.max(0, b.left - dt / HOLDS)
		b.spent = b.left == 0
	else
		b.left = math.min(1, b.left + dt / BACK)
		b.spent = b.spent and b.left < AGAIN
	end
	local target = if b.holding then HELD elseif b.spent then GASP else 1
	local rate = if target < b.wobble and b.wobble > 1 and not b.holding then GASPS else CALMS
	b.wobble += (target - b.wobble) * (1 - math.exp(-dt * rate))
end

-- What is left of the wandering, 1 standing with calm lungs.
function Steady.wander(b: Breath, stance: Movement.Stance, legs: number): number
	return b.wobble * STANCE[stance] * (1 + PUFF * math.clamp(1 - legs / PUFFED, 0, 1))
end

-- What holding it up costs the arms, 1 for the usual rifle. `rest` is how
-- firmly it lies on something.
function Steady.burden(weight: number, stance: Movement.Stance, rest: number): number
	local lying = if stance == "prone" then 0.35 elseif stance == "crouch" then 0.8 else 1
	return (weight / 2.88) ^ 0.8 * lying * (1 - rest)
end

return Steady
