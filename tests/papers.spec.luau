--!strict
-- The papers of the shooting range: what a hit counts, what the screen says, and that
-- every one can be seen from the bench.
local harness = require("./harness")
local Papers = harness.shared("Hideout/Papers")
local Place = harness.shared("Hideout/Place")
local Walk = harness.shared("Hideout/Walk")

return {
	["a hit counts by its ring"] = function()
		assert(Papers.score({ x = 0, y = 0 }) == 10)
		assert(Papers.score({ x = Papers.RING * 1.5, y = 0 }) == 9)
		assert(Papers.score({ x = 0, y = -Papers.RING * 9.5 }) == 1)
		assert(Papers.score({ x = 0.99, y = 1.2 }) == 0)
	end,
	["hits close in time on one paper are a group, and the screen says how tight"] = function()
		local group = Papers.add(nil, 1, { x = 0, y = 0 }, 0)
		assert(Papers.words(group)[2] == "1 hit" and Papers.words(group)[4] == "")
		group = Papers.add(group, 1, { x = 0.3, y = 0.4 }, 1)
		local words = Papers.words(group)
		assert(
			words[1] == "5 m" and words[2] == "2 hits" and words[4] == "14 cm apart",
			table.concat(words, ", ")
		)
		assert(#Papers.add(group, 2, { x = 0, y = 0 }, 1.1).hits == 1, "another paper")
		assert(#Papers.add(group, 1, { x = 0, y = 0 }, 9).hits == 1, "after a pause")
	end,
	["nothing stands between the bench and a paper, and the switch is in reach"] = function()
		for level = 1, 3 do
			local solids = Walk.solids({ Place.shell(1), Place.room("range", level) })
			assert(Walk.free(solids, Papers.STAND, Papers.MIDDLE), `level {level}: no room behind the bench`)
			for i, paper in Papers.list do
				if paper.level > level then
					continue
				end
				for _, side in { -0.7, 0, 0.7 } do
					for x = Place.RANGE.from + 8.2, paper.x - 0.5, 0.25 do
						local share = (x - Papers.STAND) / (paper.x - Papers.STAND)
						local z = Papers.MIDDLE + (paper.z + side - Papers.MIDDLE) * share
						local y = Walk.EYE - 0.4 + (paper.high - Walk.EYE + 0.4) * share
						for _, it in solids do
							local dx, dz = x - it.x, z - it.z
							local lx, lz = dx * it.cos - dz * it.sin, dx * it.sin + dz * it.cos
							local hit = math.abs(lx) < it.w
								and math.abs(lz) < it.d
								and y > it.low
								and y < it.high
							assert(not hit, `level {level}: paper {i} is hidden at {x}`)
						end
					end
				end
			end
			assert(Walk.free(solids, Papers.SWITCH.x, Papers.SWITCH.z - 2.2), "the switch is blocked")
		end
		assert(Papers.atSwitch(Papers.SWITCH.x, Papers.SWITCH.z - 2, 180))
		assert(not Papers.atSwitch(Papers.SWITCH.x, Papers.SWITCH.z - 2, -90), "without looking at it")
		assert(not Papers.atSwitch(Papers.STAND, -3, 180), "from the other wall")
	end,
}
