--!strict
local Types = require("./Types")

local gun: Types.Gun = {
	id = "ar556_sentry",
	name = "Vostrel AR-556 Sentry",
	hold = "rifle",
	reload = "boxMagazine",
	rig = require("./Points/ar556_sentry"),
	caliber = "556",
	modes = { "safe", "semi", "auto" },
	rpm = 800,
	magSize = 30,
	muzzleSpeed = 3140, -- 880 m/s
	damage = 42,
	spread = 0.035,
	aimTime = 0.24,
	aimZoom = 0.82,
	recoil = { climb = 0.42, side = 0.16, settle = 0.55, kick = 0.085, tilt = 1.5, aimed = 0.62 },
	reloadTime = { loaded = 2.15, empty = 2.7, jam = 1.7 },
	sounds = "ar556",
}

return gun
