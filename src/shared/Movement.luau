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
Movement.ASKEW = 0.86 -- multiplier straight to the side
Movement.BACK = 0.7 -- and backwards

-- Studs per second gained or lost in a second. A body has weight: a run takes a
-- moment to build up and to stop.
Movement.GAIN = 30
Movement.GAIN_RUN = 9 -- from a walk on up
Movement.LOSE = 38
Movement.AIR = 5 -- off the ground there is nothing to push against
Movement.LADEN = 0.4 -- how much of it a full load takes away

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
	local rate = if not grounded
		then Movement.AIR
		elseif way:Dot(now) < 0 or wanted.Magnitude < now.Magnitude - 0.1 then Movement.LOSE
		elseif
			now.Magnitude > Movement.WALK * 0.95 and wanted.Magnitude > now.Magnitude
		then Movement.GAIN_RUN
		else Movement.GAIN
	local step = rate * (1 - Movement.LADEN * math.clamp(load, 0, 1)) * dt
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
