--!strict
-- For a longer hunt raise PLAYERS and SECONDS and try other seeds.
local journey = require("./journey")

local PLAYERS, SECONDS = 6, 70

return {
	["from the first login into raids and back, nothing gets lost, doubled or stuck"] = function()
		local game = journey.new(PLAYERS, 11)
		local steps = SECONDS * 20
		for i = 1, steps do
			game:step()
			if i % 20 == 0 then
				game:check()
			end
			if i % (steps // 4) == 0 then
				game:crash(1 + i % PLAYERS)
			end
		end
		assert((game.done["trips to a raid"] or 0) >= 2, "nobody went into a raid")
	end,
	["the same while the stores are slow and fail"] = function()
		local game = journey.new(5, 304, true)
		local steps = SECONDS * 20
		for i = 1, steps do
			game:step()
			if i % 20 == 0 then
				game:check()
			end
		end
		assert((game.done["trips to a raid"] or 0) >= 2, "nobody went into a raid")
	end,
}
