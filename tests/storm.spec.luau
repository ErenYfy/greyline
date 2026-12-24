--!strict
-- For a longer hunt raise SECONDS and try other seeds.
local storm = require("./storm")

local SECONDS = 150

local function run(seed: number, crash: boolean)
	local game = storm.new(6, 3, seed)
	game.lies = 0.1
	game:run(SECONDS, crash)
	local _, wrong = game:finish()
	assert(#wrong == 0, table.concat(wrong, "\n"))
	assert((game.done.buys or 0) > 20 and (game.done.hops or 0) > 5, "hardly anything happened")
end

return {
	["trading while stores fail and servers close"] = function()
		run(102, false)
	end,
	["trading while servers crash"] = function()
		run(203, true)
	end,
}
