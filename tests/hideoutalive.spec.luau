local harness = require("./harness")
local Alive = harness.shared("Hideout/Alive")

return {
	["lamps stutter when the power goes and are out after half a second"] = function()
		local low, high = 1, 0
		for i = 0, 49 do
			local share = Alive.lamp(i / 100, 0, 0.3, false)
			assert(share > 0 and share < 1)
			low, high = math.min(low, share), math.max(high, share)
		end
		assert(high > low, "it only dims")
		assert(Alive.lamp(0.5, 0, 0.3, false) == 0 and Alive.lamp(1e9, 2, 0.3, false) == 0)
		assert(Alive.settled(0.51, false))
	end,
	["the rooms light up one after the other, the generator's first"] = function()
		local near, far = Alive.delay(0), Alive.delay(60)
		assert(near == 0 and far > 1 and Alive.delay(1000) < 3)
		assert(Alive.lamp(0.1, near, 0.3, true) > 0 and Alive.lamp(0.1, far, 0.3, true) == 0)
		assert(Alive.lamp(far + 0.8, far, 0.3, true) == 1)
		assert(not Alive.settled(Alive.delay(1000) + 0.5, true) and Alive.lamp(math.huge, 2, 0.3, true) == 1)
	end,
	["fires waver and never go out, the fan starts and stops slowly"] = function()
		for i = 1, 500 do
			local share = Alive.fire(i * 0.07, 0.4)
			assert(share > 0.8 and share < 1.2, share)
		end
		local speed = 0
		for _ = 1, 60 do
			speed = Alive.turn(speed, 1 / 60, true)
		end
		assert(speed > 1 and speed < 6, speed)
		for _ = 1, 60 * 15 do
			speed = Alive.turn(speed, 1 / 60, false)
		end
		assert(speed < 0.1, speed)
		assert(Alive.turn(0, math.huge, true) > 5)
	end,
}
