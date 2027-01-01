--!strict
-- The lamps of the hideout, all burning: enough to see by, and not so much that
-- the walls turn pure white, as in the first pictures from Studio.
local harness = require("./harness")

local Cellar = harness.shared("Hideout/Cellar")
local Glow = harness.shared("Hideout/Glow")
local Hideout = harness.shared("Hideout")
local Place = harness.shared("Hideout/Place")

local function lamps(level: number?): { any }
	local levels = {}
	for _, room in Hideout.list do
		levels[room.id] = math.min(level or math.huge, #room.steps)
	end
	local parts = { Place.shell(Place.stage(levels), true) }
	for _, room in Hideout.list do
		table.insert(
			parts,
			Place.room(room.id, levels[room.id], nil, Cellar.needs(room.id, levels[room.id]) ~= nil)
		)
	end
	local list = {}
	for _, part in parts do
		for name, sketch in { main = part.main, lid = part.lid, near = part.near, fire = part.fire } do
			for _, light in sketch.lights do
				table.insert(list, {
					at = light.at,
					range = light.range,
					bright = light.bright,
					fire = name == "fire",
				})
			end
		end
	end
	return list
end

return {
	["no station is too bright or too dark, however much is built"] = function()
		for _, level in { 1, 2, 9 } do
			local list = lamps(level)
			local shares = Glow.shares(list)
			for _, spot in Place.spots do
				local _, deep = Place.size(spot)
				local x, z = Place.at(spot, 0, deep / 2)
				local all = Glow.sum(list, shares, { x, spot.y + 3, z })
				assert(all > 0.2 and all < 2.4, `{spot.id} at level {level}: {all}`)
			end
		end
	end,
}
