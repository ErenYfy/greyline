--!strict
-- Guns without any parts on them, and their rounds. Parts and magazines are in
-- GunParts.
local Types = require("./Types")

local list: { Types.Def } = {
	{
		id = "ar556_sentry",
		name = "Vostrel AR-556 Sentry",
		short = "AR-556",
		size = { w = 5, h = 2 },
		weight = 1.82,
		price = 24500,
		stack = 1,
		slots = { "primary", "secondary" },
		gun = "ar556_sentry",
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
