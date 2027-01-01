--!strict
-- How fast someone may move, shared by the player's own controls and the
-- server's check on them.
export type Stance = "stand" | "crouch" | "prone"

local Ailing = require("./View/Ailing")
local Ease = require("./Core/Ease")

local Movement = {}

Movement.WALK = 11
Movement.SPRINT = 18
Movement.CROUCH = 6 -- as low as it goes
Movement.CROUCH_STEP = 0.25 -- a crouch can be this much of the way down, or more
Movement.CROUCH_COUNTS = 0.5 -- from here on it is quiet and hard to see
Movement.PRONE = 2.6
Movement.AIM = 0.62 -- multiplier with the sights up
Movement.JUMP = 24 -- upward speed
Movement.PACE_LEAST = 0.3 -- the slowest walk the wheel sets, as a share of the usual one
Movement.PACE_STEP = 0.1
Movement.ASKEW = 0.86 -- multiplier straight to the side
Movement.BACK = 0.7 -- and backwards

-- Studs per second gained or lost in a second. A body has weight: a run takes a
-- moment to build up and to stop.
Movement.GAIN = 30
Movement.GAIN_RUN = 9 -- from a walk on up
Movement.LOSE = 38
Movement.AIR = 5 -- off the ground there is nothing to push against
Movement.LADEN = 0.55 -- how much of it a full load takes away
Movement.GRIP = 34 -- sideways, to bring a run round
Movement.BITE = 1.2 -- how much of a run a turn costs: this for every radian, falling off
Movement.WEIGHS = 0.6 -- leaning, getting up and down take this much longer with a full load
Movement.SINKS = 0.25 -- a full load takes this much of the jump

-- Coming down hard costs speed for a moment.
Movement.FELT = 12 -- studs per second a landing starts to be felt in the legs at
local HARDEST = 55 -- a drop of about 8 studs
local STUMBLE = 0.7 -- of the speed is gone then
local STEADY = 0.7 -- how much of it comes back in a second
local TALL = 5.4 -- studs an upright body needs, with a little air

Movement.STAND_EYE = 0
Movement.CROUCH_EYE = -1.55
Movement.PRONE_EYE = -2.95
Movement.PRONE_LENGTH = 4.6 -- studs of body behind the head

-- Leaning around a corner.
Movement.LEAN = 20 -- degrees at the hips
Movement.LEAN_SIDE = 0.8 -- studs the eyes move over
Movement.LEAN_DOWN = 0.14
Movement.LEAN_ROLL = 8 -- degrees the view tips
Movement.LEAN_TIME = 0.22 -- seconds to get there
Movement.LEAN_SLOW = 1.3 -- the same by degrees
local LEAN_TOLD = 8 -- steps others see it in
Movement.ASIDE = 1.2 -- studs one step to the side goes, upright

-- How far over a body really is, somewhere on its way, -1 to 1.
function Movement.over(lean: number): number
	return Ease.smooth(math.abs(lean)) * math.sign(lean)
end

-- The same in a few steps, so that it is seldom sent.
function Movement.told(lean: number): number
	return math.round(Movement.over(lean) * LEAN_TOLD) / LEAN_TOLD
end

-- `depth` is how far down a crouch is, 0 to 1, `pace` the share of the usual walk
-- they chose.
function Movement.speed(
	stance: Stance,
	sprinting: boolean,
	aimed: number,
	depth: number?,
	pace: number?
): number
	local base = if stance == "crouch"
		then Movement.WALK + (Movement.CROUCH - Movement.WALK) * (depth or 1)
		elseif stance == "prone" then Movement.PRONE
		elseif sprinting then Movement.SPRINT
		else Movement.WALK
	local share = if sprinting or stance == "prone" then 1 else pace or 1
	return base * share * (1 + (Movement.AIM - 1) * aimed)
end

-- The next pace when the wheel is turned: up is faster.
function Movement.paced(pace: number, way: number): number
	local new = math.round((pace + way * Movement.PACE_STEP) * 100) / 100
	return math.clamp(new, Movement.PACE_LEAST, 1)
end

-- How many times longer than usual the body takes to lean, sink and get up.
function Movement.slowness(load: number): number
	return 1 + Movement.WEIGHS * math.clamp(load, 0, 1)
end

function Movement.jump(load: number): number
	return Movement.JUMP * (1 - Movement.SINKS * math.clamp(load, 0, 1))
end

-- The share of the speed that is gone after coming down this fast. It is worse on
-- a bad leg.
function Movement.land(fell: number, load: number, limp: number?): number
	local hard = math.clamp((fell - Movement.FELT) / (HARDEST - Movement.FELT), 0, 1)
	local jars = if fell > Movement.FELT then Ailing.JARS * math.abs(limp or 0) else 0
	return math.min(0.85, STUMBLE * hard * (1 + 0.3 * math.clamp(load, 0, 1)) + jars)
end

-- What is still missing of it a moment later.
function Movement.steadied(lost: number, load: number, dt: number): number
	return math.max(0, lost - STEADY / Movement.slowness(load) * dt)
