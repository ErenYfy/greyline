--!strict
-- The gun's small movements: trailing behind a turn, bobbing with each step and
-- breathing. Everything gets smaller as the sights come up.
local Spring = require("../Core/Spring")

export type Sway = {
	last: CFrame?,
	turn: Spring.Spring<Vector3>,
	carry: Spring.Spring<Vector3>,
	stride: number,
	clock: number,
	pace: number,
}

local Sway = {}

local MAX_TURN = math.rad(5)

function Sway.new(): Sway
	return {
		last = nil,
		turn = Spring.new(Vector3.zero, 13, 0.75),
		carry = Spring.new(Vector3.zero, 10, 0.8),
		stride = 0,
		clock = 0,
		pace = 0,
	}
end

local function limit(v: number): number
	return math.clamp(v, -MAX_TURN, MAX_TURN)
end

function Sway.step(
	self: Sway,
	look: CFrame,
	velocity: Vector3,
	grounded: boolean,
	aim: number,
	sprint: number,
	dt: number,
	shake: number? -- 1 for steady hands, more with wounded arms
): CFrame
	dt = math.clamp(dt, 1e-4, 0.1)
	local unsteady = shake or 1
	self.clock += dt
	local pitch, yaw = 0, 0
	if self.last then
		local change = self.last:Inverse() * look
		pitch, yaw = change:ToOrientation()
	end
	self.last = look
	-- Trailing depends on turning speed, so it looks the same at any frame rate.
	local rate = 0.022 / dt
	self.turn.target = Vector3.new(limit(-pitch * rate), limit(-yaw * rate), limit(-yaw * rate * 0.8))
	local turn = self.turn:step(dt)

	local moving = look:VectorToObjectSpace(velocity)
	self.carry.target = Vector3.new(
		math.clamp(-moving.X * 0.0035, -0.07, 0.07),
		math.clamp(-velocity.Y * 0.004, -0.12, 0.12),
		math.clamp(-moving.Z * 0.002, -0.05, 0.05)
	)
	local carry = self.carry:step(dt)

	local flat = (velocity * Vector3.new(1, 0, 1)).Magnitude
	local pace = if grounded then math.clamp(flat / 18, 0, 1) else 0
	self.pace += (pace - self.pace) * (1 - math.exp(-dt * 9))
	self.stride += dt * (5.5 + 5.5 * self.pace) * (if self.pace > 0.02 then 1 else 0)
	local swing = self.pace * (0.045 + 0.055 * sprint)
	local side, up = math.sin(self.stride) * swing, -math.abs(math.cos(self.stride)) * swing * 0.8

	local breath = math.sin(self.clock * 1.5)
	local drift = math.sin(self.clock * 0.83 + 1)
	local steady = 1 - 0.86 * aim
	local offset = Vector3.new(side + drift * 0.004 * unsteady, up + breath * 0.006 * unsteady, 0) * steady
		+ carry * (1 - 0.8 * aim)
	-- Aimed, the drift is a tiny wander of the sights instead of the whole gun.
	local wander = aim * (0.0011 + 0.007 * (unsteady - 1))
	return CFrame.new(offset)
		* CFrame.Angles(
			turn.X * steady + breath * wander,
			turn.Y * steady + drift * wander,
			(turn.Z + side * 0.4) * steady
		)
end

return Sway
