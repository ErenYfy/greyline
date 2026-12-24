--!strict
-- Guns, and the magazines and rounds they need.
local Types = require("./Types")

local list: { Types.Def } = {
	{
		id = "ar556_sentry",
		name = "Vostrel AR-556 Sentry",
		short = "AR-556",
		size = { w = 5, h = 2 },
		weight = 2.9,
		price = 42000,
		stack = 1,
		slots = { "primary", "secondary" },
		gun = "ar556_sentry",
	},
	{
		id = "mag_ar556_30",
		name = "AR-556 30-round magazine",
		short = "556 30rd",
		size = { w = 1, h = 2 },
		weight = 0.12,
		price = 1800,
		stack = 1,
		slots = {},
		magazine = { caliber = "556", size = 30, fits = { "ar556_sentry" } },
	},
	{
		id = "ammo_556_fmj",
		name = "5.56 FMJ",
		short = "5.56 FMJ",
		size = { w = 1, h = 1 },
		weight = 0.012,
		price = 90,
		stack = 60,
		slots = {},
		ammo = { caliber = "556", damage = 42, penetration = 32, armorDamage = 0.4, speed = 1 },
	},
}

return list
