--!strict
local Grid = require("../src/shared/Grid")
local T = require("./TestKit")

local function item(uid: string, defId: string)
	return { uid = uid, defId = defId, stack = 1, foundInRaid = false }
end

return {
	{
		name = "places and blocks overlapping items",
		run = function()
			local g = Grid.new(10, 10)
			T.truthy(
				Grid.place(g, item("a", "ar556_sentry"), { x = 0, y = 0, rotated = false }),
				"first place"
			)
			T.falsy(Grid.place(g, item("b", "p9_warden"), { x = 4, y = 1, rotated = false }), "overlap")
			T.truthy(Grid.place(g, item("b", "p9_warden"), { x = 5, y = 0, rotated = false }), "adjacent")
			T.eq(Grid.count(g), 2)
		end,
	},
	{
		name = "rejects out of bounds and fractional positions",
		run = function()
			local g = Grid.new(4, 4)
			T.falsy(Grid.canPlace(g, "ar556_sentry", { x = 0, y = 0, rotated = false }), "too wide")
			T.truthy(Grid.canPlace(g, "water_bottle", { x = 3, y = 2, rotated = false }), "fits corner")
			T.falsy(Grid.canPlace(g, "water_bottle", { x = 3, y = 3, rotated = false }), "falls off bottom")
			T.falsy(Grid.canPlace(g, "bandage", { x = -1, y = 0, rotated = false }), "negative")
			T.falsy(Grid.canPlace(g, "bandage", { x = 0.5, y = 0, rotated = false }), "fractional")
		end,
	},
	{
		name = "rotation swaps the footprint",
		run = function()
			local g = Grid.new(2, 5)
			T.falsy(Grid.canPlace(g, "ar556_sentry", { x = 0, y = 0, rotated = false }), "unrotated")
			T.truthy(Grid.canPlace(g, "ar556_sentry", { x = 0, y = 0, rotated = true }), "rotated")
		end,
	},
	{
		name = "move ignores its own old spot",
		run = function()
			local g = Grid.new(6, 2)
			Grid.place(g, item("a", "ar556_sentry"), { x = 0, y = 0, rotated = false })
			T.truthy(Grid.move(g, "a", { x = 1, y = 0, rotated = false }), "shift right by one")
			T.falsy(Grid.move(g, "missing", { x = 0, y = 0, rotated = false }), "unknown uid")
		end,
	},
	{
		name = "autoPlace fills then reports full",
		run = function()
			local g = Grid.new(2, 2)
			for i = 1, 4 do
				T.truthy(Grid.autoPlace(g, item(`b{i}`, "bandage")), `bandage {i}`)
			end
			T.eq(Grid.autoPlace(g, item("b5", "bandage")), nil, "full grid")
		end,
	},
	{
		name = "resize refuses to cut off items",
		run = function()
			local g = Grid.new(10, 30)
			Grid.place(g, item("a", "bandage"), { x = 0, y = 29, rotated = false })
			T.falsy(Grid.resize(g, 10, 20), "shrink over item")
			T.truthy(Grid.resize(g, 10, 40), "grow")
			T.eq(g.height, 40)
		end,
	},
	{
		name = "duplicate uid is rejected",
		run = function()
			local g = Grid.new(5, 5)
			T.truthy(Grid.place(g, item("a", "bandage"), { x = 0, y = 0, rotated = false }))
			T.falsy(Grid.place(g, item("a", "bandage"), { x = 2, y = 2, rotated = false }), "same uid twice")
		end,
	},
}
