--!strict
-- The gun's small movements: trailing behind a turn, bobbing with each step and
-- breathing. Everything gets smaller as the sights come up.
local Spring = require("../Core/Spring")
local Tread = require("./Tread")

export type Sway = {
	last: CFrame?,
	turn: Spring.Spring<Vector3>,
	carry: Spring.Spring<Vector3>,
	clock: number,
	own: Tread.Tread, -- steps of its own where nobody counts them
}

local Sway = {}

local MAX_TURN = math.rad(5)
local AIMED = 0.7 -- how much of it goes away with the sights up
local TURN, CARRY = 13, 10 -- how quickly the usual rifle follows

-- How much gun there is to move, 1 for the usual rifle. What takes longer to
-- bring up also trails further behind and is harder to hold still.
local USUAL = 0.242 -- seconds to bring up its sights
function Sway.heft(aimTime: number): number
	return math.clamp(aimTime / USUAL, 0.6, 2.2)
end

function Sway.new(): Sway
	return {
		last = nil,
		turn = Spring.new(Vector3.zero, TURN, 0.75),
		carry = Spring.new(Vector3.zero, CARRY, 0.8),
		clock = 0,
		own = Tread.new(),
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
	shake: number?, -- 1 for steady hands, more with wounded arms
	tread: Tread.Tread?, -- the steps the camera and the boots go by
	heft: number?, -- see above
	still: number? -- what is left of the sights wandering, see Guns/Steady
): CFrame
	dt = math.clamp(dt, 1e-4, 0.1)
	local unsteady = shake or 1
	local heavy = heft or 1
	self.turn.speed, self.carry.speed = TURN / heavy ^ 0.6, CARRY / heavy ^ 0.6
	self.clock += dt
	local pitch, yaw = 0, 0
	if self.last then
		local change = self.last:Inverse() * look
		pitch, yaw = change:ToOrientation()
	end
	self.last = look
	-- Trailing depends on turning speed, so it looks the same at any frame rate.
	local rate = 0.022 * heavy ^ 0.5 / dt
	self.turn.target = Vector3.new(limit(-pitch * rate), limit(-yaw * rate), limit(-yaw * rate * 0.8))
	local turn = self.turn:step(dt)

	local moving = look:VectorToObjectSpace(velocity)
	self.carry.target = Vector3.new(
		math.clamp(-moving.X * 0.0035, -0.07, 0.07),
		math.clamp(-velocity.Y * 0.004, -0.12, 0.12),
		math.clamp(-moving.Z * 0.002, -0.05, 0.05)
	)
	local carry = self.carry:step(dt)

	if tread == nil then
		Tread.step(self.own, moving, grounded, dt)
	end
	local steps = tread or self.own
	-- The gun hangs in the arms, so it follows each step a little late.
	local swing = steps.pace * (0.05 + 0.06 * sprint)
	local side, up = Tread.side(steps, 0.14) * swing, -Tread.weight(steps, 0.2) * swing * 0.9
	up -= Tread.bad(steps, 0.16) * math.min(1, steps.pace * 2) * 0.05 -- a limp goes into the arms too
	up += math.max(steps.dip.position, -0.6) * 0.22

	local breath = math.sin(self.clock * 1.5)
	-- Never the same round twice, or one could wait for it.
	local drift = math.sin(self.clock * 0.83 + 1) * 0.75 + math.sin(self.clock * 2.17) * 0.25
	local steady = 1 - AIMED * aim
	local offset = Vector3.new(side + drift * 0.004 * unsteady, up + breath * 0.006 * unsteady, 0) * steady
		+ carry * (1 - 0.8 * aim)
	-- Aimed, the drift is a tiny wander of the sights instead of the whole gun.
	local wander = aim * (0.0019 * heavy + 0.007 * (unsteady - 1)) * (still or 1)
	return CFrame.new(offset)
		* CFrame.Angles(
			turn.X * steady + breath * wander,
			turn.Y * steady + drift * wander,
			(turn.Z + side * 0.4) * steady
		)
end

return Sway
