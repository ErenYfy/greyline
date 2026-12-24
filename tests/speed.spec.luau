--!strict
-- What a slow screen gives up, and when.
local harness = require("./harness")
local Speed = harness.shared("Speed")

local function run(meter: any, rate: number, seconds: number): number
	local changes = 0
	for _ = 1, math.ceil(rate * seconds) do
		if Speed.step(meter, 1 / rate) then
			changes += 1
		end
	end
	return changes
end

return {
	["a slow screen goes down, a fast one up, and neither flickers"] = function()
		local meter = Speed.meter(3)
		run(meter, 25, 5)
		assert(meter.level == 2, "still drawing too much")
		run(meter, 25, 20)
		assert(meter.level == 1)
		-- It runs well now, but going up straight away would only make it slow again.
		run(meter, 60, 60)
		assert(meter.level == 1, "up too soon")
		run(meter, 60, 100)
		assert(meter.level >= 2, "never up again")
		assert(run(Speed.meter(3), 48, 300) == 0, "changes for no reason")
	end,
	["loading is not a slow screen"] = function()
		local meter = Speed.meter(3)
		for _ = 1, 20 do
			Speed.step(meter, 1.5)
		end
		assert(meter.level == 3)
	end,
	["each level draws no less than the one below"] = function()
		for i = 2, #Speed.LEVELS do
			for name, value in Speed.LEVELS[i] do
				local below = Speed.LEVELS[i - 1][name]
				assert(if name == "pixels" then value <= below else value >= below, name)
			end
		end
	end,
	["particles get fewer, but never none, and smoke to hide in stays"] = function()
		assert(Speed.count(10, 0.3) == 3 and Speed.count(1, 0.3) == 1 and Speed.count(10, 0.3, true) == 10)
	end,
	["a scope brings small pieces back"] = function()
		assert(Speed.seen(0.2, 10, 70, 2.5))
		assert(not Speed.seen(0.2, 200, 70, 2.5))
		assert(Speed.seen(0.2, 200, 10, 2.5))
		assert(Speed.seen(2, 300, 70, Speed.LEVELS[1].pixels), "a chest disappears on phones")
	end,
}
