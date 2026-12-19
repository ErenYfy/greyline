--!strict
local Recoil = require("../src/shared/Recoil")
local WeaponMods = require("../src/shared/WeaponMods")
local T = require("./TestKit")

return {
	{
		name = "bursts start soft, climb, and yaw stays in the cone",
		run = function()
			local h = WeaponMods.aggregate(WeaponMods.build("ar556_sentry"))
			local first = Recoil.kick(h, 1, 0.5)
			local fourth = Recoil.kick(h, 4, 0.5)
			local tenth = Recoil.kick(h, 10, 0.5)
			local fortieth = Recoil.kick(h, 40, 0.5)
			T.truthy(first < h.recoilVertical, "first shot kicks less")
			T.truthy(first < fourth and fourth < tenth, "pattern climbs")
			T.truthy(fortieth <= h.recoilVertical * 1.25 + 1e-9, "climb is capped")
			for i = 1, 30 do
				for _, roll in { 0, 0.25, 0.5, 0.999 } do
					local _, yaw = Recoil.kick(h, i, roll)
					T.truthy(math.abs(yaw) <= h.recoilHorizontal + 1e-9, `yaw in cone {i} {roll}`)
				end
			end
			local _, left = Recoil.kick(h, 5, 0)
			local _, right = Recoil.kick(h, 5, 0.999)
			T.truthy(left < right, "roll picks the side")
		end,
	},
	{
		name = "mods reduce kick; recovery grows with ergonomics",
		run = function()
			local base = WeaponMods.aggregate(WeaponMods.build("ar556_sentry"))
			local braced = WeaponMods.aggregate(WeaponMods.build("ar556_sentry", {
				stock = "stock_heavy_brace",
				["barrel/muzzle"] = "comp_556",
			}))
			T.truthy(Recoil.kick(braced, 5, 0.5) < Recoil.kick(base, 5, 0.5), "less kick")
			local sniper = WeaponMods.aggregate(WeaponMods.build("b338_ridge"))
			local pistol = WeaponMods.aggregate(WeaponMods.build("p9_warden"))
			T.truthy(Recoil.recoverRate(pistol) > Recoil.recoverRate(sniper), "ergonomic guns settle faster")
		end,
	},
	{
		name = "sway responds to stamina, injury, aiming, stance and weight",
		run = function()
			local h = WeaponMods.aggregate(WeaponMods.build("sr308_longrun"))
			local fresh = Recoil.swayAmplitude(h, 1, 0, false, "stand")
			T.truthy(fresh > 0, "some sway")
			T.truthy(Recoil.swayAmplitude(h, 0, 0, false, "stand") > fresh * 2, "tired arms")
			T.truthy(Recoil.swayAmplitude(h, 1, 1, false, "stand") > fresh, "injured")
			T.truthy(Recoil.swayAmplitude(h, 1, 0, true, "stand") < fresh, "aiming steadier")
			T.truthy(
				Recoil.swayAmplitude(h, 1, 0, false, "prone") < Recoil.swayAmplitude(h, 1, 0, false, "crouch")
			)
			local pistol = WeaponMods.aggregate(WeaponMods.build("p9_warden"))
			T.truthy(Recoil.swayAmplitude(pistol, 1, 0, false, "stand") < fresh, "light gun sways less")
		end,
	},
	{
		name = "ADS time and spread",
		run = function()
			local h = WeaponMods.aggregate(WeaponMods.build("ar556_sentry"))
			T.eq(Recoil.adsTime(h, false), h.adsTime)
			T.truthy(Recoil.adsTime(h, true) > h.adsTime, "hurt arm slows ADS")
			local still = Recoil.spread(2.5, h, false, false, "stand", 0)
			T.truthy(Recoil.spread(2.5, h, false, true, "stand", 0) > still, "moving")
			T.truthy(Recoil.spread(2.5, h, false, false, "crouch", 0) < still, "crouch")
			T.truthy(Recoil.spread(2.5, h, false, false, "stand", 1) > still, "heat")
			local lasered = WeaponMods.aggregate(
				WeaponMods.build("ar556_sentry", { ["handguard/rail_right"] = "tac_laser" })
			)
			T.truthy(Recoil.spread(2.5, lasered, false, false, "stand", 0) < still, "laser tightens hip fire")
			T.eq(Recoil.spread(0.25, h, true, false, "stand", 0), 0.25, "aimed spread is the ADS stat")
			local long = WeaponMods.aggregate(WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_18",
				["barrel/gasblock"] = "gas_sentry_low",
			}))
			T.truthy(Recoil.spread(0.25, long, true, false, "stand", 0) < 0.25, "long barrel tightens spread")
		end,
	},
}
