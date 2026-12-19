--!strict
local WeaponCondition = require("../src/shared/WeaponCondition")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function stats(id: string): Weapons.WeaponStats
	local s = Weapons.get(id)
	assert(s ~= nil, id)
	return s
end

return {
	{
		name = "shots wear and heat the gun, hot and AP rounds wear more",
		run = function()
			local ar = stats("ar556_sentry")
			local d1, h1 = WeaponCondition.afterShot(ar, 100, 0, "ammo_556_fmj")
			T.truthy(math.abs(d1 - (100 - ar.durabilityPerShot * 1.04)) < 1e-9, `fmj wear {d1}`)
			T.truthy(math.abs(h1 - ar.heatPerShot) < 1e-9, "heat added")
			local dHot = WeaponCondition.afterShot(ar, 100, 1, "ammo_556_fmj")
			T.truthy(100 - dHot > (100 - d1) * 2.5, "hot barrel wears faster")
			local dAp = WeaponCondition.afterShot(ar, 100, 0, "ammo_556_ap")
			T.truthy(dAp < d1, "AP wears more")
			local dZero, hMax = WeaponCondition.afterShot(ar, 0, 0.999, "ammo_556_fmj")
			T.eq(dZero, 0, "durability floors at 0")
			T.eq(hMax, 1, "heat caps at 1")
		end,
	},
	{
		name = "heat cools",
		run = function()
			T.truthy(math.abs(WeaponCondition.cool(0.5, 1) - (0.5 - WeaponCondition.COOL_RATE)) < 1e-9)
			T.eq(WeaponCondition.cool(0.05, 10), 0)
		end,
	},
	{
		name = "malfunction chance is ~0 when fresh and rises steeply when worn or hot",
		run = function()
			T.eq(WeaponCondition.malfunctionChance(100, 0), 0, "new gun")
			T.truthy(WeaponCondition.malfunctionChance(100, 0.3, 30) < 0.001, "full 30 mag")
			T.truthy(WeaponCondition.malfunctionChance(90, 0.5) == 0, "light wear")
			local at70 = WeaponCondition.malfunctionChance(70, 0)
			local at40 = WeaponCondition.malfunctionChance(40, 0)
			local at10 = WeaponCondition.malfunctionChance(10, 0)
			T.truthy(at70 > 0 and at70 < 0.005, `70: {at70}`)
			T.truthy(at40 > at70 * 5, `40: {at40}`)
			T.truthy(at10 > 0.04, `10: {at10}`)
			local hot = WeaponCondition.malfunctionChance(100, 1)
			T.truthy(hot > 0.03, `overheated: {hot}`)
			T.truthy(WeaponCondition.malfunctionChance(100, 0.8) == 0, "at the overheat line")
			T.truthy(WeaponCondition.malfunctionChance(0, 1, 100) <= 0.5, "capped")
		end,
	},
	{
		name = "rolls give misfeeds mostly, jams rarely",
		run = function()
			T.eq(WeaponCondition.rollMalfunction(0.1, 0.5), nil)
			T.eq(WeaponCondition.rollMalfunction(0, 0), nil, "zero chance never fails")
			T.eq(WeaponCondition.rollMalfunction(0.1, 0.05), "misfeed")
			T.eq(WeaponCondition.rollMalfunction(0.1, 0.01), "jam")
		end,
	},
	{
		name = "fix times and heat penalties",
		run = function()
			T.truthy(math.abs(WeaponCondition.fixTime("misfeed", 50) - 0.9) < 1e-9, "misfeed base")
			T.truthy(math.abs(WeaponCondition.fixTime("jam", 50) - 2.6) < 1e-9, "jam base")
			T.truthy(
				WeaponCondition.fixTime("jam", 90) < WeaponCondition.fixTime("jam", 30),
				"ergonomics helps"
			)
			T.eq(WeaponCondition.heatFireRateMultiplier(0.5), 1)
			T.truthy(math.abs(WeaponCondition.heatFireRateMultiplier(1) - 0.85) < 1e-9, "overheated rate")
			T.eq(WeaponCondition.heatSpreadMultiplier(0.2), 1)
			T.truthy(
				WeaponCondition.heatSpreadMultiplier(1) > WeaponCondition.heatSpreadMultiplier(0.8),
				"spread"
			)
		end,
	},
}