end

-- How far down somebody has to stay with this much room above the ground, or
-- nil when only lying fits.
function Movement.fits(free: number): number?
	local down = (free - TALL) / Movement.CROUCH_EYE
	-- In whole steps, so that a rough ceiling isn't a new height every frame.
	local steps = math.ceil(down / Movement.CROUCH_STEP - 1e-6)
	return if down > 1 then nil else math.max(0, steps) * Movement.CROUCH_STEP
end

-- Slower to the side and backwards. `right` and `ahead` are what the keys ask for.
function Movement.askew(right: number, ahead: number): number
	local length = math.sqrt(right * right + ahead * ahead)
	if length < 0.01 then
		return 1
	end
	local side, back = math.abs(right) / length, math.max(0, -ahead) / length
	return 1 - (1 - Movement.ASKEW) * side * side - (1 - Movement.BACK) * back * back
end

-- The velocity a moment later, on its way to the wanted one. `load` is 0 to 1.
function Movement.glide(now: Vector3, wanted: Vector3, grounded: boolean, load: number, dt: number): Vector3
	local way = wanted - now
	local far = way.Magnitude
	if far < 1e-3 then
		return wanted
	end
	local strong = 1 - Movement.LADEN * math.clamp(load, 0, 1)
	local speed, top = now.Magnitude, wanted.Magnitude
	if grounded and speed > Movement.WALK * 0.95 and top > speed - 0.1 and way:Dot(now) > -speed * speed then
		-- Running: the legs push ahead slowly and pull round quickly, and what is
		-- above a walk goes in the turn.
		local ahead = now / speed
		local gain = way:Dot(ahead)
		local side = way - ahead * gain
		local pull = side.Magnitude
		local new = now
			+ ahead * math.clamp(gain, -Movement.LOSE * strong * dt, Movement.GAIN_RUN * strong * dt)
		if pull > 1e-3 then
			new += side * math.min(1, Movement.GRIP * strong * dt / pull)
		end
		local turned = math.acos(math.clamp(new.Unit:Dot(ahead), -1, 1))
		local fast = math.min(new.Magnitude, top)
		local over = math.max(0, fast - Movement.WALK)
		return new.Unit * (fast - over * (1 - math.exp(-Movement.BITE * turned)))
	end
	local rate = if not grounded
		then Movement.AIR
		elseif way:Dot(now) < 0 or top < speed - 0.1 then Movement.LOSE
		else Movement.GAIN
	local step = rate * strong * dt
	return if step >= far then wanted else now + way * (step / far)
end

-- What is left of a velocity at a wall: along it at a slant, nothing head-on.
function Movement.along(velocity: Vector3, normal: Vector3): Vector3
	local flat = normal * Vector3.new(1, 0, 1)
	local into = if flat.Magnitude > 0.7 then -velocity:Dot(flat.Unit) else 0 -- a slope isn't a wall
	if into <= 0 then
		return velocity
	end
	local share = into / velocity.Magnitude
	return (velocity + flat.Unit * into) * math.clamp((1 - share) / 0.25, 0, 1)
end

function Movement.eye(stance: Stance, depth: number?): number
	return if stance == "stand"
		then Movement.STAND_EYE
		elseif stance == "crouch" then Movement.CROUCH_EYE * (depth or 1)
		else Movement.PRONE_EYE
end

-- The most a character may be doing, for the server's check.
function Movement.limit(stance: Stance, sprint: boolean, depth: number?): number
	return Movement.speed(stance, sprint, 0, depth)
end

-- What the server last heard about how they stand.
function Movement.stance(character: Instance): Stance
	return if character:GetAttribute("Prone")
		then "prone"
		elseif Movement.depth(character) > 0 then "crouch"
		else "stand"
end

-- How far down someone is: 0 upright, 1 in a full crouch or lying.
function Movement.depth(character: Instance): number
	local depth = character:GetAttribute("CrouchDepth")
	return if type(depth) == "number" then depth elseif character:GetAttribute("Crouched") then 1 else 0
end

-- The next height when the wheel is turned: up is negative.
function Movement.deeper(depth: number, way: number): number
	return math.clamp(depth + way * Movement.CROUCH_STEP, Movement.CROUCH_STEP, 1)
end

-- Sprinting only works running forward.
function Movement.canSprint(stance: Stance, forward: number, aiming: boolean, busy: boolean): boolean
	return stance == "stand" and forward > 0.5 and not aiming and not busy
end

-- What the server says wounds and a heavy load do to this character's legs.
function Movement.hurt(character: Instance): { speed: number, sprint: boolean }
	local wounds = (character:GetAttribute("HurtSpeed") :: number?) or 1
	local load = (character:GetAttribute("LoadSpeed") :: number?) or 1
	return {
		speed = wounds * load,
		sprint = character:GetAttribute("HurtNoSprint") ~= true
			and character:GetAttribute("LoadNoSprint") ~= true,
	}
end

return Movement
