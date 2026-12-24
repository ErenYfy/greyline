--!strict
-- How fast someone may move, shared by the player's own controls and the
-- server's check on them.
export type Stance = "stand" | "crouch"

local Movement = {}

Movement.WALK = 11
Movement.SPRINT = 18
Movement.CROUCH = 6
Movement.AIM = 0.62 -- multiplier with the sights up
Movement.JUMP = 24 -- upward speed

Movement.STAND_EYE = 0
Movement.CROUCH_EYE = -1.55

function Movement.speed(stance: Stance, sprinting: boolean, aimed: number): number
	local base = if stance == "crouch"
		then Movement.CROUCH
		elseif sprinting then Movement.SPRINT
		else Movement.WALK
	return base * (1 + (Movement.AIM - 1) * aimed)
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
