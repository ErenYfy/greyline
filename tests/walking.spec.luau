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
	["a sharp turn costs a run its speed, a gentle one nothing"] = function()
		-- Turns by so many degrees at so many a second, and says how slow it got
		-- and how far the body was behind the turn at most.
		local function turn(degrees: number, rate: number, dt: number, load: number?): (number, number)
			local now, slowest, behind = AHEAD * Movement.SPRINT, math.huge, 0
			for i = 1, (degrees / rate + 1) / dt do
				local a = math.rad(math.min(degrees, i * dt * rate))
				local wanted = Vector3.new(math.sin(a), 0, -math.cos(a)) * Movement.SPRINT
				now = Movement.glide(now, wanted, true, load or 0, dt)
				slowest = math.min(slowest, now.Magnitude)
				behind = math.max(behind, math.deg(math.acos(math.clamp(now.Unit:Dot(wanted.Unit), -1, 1))))
				assert(now.Magnitude <= Movement.SPRINT + 0.01)
			end
			near(
				now.Unit:Dot(Vector3.new(math.sin(math.rad(degrees)), 0, -math.cos(math.rad(degrees)))),
				1,
				0.01
			)
			return slowest, behind
		end
		for _, dt in { 1 / 30, 1 / 60, 1 / 144 } do
			assert(turn(90, 30, dt) > 17, "a bend in the road")
			near((turn(90, 120, dt)), 15.3, 0.6, "round a corner")
			near((turn(90, 1000, dt)), 9.5, 1, "a sharp corner")
			near((turn(45, 1000, dt)), 14, 1, "half of one")
			assert(turn(170, 1000, dt) < Movement.WALK, "nearly round")
			local _, behind = turn(90, 90, dt)
			assert(behind < 25, `slides {behind} degrees`)
		end
		assert(turn(90, 120, 1 / 60, 1) < turn(90, 120, 1 / 60), "with a full load")
	end,
	["a hard landing costs speed for a moment, longer with a load"] = function()
		assert(Movement.land(8, 1) == 0, "a kerb")
		local jump, drop = Movement.land(Movement.JUMP, 0), Movement.land(50, 0)
		assert(jump > 0.1 and jump < 0.25 and drop > 0.5, `{jump} {drop}`)
		assert(Movement.land(50, 1) > drop and Movement.land(1000, 1) < 1, "never stuck")
		local function time(load: number): number
			local lost, took = Movement.land(50, load), 0
			while lost > 0 do
				lost = Movement.steadied(lost, load, 1 / 60)
				took += 1 / 60
			end
			return took
		end
		assert(time(0) > 0.6 and time(0) < 1.2 and time(1) > time(0) * 1.5)
	end,
	["the wheel sets the pace, from a creep to the usual walk"] = function()
		local pace, clicks = 1, 0
		while pace > Movement.PACE_LEAST do
			local slower = Movement.paced(pace, -1)
			assert(slower < pace)
			assert(
				Movement.speed("stand", false, 0, nil, slower) < Movement.speed("stand", false, 0, nil, pace)
			)
			pace, clicks = slower, clicks + 1
		end
		assert(clicks == 7 and Movement.paced(pace, -1) == pace and Movement.paced(1, 1) == 1)
		for _ = 1, 7 do
			pace = Movement.paced(pace, 1)
		end
		assert(pace == 1, "and back, exactly")
		assert(Movement.speed("stand", true, 0, nil, 0.3) == Movement.SPRINT, "a run is a run")
		assert(Movement.speed("prone", false, 0, nil, 0.3) == Movement.PRONE)
		-- The server lets everybody go at the full walk, so no pace is ever too fast.
		assert(Movement.speed("stand", false, 0, nil, 1) == Movement.limit("stand", false))
	end,
	["steps get quieter with every bit less of speed, without a jump"] = function()
		for _, crouched in { false, true } do
			local volume, reach = 0, 0
			for speed = 1.5, if crouched then 9 else Movement.SPRINT, 0.1 do
				local v, r = WorldSounds.step(speed, crouched)
				assert(v > volume and r > reach, `{speed}`)
				assert(speed < 1.6 or (r < reach * 1.12 and v < volume * 1.12), `{speed} is a jump`)
				local loaded, further = WorldSounds.step(speed, crouched, 1)
				assert(loaded > v and further > r and further < r * 1.3)
				volume, reach = v, r
			end
		end
		local _, creep = WorldSounds.step(Movement.WALK * Movement.PACE_LEAST, false)
		local _, walk = WorldSounds.step(Movement.WALK, false)
		local _, low = WorldSounds.step(Movement.CROUCH * Movement.PACE_LEAST, true)
		assert(creep < walk / 4 and low < creep, `{creep} {walk} {low}`)
	end,
	["a load slows the body and takes from the jump"] = function()
		assert(
			Movement.slowness(0) == 1 and Movement.slowness(1) == 1.6 and Movement.jump(0) == Movement.JUMP
		)
		local height = (Movement.jump(1) / Movement.JUMP) ^ 2
		assert(height > 0.5 and height < 0.7)
	end,
	["nobody stands up into a ceiling"] = function()
		assert(Movement.fits(20) == 0 and Movement.fits(5.4) == 0)
		assert(Movement.fits(5.3) == Movement.CROUCH_STEP, "the server takes no less")
		assert(Movement.fits(4.6) == 0.75 and Movement.fits(4.7) == 0.5)
		assert(Movement.fits(3.86) and Movement.fits(3.5) == nil, "only lying")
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
