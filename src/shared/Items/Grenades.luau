--!strict
-- Grenades to carry. What they do is in shared/Grenades.
local Types = require("./Types")

local list: { Types.Def } = {
	{
		id = "grenade_frag",
		name = "Fragmentation grenade",
		short = "Frag",
		size = { w = 1, h = 1 },
		weight = 0.4,
		price = 14000,
		stack = 1,
		slots = {},
		grenade = "grenade_frag",
	},
	{
		id = "grenade_flash",
		name = "Stun grenade",
		short = "Stun",
		size = { w = 1, h = 1 },
		weight = 0.24,
		price = 9500,
		stack = 1,
		slots = {},
		grenade = "grenade_flash",
	},
	{
		id = "grenade_smoke",
		name = "Green smoke grenade",
		short = "Smoke green",
		size = { w = 1, h = 1 },
		weight = 0.54,
		price = 6500,
		stack = 1,
		slots = {},
		grenade = "grenade_smoke",
	},
	{
		id = "grenade_smoke_red",
		name = "Red smoke grenade",
		short = "Smoke red",
		size = { w = 1, h = 1 },
		weight = 0.54,
		price = 6500,
		stack = 1,
		slots = {},
		grenade = "grenade_smoke_red",
	},
	{
		id = "grenade_smoke_violet",
		name = "Violet smoke grenade",
		short = "Violet smoke",
		size = { w = 1, h = 1 },
		weight = 0.54,
		price = 6500,
		stack = 1,
		slots = {},
		grenade = "grenade_smoke_violet",
	},
	{
		id = "grenade_smoke_yellow",
		name = "Yellow smoke grenade",
		short = "Yellow smoke",
		size = { w = 1, h = 1 },
		weight = 0.54,
		price = 6500,
		stack = 1,
		slots = {},
		grenade = "grenade_smoke_yellow",
	},
}

return list
