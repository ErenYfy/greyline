--!strict
local harness = require("./harness")
local Ease = harness.shared("Core/Ease")
local RateLimiter = harness.shared("Core/RateLimiter")
local Spring = harness.shared("Core/Spring")
local Validate = harness.shared("Core/Validate")
local SpeedGuard = harness.shared("SpeedGuard")
local Movement = harness.shared("Movement")
local Vector3 = harness.Vector3

return {
	["springs settle on their target"] = function()
		for _, damping in { 1, 0.5 } do
			local spring = Spring.new(0, 12, damping)
			spring.target = 3
			for _ = 1, 240 do
				spring:step(1 / 60)
			end
			harness.near(spring.position, 3, 1e-3)
		end
	end,
	["springs move the same at 30 and 240 frames a second"] = function()
		for _, damping in { 1, 0.6 } do
			local slow, fast = Spring.new(0, 14, damping), Spring.new(0, 14, damping)
			slow:push(5)
			fast:push(5)
			for _ = 1, 6 do
				slow:step(1 / 30)
			end
			for _ = 1, 48 do
				fast:step(1 / 240)
			end
			harness.near(slow.position, fast.position, 1e-6)
			harness.near(slow.velocity, fast.velocity, 1e-5)
		end
	end,
	["a two second freeze doesn't throw a spring away"] = function()
		local spring = Spring.new(Vector3.zero, 25, 0.5)
		spring:push(Vector3.new(4, 0, 0))
		assert(spring:step(2).Magnitude < 0.01)
	end,
	["ramps stay inside 0 to 1"] = function()
		assert(Ease.ramp(-1, 0, 1) == 0 and Ease.ramp(5, 0, 1) == 1)
		harness.near(Ease.window(0.5, 0, 0.2, 0.8, 1), 1, 1e-9)
		assert(Ease.approach(0.9, 1, 0.5) == 1 and Ease.approach(0.1, 0, 0.5) == 0)
	end,
	["validation refuses broken numbers and vectors"] = function()
		local nan = 0 / 0
		assert(not Validate.number(nan, 0, 1) and not Validate.number(math.huge, 0, 1))
		assert(not Validate.number("1", 0, 1) and Validate.number(0.5, 0, 1))
		assert(not Validate.integer(1.5, 0, 3) and Validate.integer(2, 0, 3))
		assert(not Validate.position(Vector3.new(nan, 0, 0), Vector3.zero, 10))
		assert(not Validate.position(Vector3.new(11, 0, 0), Vector3.zero, 10))
		assert(Validate.position(Vector3.new(9, 0, 0), Vector3.zero, 10))
		assert(not Validate.position(nil, Vector3.zero, 10))
		assert(not Validate.direction(Vector3.new(0, 0, 5)) and Validate.direction(Vector3.new(0, 0, -1)))
		assert(not Validate.direction(Vector3.new(nan, nan, nan)))
	end,
	["the rate limiter lets a burst through, then the steady rate"] = function()
		local limiter = RateLimiter.new(10, 3)
		local allowed = 0
		for i = 0, 99 do
			if limiter:allow("a", i / 100) then
				allowed += 1
			end
		end
		assert(allowed >= 11 and allowed <= 13, `{allowed} let through`)
		assert(limiter:allow("b", 0), "players don't share a limit")
	end,
	["sprinting never trips the speed check, even with lag"] = function()
		local guard = SpeedGuard.new()
		local x = 0
		for i = 1, 200 do
			-- The connection freezes now and then and catches up at once.
			if i % 20 > 1 then
				x = i * 0.25 * Movement.SPRINT
			end
			assert(
				SpeedGuard.check(guard, Vector3.new(x, 0, 0), i * 0.25, Movement.SPRINT) == nil,
				`step {i}`
			)
		end
	end,
	["double speed and teleports get put back"] = function()
		local guard = SpeedGuard.new()
		local caught = false
		for i = 1, 20 do
			local at = Vector3.new(i * 0.25 * Movement.SPRINT * 2, 0, 0)
			caught = caught or SpeedGuard.check(guard, at, i * 0.25, Movement.SPRINT) ~= nil
		end
		assert(caught, "double speed")
		guard = SpeedGuard.new()
		SpeedGuard.check(guard, Vector3.zero, 0, Movement.SPRINT)
		local back = SpeedGuard.check(guard, Vector3.new(300, 0, 0), 0.25, Movement.SPRINT)
		assert(back ~= nil and back.Magnitude < 1, "teleport")
	end,
	["jumps and falls are fine, flying and hanging in the air aren't"] = function()
		local function try(height: (t: number) -> number, seconds: number): any
			local guard = SpeedGuard.new()
			SpeedGuard.reset(guard, Vector3.new(0, 3, 0), 0)
			for i = 1, seconds * 4 do
				local at = Vector3.new(0, height(i * 0.25), 0)
				local back = SpeedGuard.check(guard, at, i * 0.25, Movement.SPRINT)
					or SpeedGuard.air(guard, at, i * 0.25, at.Y <= 3)
				if back then
					return back
				end
			end
			return nil
		end
		assert(try(function(t: number): number
			return math.max(3, 3 + Movement.JUMP * t - 98 * t * t)
		end, 3) == nil, "a jump")
		assert(try(function(t: number): number
			return math.max(-500, 3.1 - 98 * t * t)
		end, 2) == nil, "a long fall")
		local up = try(function(t: number): number
			return 3 + t * 16
		end, 3)
		assert(up and up.Y <= 3.1, "flying up")
		assert(
			try(function(): number
				return 40
			end, 3),
			"hanging in the air"
		)
	end,
	["being moved by the server isn't cheating"] = function()
		local guard = SpeedGuard.new()
		SpeedGuard.check(guard, Vector3.zero, 0, Movement.SPRINT)
		SpeedGuard.reset(guard, Vector3.new(900, 0, 0), 0.2)
		assert(SpeedGuard.check(guard, Vector3.new(902, 0, 0), 0.4, Movement.SPRINT) == nil)
	end,
}
