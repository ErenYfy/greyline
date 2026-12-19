--!strict
local Ammo = require("../src/shared/Ammo")
local Items = require("../src/shared/Items")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local SIX = { "p9_warden", "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun", "b338_ridge" }

local function stats(id: string): Weapons.WeaponStats
	local s = Weapons.get(id)
	assert(s ~= nil, `{id} has stats`)
	return s
end

return {
	{
		name = "six weapons with every field set",
		run = function()
			T.eq(#Weapons.all(), 6, "weapon count")
			for _, id in SIX do
				local s = stats(id)
				T.truthy(s.ergonomics >= 0 and s.ergonomics <= 100, `{id} ergonomics`)
				T.truthy(s.recoil > 0 and s.recoilHorizontal > 0, `{id} recoil`)
				T.truthy(s.adsTime > 0 and s.adsTime < 1, `{id} adsTime`)
				T.truthy(s.adsFov >= 40 and s.adsFov <= 70, `{id} adsFov`)
				T.truthy(#s.fireModes >= 1, `{id} fire modes`)
				T.eq(s.fireMode, Weapons.legacyMode(s.fireModes[1]), `{id} legacy fireMode`)
				T.truthy(#s.modSlots >= 3, `{id} mod slots`)
				T.truthy(s.durabilityPerShot > 0 and s.durabilityPerShot < 1, `{id} wear`)
				T.truthy(s.heatPerShot > 0 and s.heatPerShot < 0.2, `{id} heat`)
				T.truthy(s.spread > s.adsSpread, `{id} aiming tightens spread`)
				T.truthy(Weapons.secondsPerShot(s) > 0, `{id} rate`)
				local mode = s.fireModes[1]
				if mode == "bolt" or mode == "pump" then
					T.truthy((s.pumpTime or 0) > 0, `{id} cycles its action`)
				end
			end
		end,
	},
	{
		name = "weapons, magazines and ammo calibers line up",
		run = function()
			for _, id in SIX do
				local s = stats(id)
				local def = Items.getOrError(id)
				T.eq(def.category, "Weapon", `{id} category`)
				T.eq(def.caliber, s.caliber, `{id} caliber`)
				local mag = Items.getOrError(s.defaultMag)
				T.eq(mag.category, "Magazine", `{s.defaultMag} category`)
				T.eq(mag.caliber, s.caliber, `{s.defaultMag} caliber`)
				T.truthy(#Ammo.forCaliber(s.caliber) >= 2, `{id} has ammo choices`)
			end
			for _, ammo in Ammo.all() do
				local def = Items.getOrError(ammo.id)
				T.eq(def.category, "Ammo", `{ammo.id} category`)
				T.eq(def.caliber, ammo.caliber, `{ammo.id} caliber`)
				T.truthy(Ammo.dragOf(ammo) > 0 and Ammo.dragOf(ammo) < 1, `{ammo.id} drag`)
				T.truthy(ammo.penetration >= 0 and ammo.penetration <= 70, `{ammo.id} pen`)
			end
			for _, id in { "mag_k45_25", "mag_sr308_10", "mag_sr308_20", "mag_b338_5" } do
				T.eq(Items.getOrError(id).category, "Magazine", id)
			end
			T.eq(Items.getOrError("mag_k45_25").capacity, 25)
			T.eq(Items.getOrError("mag_b338_5").capacity, 5)
			T.eq(Ammo.dragOf(Ammo.get("ammo_9mm_fmj") :: Ammo.AmmoStats), Ammo.DEFAULT_DRAG, "default drag")
		end,
	},
	{
		name = "the six guns feel distinct",
		run = function()
			local p9, k45, ar = stats("p9_warden"), stats("k45_bramble"), stats("ar556_sentry")
			local m12, sr, b338 = stats("m12_harrow"), stats("sr308_longrun"), stats("b338_ridge")
			-- Pistol: lightest and quickest to aim.
			for _, other in { k45, ar, m12, sr, b338 } do
				T.truthy(p9.ergonomics > other.ergonomics, `pistol ergonomics vs {other.itemId}`)
				T.truthy(p9.adsTime < other.adsTime, `pistol ads vs {other.itemId}`)
			end
			-- SMG: fast and soft.
			T.eq(k45.rpm, 650)
			T.truthy(k45.recoil < ar.recoil and k45.range < ar.range, "SMG softer, shorter than rifle")
			-- Rifle: built from parts (barrel, handguard, grip, stock, handle, irons) plus an optic rail.
			T.eq(#ar.modSlots, 7, "rifle root slots")
			-- Shotgun: close range.
			T.truthy(m12.range < k45.range, "shotgun shortest range")
			-- DMR: accurate, heavier kick; sniper: slowest and most accurate.
			T.truthy(sr.adsSpread < ar.adsSpread and sr.recoil > ar.recoil, "DMR")
			T.truthy(b338.adsSpread < sr.adsSpread and b338.recoil > sr.recoil, "sniper")
			T.truthy(Weapons.secondsPerShot(b338) >= 1.1, "bolt cycle")
			T.eq(b338.fireModes[1], "bolt")
			T.truthy(Weapons.hasSlot(ar, "handguard") and not Weapons.hasSlot(p9, "handguard"), "hasSlot")
		end,
	},
}
