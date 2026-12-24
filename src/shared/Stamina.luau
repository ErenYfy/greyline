--!strict
-- What legs and arms have left, and what a heavy load does to walking. The
-- client runs it for the player; the server runs it more kindly as a check.
export type Stamina = {
	legs: number, -- 0 to 100
	arms: number,
	rest: number, -- seconds until the legs begin to recover
	winded: boolean, -- ran dry: no sprint until there's some breath again
}

export type Doing = {
	sprinting: boolean,
	jumped: boolean, -- in this step
	aiming: boolean,
	load: number, -- 0 light, 1 as heavy as it gets
	legs: number, -- multiplier from the Endurance skill
	slow: boolean, -- hungry or thirsty
}

export type Load = { share: number, speed: number, sprint: boolean }

local Stamina = {}

local SPRINT = 5 -- a second
local LOADED = 0.8 -- this much more of it with a full load
local JUMP = 11
local PAUSE = 1.2 -- seconds
local LEGS_BACK, ARMS_BACK = 7, 12
local AIM = 4
local AGAIN = 25 -- breath needed to sprint after running dry
local SLOW = 0.5 -- recovery when hungry or thirsty
Stamina.TIRED = 25 -- below this the arms begin to shake

-- kg. Under LIGHT nothing changes, at FULL you're slowest, above it no sprint.
Stamina.LIGHT = 16
Stamina.FULL = 52
local SPEED = 0.72

function Stamina.new(): Stamina
	return { legs = 100, arms = 100, rest = 0, winded = false }
end

function Stamina.step(s: Stamina, dt: number, doing: Doing)
	local back = if doing.slow then SLOW else 1
	local cost = 0
	if doing.sprinting then
		cost += SPRINT * dt
	end
	if doing.jumped then
		cost += JUMP
	end
	if cost > 0 then
		s.legs = math.max(0, s.legs - cost * (1 + LOADED * doing.load) / doing.legs)
		s.rest = PAUSE
		s.winded = s.winded or s.legs <= 0
	else
		s.rest = math.max(0, s.rest - dt)
		if s.rest == 0 then
			s.legs = math.min(100, s.legs + LEGS_BACK * back * dt)
		end
		s.winded = s.winded and s.legs < AGAIN
	end
	if doing.aiming then
		s.arms = math.max(0, s.arms - AIM * dt)
	else
		s.arms = math.min(100, s.arms + ARMS_BACK * back * dt)
	end
end

function Stamina.canSprint(s: Stamina): boolean
	return not s.winded
end

function Stamina.canJump(s: Stamina): boolean
	return s.legs >= JUMP
end

-- Added to how much the gun moves about: 0 with fresh arms.
function Stamina.shake(s: Stamina): number
	return math.clamp(1 - s.arms / Stamina.TIRED, 0, 1) * 1.1
end

-- `strength` is the multiplier from the skill.
function Stamina.load(weight: number, strength: number): Load
	local light, full = Stamina.LIGHT * strength, Stamina.FULL * strength
	local share = math.clamp((weight - light) / (full - light), 0, 1)
	return { share = share, speed = 1 + (SPEED - 1) * share, sprint = weight <= full }
end

return Stamina
