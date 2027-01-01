--!strict
-- The player's own steps: when each foot lands, and what the head does with it.
-- The camera, the gun and the sound of the boots all go by the same steps.
local Spring = require("../Core/Spring")
local WorldSounds = require("../WorldSounds")
local Ailing = require("./Ailing")

export type Tread = {
	phase: number, -- steps taken; a foot lands at every whole number
	steps: number,
	wont: number, -- 0 to 1, how used they are to limping
	lame: number, -- -1 to 1, which leg is bad and how much; see View/Ailing
	pace: number, -- 0 standing, about 0.6 walking, 1 running
	fell: number, -- studs per second downwards while in the air
	dip: Spring.Spring<number>, -- knees giving in on a landing
	lean: Spring.Spring<Vector3>, -- x: into a turn, z: into speeding up
	last: Vector3,
	tip: number, -- radians on top, for what isn't walking: getting over a wall
	roll: number,
}

export type Head = {
	offset: Vector3, -- studs, right and up
	pitch: number, -- radians, up
	roll: number,
}

local Tread = {}

local STILL = 0.6 -- studs per second
local FIRST = 0.55 -- of a step is done when somebody sets off, so the first one comes soon
local FAST = 18 -- studs per second that count as a full run
local HARD = 9 -- studs per second a landing starts to be felt at
local WORST = 40
local GIVE = 0.55 -- how much of the fall the knees take
local EASES = 5 -- how quickly a limp comes and goes
local WONT, LEAVES = 12, 0.45 -- after about so many seconds of limping the view swings only this much: long rocking makes people sick
local LURCH = { down = 0.27, side = 0.13, pitch = 1.5, roll = 2.6 } -- over the bad leg: studs and degrees
local PUSH = 60 -- studs per second squared that lean the head all the way

function Tread.new(): Tread
	return {
		phase = FIRST,
		steps = 0,
		wont = 0,
		lame = 0,
		pace = 0,
		fell = 0,
		dip = Spring.new(0, 13, 0.75),
		lean = Spring.new(Vector3.zero, 9, 0.9),
		last = Vector3.zero,
		tip = 0,
		roll = 0,
	}
end

-- `velocity` is seen from the body: x to the right, z backwards. `limp` is which
-- leg is bad.
function Tread.step(self: Tread, velocity: Vector3, grounded: boolean, dt: number, limp: number?)
	dt = math.clamp(dt, 1e-4, 0.1)
	local bad = limp or 0
	self.lame += (bad - self.lame) * (1 - math.exp(-dt * EASES))
	if math.abs(self.lame - bad) < 0.01 then
		self.lame = bad
	end
	local speed = math.sqrt(velocity.X ^ 2 + velocity.Z ^ 2)
	local walks = grounded and speed > STILL
	self.pace += ((if walks then math.min(1, speed / FAST) else 0) - self.pace) * (1 - math.exp(-dt * 8))
	if walks then
		local before = math.floor(self.phase)
		self.wont += ((if bad == 0 then 0 else 1) - self.wont) * (1 - math.exp(-dt / WONT))
		-- Off a bad leg quickly, and a long time on the other one.
		self.phase += speed * dt / WorldSounds.stride(speed) * Ailing.hurry(self.lame, Tread.side(self))
		self.steps += math.floor(self.phase) - before
	elseif self.pace < 0.03 then
		self.phase = math.floor(self.phase) + FIRST
	end

	if grounded then
		if self.fell > HARD then
			self.dip:push(-math.min(self.fell, WORST) * GIVE)
		end
		self.fell = 0
	else
		self.fell = math.max(0, -velocity.Y)
	end
	self.dip:step(dt)

	local gain = (velocity - self.last) / dt
	self.last = velocity
	self.lean.target = if grounded
		then Vector3.new(math.clamp(gain.X / PUSH, -1, 1), 0, math.clamp(gain.Z / PUSH, -1, 1))
		else Vector3.zero
	self.lean:step(dt)
end

-- 1 when a foot lands, 0 in the middle of the step. `late` is for things that
-- follow the body a little behind it, in steps.
function Tread.weight(self: Tread, late: number?): number
	return 0.5 + 0.5 * math.cos((self.phase - (late or 0)) * 2 * math.pi)
end

-- Which foot carries: 1 right, -1 left, and all between.
function Tread.side(self: Tread, late: number?): number
	return math.sin((self.phase - (late or 0)) * math.pi)
end

-- How much of them is on the bad leg right now, 0 to 1.
function Tread.bad(self: Tread, late: number?): number
	return Ailing.load(self.lame, Tread.side(self, late))
end

-- Whether the foot that landed last is the right one.
function Tread.right(self: Tread): boolean
	return math.floor(self.phase) % 2 == 0
end

-- The steps for whatever else goes by them.
function Tread.beat(self: Tread): { weight: number, side: number, pace: number }
	return { weight = Tread.weight(self, 0.08), side = Tread.side(self), pace = self.pace }
end

-- With the sights up the head is held still, as well as that goes.
-- `share` is how much of it the player wants to see, 0 to 1. Knees give in all the same.
function Tread.head(self: Tread, aim: number, share: number?): Head
	local steady = (1 - 0.7 * aim) * (share or 1)
	local walk = self.pace ^ 1.4 * steady
	local lean = self.lean.position
	-- Over the bad leg the body sinks and tips to that side, and hurries on.
	local lurch = Tread.bad(self, 0.04) * math.min(1, self.pace * 2) * (1 - 0.55 * aim) * (share or 1)
	lurch *= 1 - (1 - LEAVES) * self.wont
	local way = math.sign(self.lame)
	return {
		offset = Vector3.new(
			Tread.side(self) * 0.07 * walk + way * LURCH.side * lurch,
			-Tread.weight(self, 0.08) * 0.17 * walk + math.max(self.dip.position, -0.9) - LURCH.down * lurch,
			0
		),
		pitch = self.tip + math.rad(
			-Tread.weight(self, 0.12) * 0.55 * walk
				+ self.dip.position * 5 * steady
				+ lean.Z * 0.9 * steady
				- LURCH.pitch * lurch
		),
		roll = self.roll + math.rad(
			-Tread.side(self, 0.05) * 0.5 * walk - lean.X * 1.1 * steady - way * LURCH.roll * lurch
		),
	}
end

return Tread
