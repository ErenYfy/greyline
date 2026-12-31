--!strict
-- What others see of someone getting over a wall (shared/Climb): both hands on
-- the edge, one foot up on it, the other one after it. In a run only the left
-- hand goes there and both legs swing past beside it. Pure maths in studs, seen
-- from the middle of the body, looking along -Z.
local Climb = require("../Climb")
local Ease = require("../Core/Ease")

export type Climbing = {
	kind: Climb.Kind,
	edge: Vector3, -- where the left hand goes, seen from the body right now
	up: number, -- share of the way up, 0 to 1
	over: number, -- and of the way across after it
}
export type Pose = {
	much: number, -- how far the legs do this and not what they usually do
	left: Vector3, -- under the soles
	right: Vector3,
	heel: number, -- radians the left one is up
	down: number, -- like a crouch, 0 to 1
	tip: number, -- radians the chest leans over the edge
	roll: number, -- and to the left, onto the hand
	leftHand: Vector3,
	rightHand: Vector3,
	leftHolds: number, -- 0 to 1
	rightHolds: number,
}

local ClimbPose = {}

local GROUND = -3
local HIGHEST = -1.75 -- a sole; the knee is at the chest then
local BESIDE = 0.38 -- the left hand, from the middle of the edge
local FRONT = 0.55 -- half a foot, and some air

-- Which way the climb is going, from the seconds since it began.
function ClimbPose.shares(since: number, up: number, time: number): (number, number)
	return math.clamp(since / up, 0, 1), math.clamp((since - up) / math.max(time - up, 0.01), 0, 1)
end

function ClimbPose.solve(c: Climbing): Pose
	local k, over, edge = c.up, c.over, c.edge
	local vault = c.kind == "vault"
	local middle = edge.X + BESIDE
	local lifts = Ease.ramp(k, 0.3, 0.85)
	-- Off the ground until both are down again.
	local much = Ease.ramp(k, 0, 0.2) * (1 - Ease.ramp(over, 0.6, 1))
	local folded = Ease.ramp(k, if vault then 0.15 else 0.25, if vault then 0.6 else 0.85)
		* (1 - Ease.ramp(over, 0.35, 1))
	local left: Vector3, right: Vector3, heel: number
	if vault then
		left = Vector3.new(-0.5, GROUND, 0.35):Lerp(Vector3.new(0.45, HIGHEST - 0.35, 0.1), lifts)
		right = Vector3.new(0.5, GROUND, 0.2):Lerp(Vector3.new(1.15, HIGHEST - 0.1, -0.45), lifts)
		heel = 0.5
	else
		-- In front of the wall until it's high enough, then on top of it.
		local on = Ease.ramp(k, 0.7, 1)
		local high = math.clamp(edge.Y, GROUND, HIGHEST)
		local ahead = math.clamp(edge.Z + FRONT - (FRONT + 0.25) * on, -1.1, 0.6)
		right = Vector3.new(0.5, GROUND + 0.3, 0.1):Lerp(Vector3.new(middle + 0.45, high, ahead), lifts)
		-- This one pushes off, hangs, and comes over folded.
		local hangs = Vector3.new(-0.5, GROUND + 0.35, 0.45)
		left = hangs:Lerp(Vector3.new(-0.5, HIGHEST - 0.35, 0.25), folded)
		heel = 0.9
	end
	-- An arm lets go when it can't get there any more, or once they are across.
	local reach = Ease.ramp(edge.Y, -3.2, -2.5)
	local holds = Ease.ramp(k, 0, 0.14) * (1 - Ease.ramp(over, 0.3, 0.6)) * reach
	local tip = if vault then 0.6 elseif c.kind == "pull" then 0.75 else 0.6
	return {
		much = much,
		left = left,
		right = right,
		heel = heel,
		down = folded * (if vault then 0.95 else 0.9),
		tip = tip * Ease.ramp(k, 0.35, 0.9) * (1 - Ease.ramp(over, 0.3, 1)),
		roll = if vault then 0.3 * Ease.ramp(k, 0.2, 0.8) * (1 - Ease.ramp(over, 0.3, 1)) else 0,
		leftHand = Vector3.new(middle - 0.6, edge.Y + 0.1, edge.Z - 0.1),
		rightHand = Vector3.new(middle + 0.6, edge.Y + 0.1, edge.Z - 0.1),
		leftHolds = holds,
		rightHolds = if vault then 0 else holds,
	}
end

return ClimbPose
