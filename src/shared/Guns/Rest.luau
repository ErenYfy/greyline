--!strict
-- Resting the gun on something: a window sill, a wall, a crate, or the ground
-- with a bipod. It happens by itself while aiming and standing still; nothing
-- has to be pressed.
local Rest = {}

export type Cast = (from: Vector3, move: Vector3) -> Vector3? -- what a line hits first

local COVER = 0.55 -- share of the kick and the shaking that a sill takes away
local BIPOD = 0.75
local STILL = 1 -- studs a second
local BARREL = 0.35 -- studs the gun is under the eye while aiming
local UNDER = 0.75 -- how far under it something can be to rest on
local LEGS = 1.3 -- and for the legs of a bipod
local LEVEL = 0.7 -- how steep someone may look up or down, sine of the angle
local PLACES = { 1.1, 1.6, 2.1 } -- studs in front of the eye

-- 0 is held in the hands only.
function Rest.find(cast: Cast, eye: Vector3, look: Vector3, speed: number, bipod: boolean): number
	if speed > STILL or math.abs(look.Y) > LEVEL then
		return 0
	end
	local reach = if bipod then LEGS else UNDER
	for _, ahead in PLACES do
		local at = eye + look * ahead - Vector3.new(0, BARREL, 0)
		if cast(eye, at - eye) then
			return 0 -- something is in the way of the gun itself
		elseif cast(at, Vector3.new(0, -reach, 0)) then
			return if bipod then BIPOD else COVER
		end
	end
	return 0
end

-- How much of the kick is left, and of the shaking, which is 1 with calm hands.
function Rest.kick(rest: number): number
	return 1 - rest
end

function Rest.shake(shake: number, rest: number): number
	return 1 + (shake - 1) * (1 - rest) - 0.15 * rest
end

return Rest
