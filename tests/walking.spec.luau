--!strict
-- Setting off, stopping and turning with the weight of a body, and the steps
-- that the camera, the gun and the boots share.
local harness = require("./harness")
local near = harness.near
local Vector3 = harness.Vector3
local Movement = harness.shared("Movement")
local Tread = harness.shared("View/Tread")
local WorldSounds = harness.shared("WorldSounds")

local AHEAD = Vector3.new(0, 0, -1)

-- Seconds from one velocity to another.
local function time(from: any, to: any, dt: number, load: number?): number
	local now, took = from, 0
	while (now - to).Magnitude > 0.01 do
		now = Movement.glide(now, to, true, load or 0, dt)
		took += dt
		assert(took < 5, "never gets there")
	end
	return took
end

return {
	["a walk starts and stops quickly, a run takes longer"] = function()
		local still, walk, run = Vector3.zero, AHEAD * Movement.WALK, AHEAD * Movement.SPRINT
		for _, dt in { 1 / 30, 1 / 60, 1 / 144 } do
			near(time(still, walk, dt), 0.37, 0.06, "walk")
			near(time(walk, still, dt), 0.29, 0.06, "stop")
			near(time(still, run, dt), 1.15, 0.12, "run")
			near(time(run, still, dt), 0.47, 0.06, "stop running")
		end
		assert(time(still, run, 1 / 60, 1) > time(still, run, 1 / 60) * 1.4, "with a full load")
	end,
	["turning round goes through a stop"] = function()
		local now, slowest = AHEAD * Movement.WALK, math.huge
		for _ = 1, 60 do
			now = Movement.glide(now, AHEAD * -Movement.WALK, true, 0, 1 / 60)
			slowest = math.min(slowest, now.Magnitude)
		end
		assert(slowest < 1 and now.Z > Movement.WALK - 0.1)
	end,
	["it's slower to the side and backwards, never faster than ahead"] = function()
		near(Movement.askew(0, 1), 1, 1e-6)
		near(Movement.askew(1, 0), Movement.ASKEW, 1e-6)
		near(Movement.askew(0, -1), Movement.BACK, 1e-6)
		near(Movement.askew(0, 0), 1, 1e-6)
		for a = 0, 360, 15 do
			local share = Movement.askew(math.sin(math.rad(a)), math.cos(math.rad(a)))
			assert(share <= 1 and share >= Movement.BACK - 1e-6)
		end
	end,
	["head-on a wall stops, at a slant people slide along it"] = function()
		local wall = Vector3.new(0, 0, 1)
		local function at(degrees: number): any
			local a = math.rad(degrees)
			return Movement.along(Vector3.new(math.sin(a), 0, -math.cos(a)) * 11, wall)
		end
		assert(at(0).Magnitude < 0.01 and at(6).Magnitude < 0.1 and at(15).Magnitude < 0.5)
		near(at(50).X, 11 * math.sin(math.rad(50)), 0.01)
		near(at(50).Z, 0, 1e-4)
		assert(
			at(120) == Vector3.new(math.sin(math.rad(120)), 0, -math.cos(math.rad(120))) * 11,
			"going away"
		)
		local slope = Vector3.new(0, 0.9, 0.43)
		assert(Movement.along(AHEAD * 11, slope) == AHEAD * 11)
	end,
	["steps come as often as they are heard, at any frame rate"] = function()
		for _, dt in { 1 / 30, 1 / 144 } do
			for _, speed in { Movement.WALK, Movement.SPRINT } do
				local t = Tread.new()
				for _ = 1, 10 / dt do
					Tread.step(t, AHEAD * speed, true, dt)
				end
				near(t.steps, 10 * speed / WorldSounds.stride(speed), 1)
			end
		end
	end,
	["the head is lowest around a footfall and still when standing or aiming"] = function()
		local t = Tread.new()
		local low, lowAt, high = 0, 0, -1
		for i = 1, 240 do
			Tread.step(t, AHEAD * Movement.WALK, true, 1 / 120)
			local y = Tread.head(t, 0).offset.Y
			if i > 120 and y < low then
				low, lowAt = y, t.phase % 1
			end
			high = if i > 120 then math.max(high, y) else high
		end
		assert(math.min(lowAt, 1 - lowAt) < 0.15, `lowest at {lowAt}`)
		assert(high - low > 0.05 and high - low < 0.12, `{high - low} studs`)
		local loose, held = math.abs(Tread.head(t, 0).pitch), math.abs(Tread.head(t, 1).pitch)
		assert(held <= loose)
		for _ = 1, 240 do
			Tread.step(t, Vector3.zero, true, 1 / 120)
		end
		assert(Tread.head(t, 0).offset.Magnitude < 0.002)
	end,
	["knees give in after a jump, more after a fall, and come up again"] = function()
		local function land(speed: number): number
			local t = Tread.new()
			Tread.step(t, Vector3.new(0, -speed, 0), false, 1 / 60)
			local low = 0
			for _ = 1, 120 do
				Tread.step(t, Vector3.zero, true, 1 / 60)
				low = math.min(low, Tread.head(t, 0).offset.Y)
			end
			assert(math.abs(Tread.head(t, 0).offset.Y) < 0.01)
			return low
		end
		assert(land(5) > -0.01, "a kerb")
		near(land(Movement.JUMP), -0.42, 0.12)
		assert(land(38) < land(Movement.JUMP) and land(90) >= -1)
	end,
}
