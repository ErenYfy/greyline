--!strict
-- What comes round for every player is spread over the frames.
local Server = require("./server")

local function times(count: number): ({ number }, number, number)
	local world = Server.new()
	world.frame = 1 / 20
	local everybody, had, passed, now, most = {}, {}, 0, 0, 0
	for i = 1, count do
		everybody[i], had[i] = { number = i }, 0
	end
	local frame = -1
	world.load("Turns").every(0.5, function()
		return everybody
	end, function(one: any, seconds: number)
		had[one.number] += 1
		passed += seconds
		now = if frame == world.now then now + 1 else 1
		frame, most = world.now, math.max(most, now)
	end)
	world.pass(10)
	return had, most, passed
end

return {
	["Everybody gets a turn about twice a second, never all in one frame"] = function()
		local had, most, passed = times(12)
		for _, turns in had do
			assert(turns >= 19 and turns <= 21, `{turns} turns`)
		end
		assert(most <= 2, `{most} in one frame`)
		assert(math.abs(passed - 120) < 8, `{passed} seconds for twelve people in ten`)
	end,
	["One alone, and nobody at all"] = function()
		local had = times(1)
		assert(had[1] >= 19 and had[1] <= 21)
		times(0)
	end,
}
