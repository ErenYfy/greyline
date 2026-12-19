--!strict
local Ammo = require("../src/shared/Ammo")
local Items = require("../src/shared/Items")
local Magazine = require("../src/shared/Magazine")
local Types = require("../src/shared/Types")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

local function mag(defId: string, rounds: { string }?): Types.ItemInstance
	return { uid = "m", defId = defId, stack = 1, foundInRaid = false, rounds = rounds }
end

return {
	{
		name = "empty magazine without a rounds table",
		run = function()
			local m = mag("mag_p9_15")
			T.eq(Magazine.count(m), 0)
			T.eq(Magazine.capacity(m), 15)
			T.eq(Magazine.top(m), nil)
			T.eq(Magazine.pop(m), nil)
			T.eq(Magazine.approx(m), "empty")
		end,
	},
	{
		name = "push and pop keep load order (last in, first out)",
		run = function()
			local m = mag("mag_p9_15")
			T.eq(Magazine.push(m, "ammo_9mm_fmj", 3), 3)
			T.eq(Magazine.push(m, "ammo_9mm_ap", 2), 2)
			T.eq(Magazine.count(m), 5)
			T.eq(Magazine.top(m), "ammo_9mm_ap")
			T.eq(Magazine.pop(m), "ammo_9mm_ap")
			T.eq(Magazine.pop(m), "ammo_9mm_ap")
			T.eq(Magazine.pop(m), "ammo_9mm_fmj")
			T.eq(Magazine.count(m), 2)
		end,
	},
	{
		name = "push stops at capacity",
		run = function()
			local m = mag("mag_ar_20")
			T.eq(Magazine.push(m, "ammo_556_fmj", 25), 20)
			T.eq(Magazine.count(m), 20)
			T.falsy(Magazine.canLoad(m, "ammo_556_fmj"), "full mag")
			T.eq(Magazine.push(m, "ammo_556_fmj", 1), 0)
			T.eq(Magazine.approx(m), "full")
		end,
	},
	{
		name = "canLoad rejects wrong caliber and non-ammo",
		run = function()
			local m = mag("mag_ar_30")
			T.falsy(Magazine.canLoad(m, "ammo_9mm_fmj"), "9mm into 5.56 mag")
			T.falsy(Magazine.canLoad(m, "bandage"), "not ammo")
			T.falsy(Magazine.canLoad(m, "nope"), "unknown id")
			T.falsy(Magazine.canLoad(mag("bandage"), "ammo_556_fmj"), "not a magazine")
			T.truthy(Magazine.canLoad(m, "ammo_556_ap"), "5.56 AP fits")
			T.eq(Magazine.push(m, "ammo_9mm_fmj", 5), 0)
		end,
	},
	{
		name = "approximate fill levels",
		run = function()
			T.eq(Magazine.approxOf(0, 30), "empty")
			T.eq(Magazine.approxOf(1, 30), "few")
			T.eq(Magazine.approxOf(9, 30), "few")
			T.eq(Magazine.approxOf(10, 30), "half")
			T.eq(Magazine.approxOf(19, 30), "half")
			T.eq(Magazine.approxOf(20, 30), "most")
			T.eq(Magazine.approxOf(29, 30), "most")
			T.eq(Magazine.approxOf(30, 30), "full")
			T.eq(Magazine.approxOf(3, 0), "empty")
		end,
	},
	{
		name = "weapon and magazine compatibility by caliber",
		run = function()
			T.truthy(Magazine.compatible("ar556_sentry", "mag_ar_30"))
			T.truthy(Magazine.compatible("p9_warden", "mag_p9_21"))
			T.falsy(Magazine.compatible("p9_warden", "mag_ar_20"), "wrong caliber")
			T.falsy(Magazine.compatible("mag_ar_30", "mag_ar_30"), "not a weapon")
			T.falsy(Magazine.compatible("ar556_sentry", "ammo_556_fmj"), "not a magazine")
		end,
	},
	{
		name = "weapon stats agree with item data",
		run = function()
			for _, stats in Weapons.all() do
				local def = Items.getOrError(stats.itemId)
				T.eq(def.category, "Weapon", `{stats.itemId} category`)
				T.eq(def.caliber, stats.caliber, `{stats.itemId} caliber`)
				T.truthy(Magazine.compatible(stats.itemId, stats.defaultMag), `{stats.itemId} default mag`)
				T.truthy(#Ammo.forCaliber(stats.caliber) > 0, `{stats.itemId} has ammo`)
				T.truthy(stats.chamberTime > 0 and stats.reloadTime > 0, `{stats.itemId} timings`)
			end
		end,
	},
}
