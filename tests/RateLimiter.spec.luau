--!strict
local RateLimiter = require("../src/server/RateLimiter")
local T = require("./TestKit")

return {
	{
		name = "allows a burst then refills over time",
		run = function()
			local now = 0
			local limiter = RateLimiter.new(2, 3, function()
				return now
			end)
			for i = 1, 3 do
				T.truthy(limiter:check("p"), `burst {i}`)
			end
			T.falsy(limiter:check("p"), "over burst")
			now = 0.5 -- refills 1 token
			T.truthy(limiter:check("p"), "after refill")
			T.falsy(limiter:check("p"), "empty again")
		end,
	},
	{
		name = "keys are independent and can be forgotten",
		run = function()
			local limiter = RateLimiter.new(1, 1, function()
				return 0
			end)
			T.truthy(limiter:check("a"))
			T.falsy(limiter:check("a"))
			T.truthy(limiter:check("b"), "other key")
			limiter:forget("a")
			T.truthy(limiter:check("a"), "fresh after forget")
		end,
	},
}
