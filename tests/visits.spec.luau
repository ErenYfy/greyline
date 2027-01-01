-- Enemies who come past somebody who has had no company for too long.
local arena = require("./arena")
local harness = require("./harness")

local Visits = harness.shared("Ai/Visits")
local Vector3 = harness.Vector3

return {
	["it takes two to three and a half minutes without anybody"] = function()
		local random = arena.random(3)
		for _ = 1, 200 do
			local wait = Visits.wait(100, random)
			assert(not Visits.due(wait, 219) and Visits.due(wait, 311))
			wait.near = 300
			assert(not Visits.due(wait, 411), "somebody was there a moment ago")
		end
	end,
	["the nearest group comes, not one that is there already or at the other end"] = function()
		local function at(x: number, size: number)
			return { at = Vector3.new(x, 0, 0), size = size }
		end
		local player = Vector3.new(0, 0, 0)
		assert(Visits.pick({ at(60, 2), at(200, 2), at(150, 3) }, player) == 3)
		assert(Visits.pick({ at(150, 1), at(200, 2) }, player) == 2, "two before one")
		assert(Visits.pick({ at(60, 2), at(500, 2) }, player) == nil)
	end,
	["they pass beside the player, never through him and not two floors up"] = function()
		local player = Vector3.new(0, 5, 0)
		local places = {
			Vector3.new(8, 5, 0),
			Vector3.new(40, 5, 0),
			Vector3.new(0, 30, 45),
			Vector3.new(0, 5, 120),
		}
		for _ = 1, 20 do
			assert(Visits.past(places, player, arena.random(2)) == places[2])
		end
		assert(Visits.past({ places[1] }, player, arena.random(2)) == nil)
	end,
}
