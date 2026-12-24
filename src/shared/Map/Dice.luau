--!strict
-- Random numbers that come out the same every time, for scattering dirt, weeds
-- and clutter: the same seed always gives the same map.
export type Dice = {
	between: (low: number, high: number) -> number,
	pick: <T>(list: { T }) -> T,
}

local function dice(seed: number): Dice
	local state = seed * 7919 % 2147483647
	local function roll(): number
		state = state * 48271 % 2147483647
		return state / 2147483647
	end
	for _ = 1, 3 do
		roll() -- small seeds start out alike
	end
	return {
		between = function(low, high)
			return low + (high - low) * roll()
		end,
		pick = function(list)
			return list[math.floor(roll() * #list) + 1]
		end,
	}
end

return dice
