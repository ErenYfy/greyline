--!strict
local Items = require("../src/shared/Items")
local T = require("./TestKit")

return {
	{
		name = "every item has sane data",
		run = function()
			for _, def in Items.all() do
				T.truthy(def.width >= 1 and def.height >= 1, `{def.id} size`)
				T.truthy(def.basePrice >= 0, `{def.id} price`)
				if def.category == "Container" or def.category == "Backpack" or def.category == "Rig" then
					T.truthy(def.gridWidth and def.gridHeight, `{def.id} needs an inner grid`)
				end
			end
		end,
	},
	{
		name = "lookups",
		run = function()
			T.eq(Items.get("nope"), nil)
			T.eq(Items.getOrError("bandage").name, "Field bandage")
		end,
	},
}
