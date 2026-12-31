--!strict
-- The two-block arm: upper arm and forearm, the same plain R15 blocks the body
-- has, a bit smaller in first person. The hand is simply the end of the forearm.
export type Block = { cframe: CFrame, size: Vector3 }
export type Arm = { upper: Block, fore: Block, stretched: number }

local ArmPose = {}

ArmPose.WIDTH = 0.38
ArmPose.UPPER = 1.0
ArmPose.FORE = 1.15
ArmPose.UP = Vector3.new(0, 0.35, 1) -- where the back of the hand looks: at the eye, for an arm from below

-- A block from `a` to `b`, its flat side turned to `up`.
local function block(a: Vector3, b: Vector3, up: Vector3, overlap: number, wide: number): Block
	local along = (b - a).Unit
	local length = (b - a).Magnitude + overlap
	local middle = b - along * (length / 2)
	local side = along:Cross(up)
	if side.Magnitude < 1e-3 then
		side = along:Cross(Vector3.xAxis)
	end
	side = side.Unit
	return {
		cframe = CFrame.fromMatrix(middle, side, side:Cross(along).Unit, -along),
		size = Vector3.new(wide, wide, length),
	}
end

-- Bends the elbow toward `pole`. If the hand is out of reach the shoulder comes
-- along (it's off screen), so the arm never gets longer or tears off the gun.
function ArmPose.solve(shoulder: Vector3, hand: Vector3, pole: Vector3, back: Vector3?, width: number?): Arm
	local wide = width or ArmPose.WIDTH
	local a, b = ArmPose.UPPER, ArmPose.FORE
	local reach = hand - shoulder
	local distance = reach.Magnitude
	local direction = if distance > 1e-4 then reach.Unit else -Vector3.zAxis
	local longest, shortest = (a + b) * 0.995, math.abs(a - b) + 0.05
	local stretched = 0
	if distance > longest then
		stretched = distance - longest
		distance = longest
	elseif distance < shortest then
		distance = shortest
	end
	shoulder = hand - direction * distance
	local alongUpper = (a * a - b * b + distance * distance) / (2 * distance)
	local height = math.sqrt(math.max(0, a * a - alongUpper * alongUpper))
	local bend = pole - direction * pole:Dot(direction)
	bend = if bend.Magnitude > 1e-4 then bend.Unit else -Vector3.yAxis
	local elbow = shoulder + direction * alongUpper + bend * height
	local up = back or ArmPose.UP
	return {
		upper = block(shoulder, elbow, up, wide / 2, wide),
		fore = block(elbow, hand, up, wide / 2, wide),
		stretched = stretched,
	}
end

return ArmPose
