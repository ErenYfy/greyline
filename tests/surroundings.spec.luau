--!strict
local harness = require("./harness")
local Surroundings = harness.shared("Surroundings")

-- Distances inside a closed box with the listener in the middle of the floor.
local function box(wide: number, tall: number, roof: boolean): { any }
	local distances = {}
	for i, look in Surroundings.LOOKS do
		local side = math.max(math.abs(look.x), math.abs(look.z))
		local toWall = if side > 0 then wide / 2 / side else math.huge
		local toRoof = if roof then tall / look.y else math.huge
		local nearest = math.min(toWall, toRoof)
		-- Without a roof, looks that climb over the wall see the sky.
		if not roof and nearest * look.y > tall then
			nearest = math.huge
		end
		distances[i] = if nearest <= Surroundings.REACH then nearest else false
	end
	return distances
end

return {
	["there is no echo outside, not even between houses"] = function()
		assert(Surroundings.judge(box(400, 0, false)) == "open")
		assert(Surroundings.judge(box(30, 25, false)) == "open")
	end,
	["a shot between houses comes back from them, in a field it rolls away"] = function()
		assert(Surroundings.tail(box(30, 25, false)) == "street")
		assert(Surroundings.tail(box(400, 0, false)) == "open")
		assert(Surroundings.tail(box(16, 7, true)) == "room")
	end,
	["a room echoes a little and a factory hall more"] = function()
		assert(Surroundings.judge(box(16, 7, true)) == "room")
		assert(Surroundings.judge(box(90, 30, true)) == "hall")
	end,
}
