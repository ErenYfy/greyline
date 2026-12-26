--!strict
-- Being found by a drifter is bad, but there is always time to do something.
local fights = require("./fights")

local TIMES = 40

return {
	["a drifter lets a second go by, and his first round never hits"] = function()
		for _, danger in { 0.2, 0.9 } do
			for seed = 1, TIMES do
				local duel = fights.duel("drifter", danger, 45, 0, seed)
				assert(duel.warned > 1, `{duel.gun} after {duel.warned}s`)
				assert(duel.missed > 0.5, `{duel.gun} hit {duel.missed}s after its first round`)
			end
		end
	end,
	["hardly anyone is dead within a second, but standing there does kill"] = function()
		for _, danger in { 0.2, 0.5, 0.9 } do
			local quick, alive = 0, 0
			for seed = 1, TIMES do
				local duel = fights.duel("drifter", danger, 45, 0, seed)
				quick += if not duel.alive and duel.survived < 1 then 1 else 0
				alive += if duel.alive then 1 else 0
			end
			assert(quick <= TIMES * 0.15, `{quick} of {TIMES} within a second`)
			assert(alive <= TIMES * 0.3, `{alive} of {TIMES} never fell`)
		end
	end,
}
