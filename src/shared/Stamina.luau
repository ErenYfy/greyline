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
	climbed: number?, -- what getting over something costs, when it began in this step
	rose: number?, -- got up this far: 1 is from lying to standing
	walking: number?, -- 0 standing, 1 the usual walk
	burden: number?, -- what is held up while aiming, 1 is the usual rifle
	breath: number?, -- and what holding the breath costs, a second
}

export type Load = { share: number, speed: number, sprint: boolean }

local Stamina = {}

local SPRINT = 5 -- a second
local LOADED = 0.8 -- this much more of it with a full load
local JUMP = 11
local PANTS = 0.35 -- this much slower it comes back with one
local BURDEN = 0.85 -- of a full load; from here on walking and getting up cost breath too
local HAUL = 0.8 -- a second, walking with all of it
local CREEP = 0.5 -- slower than this share of a walk they get their breath back
local RISE = 7 -- from lying to standing
local PAUSE = 1.2 -- seconds
local LEGS_BACK, ARMS_BACK = 7, 12
local AIM = 4
local AGAIN = 25 -- breath needed to sprint after running dry
local SLOW = 0.5 -- recovery when hungry or thirsty
Stamina.TIRED = 25 -- below this the arms begin to shake

-- kg. Under LIGHT nothing changes, at FULL it can't get worse, above MOST no sprint.
-- From what people really carry (tools/burden): the free kit weighs 12 and comes home
-- with 13 to 17, a plate carrier the same, heavy armor 25 and home with 29, the heaviest
-- of all 36 to 39.
Stamina.LIGHT = 12
Stamina.FULL = 40
Stamina.MOST = 52
Stamina.HEAVY = 24 -- from here on the screen says so
local SPEED = 0.75

function Stamina.new(): Stamina
	return { legs = 100, arms = 100, rest = 0, winded = false }
end

-- What something costs with this load and this skill.
local function price(cost: number, load: number, legs: number): number
	return cost * (1 + LOADED * load) / legs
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
	cost += doing.climbed or 0
	local over = math.clamp((doing.load - BURDEN) / (1 - BURDEN), 0, 1)
	cost += RISE * over * (doing.rose or 0)
	local walking = doing.walking or 0
	if not doing.sprinting and walking > CREEP then
		cost += HAUL * over * walking * dt
	end
	if cost > 0 then
		s.legs = math.max(0, s.legs - price(cost, doing.load, doing.legs))
		s.rest = PAUSE
		s.winded = s.winded or s.legs <= 0
	else
		s.rest = math.max(0, s.rest - dt)
		if s.rest == 0 then
			s.legs = math.min(100, s.legs + LEGS_BACK * (1 - PANTS * doing.load) * back * dt)
		end
		s.winded = s.winded and s.legs < AGAIN
	end
	if doing.aiming then
		s.arms = math.max(0, s.arms - (AIM * (doing.burden or 1) + (doing.breath or 0)) * dt)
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

-- Whether there's enough breath for something that costs this much.
function Stamina.can(s: Stamina, cost: number, load: number, legs: number): boolean
	return s.legs >= price(cost, load, legs)
end

-- 0 with fresh arms, 1 when they can't hold anything up any more.
function Stamina.weary(s: Stamina): number
	return math.clamp(1 - s.arms / Stamina.TIRED, 0, 1)
end

-- Added to how much the gun moves about.
function Stamina.shake(s: Stamina): number
	return Stamina.weary(s) * 1.1
end

-- `strength` is the multiplier from the skill.
function Stamina.load(weight: number, strength: number): Load
	local light, full = Stamina.LIGHT * strength, Stamina.FULL * strength
	local share = math.clamp((weight - light) / (full - light), 0, 1)
	return { share = share, speed = 1 + (SPEED - 1) * share, sprint = weight <= Stamina.MOST * strength }
end

return Stamina
