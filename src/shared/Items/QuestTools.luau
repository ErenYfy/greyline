--!strict
-- Tools for quests. They go in the special slots, so they aren't lost with
-- everything else.
local Types = require("./Types")

local list: { Types.Def } = {
	{
		-- Everybody has a printed map of the town; this one shows more (Map/Charts).
		id = "town_map",
		name = "Hand-drawn map of Lower Town",
		short = "Map",
		size = { w = 1, h = 1 },
		weight = 0.05,
		price = 6500,
		stack = 1,
		slots = {},
		special = true,
	},
	{
		id = "signal_beacon",
		name = "Signal beacon",
		short = "Beacon",
		size = { w = 1, h = 1 },
		weight = 0.2,
		price = 9500,
		stack = 1,
		slots = {},
		special = true,
		quest = true,
		goods = "tool",
	},
	{
		id = "trail_camera",
		name = "Trail camera",
		short = "Trail cam",
		size = { w = 1, h = 1 },
		weight = 0.35,
		price = 14000,
		stack = 1,
		slots = {},
		special = true,
		goods = "tool",
	},
	{
		id = "field_camera",
		name = "Field camera",
		short = "Camera",
		size = { w = 1, h = 1 },
		weight = 0.4,
		price = 24000,
		stack = 1,
		slots = {},
		special = true,
		goods = "tool",
	},
}

return list
