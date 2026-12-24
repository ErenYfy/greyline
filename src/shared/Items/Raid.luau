--!strict
-- What the ways out ask for: a key, money, a radio. Raid/Extracts says where.
local Types = require("./Types")

local list: { Types.Def } = {
	{
		id = "key_freight_gate",
		name = "Freight Gate key",
		short = "Gate key",
		size = { w = 1, h = 1 },
		weight = 0.05,
		price = 40000,
		stack = 1,
		slots = {},
		key = { uses = 2 },
	},
	{
		id = "field_radio",
		name = "Field Radio",
		short = "Radio",
		size = { w = 1, h = 2 },
		weight = 0.6,
		price = 26000,
		stack = 1,
		slots = {},
		special = true,
	},
	{
		id = "marks",
		name = "Marks",
		short = "Marks",
		size = { w = 1, h = 1 },
		weight = 0.00001,
		price = 1,
		stack = 500000,
		slots = {},
		money = true,
	},
}

return list
