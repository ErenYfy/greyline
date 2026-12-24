--!strict
-- How fast someone may move, shared by the player's own controls and the
-- server's check on them.
export type Stance = "stand" | "crouch" | "prone"

local Movement = {}

Movement.WALK = 11
Movement.SPRINT = 18
Movement.CROUCH = 6 -- as low as it goes
Movement.CROUCH_STEP = 0.25 -- a crouch can be this much of the way down, or more
Movement.CROUCH_COUNTS = 0.5 -- from here on it is quiet and hard to see
Movement.PRONE = 2.6
Movement.AIM = 0.62 -- multiplier with the sights up
Movement.JUMP = 24 -- upward speed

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
Movement.ASIDE = 1.2 -- studs one step to the side goes, upright

-- `depth` is how far down a crouch is, 0 to 1.
function Movement.speed(stance: Stance, sprinting: boolean, aimed: number, depth: number?): number
	local base = if stance == "crouch"
		then Movement.WALK + (Movement.CROUCH - Movement.WALK) * (depth or 1)
		elseif stance == "prone" then Movement.PRONE
		elseif sprinting then Movement.SPRINT
		else Movement.WALK
	return base * (1 + (Movement.AIM - 1) * aimed)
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
