--!strict
-- Batch 2 guns, magazines and parts: wells, cross-platform parts and names.
local Items = require("../src/shared/Items")
local Magazine = require("../src/shared/Magazine")
local Types = require("../src/shared/Types")
local WeaponMods = require("../src/shared/WeaponMods")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

type ItemInstance = Types.ItemInstance

-- Weapon, magazine and weapon-part brands (strictly one per real-world maker;
-- several per category; gear brands are separate). Kingsford, Delaure, Hradek
-- and Sarvetz are reserved for guns we don't have yet.
local BRANDS = {
	"Vostrel Arms",
	"Draxen Werk",
	"Brevaux",
	"Kessmark",
	"Halberg & Ness",
	"Tesk",
	"Valdorno",
	"Redwick",
	"Brannoch",
	"Corvel",
	"Harrowgate",
	"Castellan",
	"Thornfield",
	"Kingsford",
	"Delaure",
	"Hradek",
	"Sarvetz",
	"Aldritz",
	"Orvenne",
	"Pellbridge",
	"Varnhold",
	"Zarech",
	"Ostrin Optics",
	"Halveen",
	"Veyrin",
	"Aurenholt",
	"Kaltberg",
	"Soren & Vale",
	"Hollowmere",
	"Stillhaven",
	"Mutewell",
	"Brackwater",
	"Quenmoor",
	"Tolvane",
	"Torrmark",
	"Ashgrave",
	"Grimwald",
	"Halvik",
	"Corrowind",
	"Strake",
	"Verrin",
	"Lumivane",
	"Solveil",
	"Corvane",
}

local function item(uid: string, defId: string): ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = false }
end

local function can(weapon: ItemInstance, path: string, partId: string): boolean
	return (WeaponMods.canAttach(weapon, path, partId))
end

return {
	{
		name = "every weapon ships with a magazine it takes, and every magazine fits a weapon",
		run = function()
			for _, stats in Weapons.all() do
				T.truthy(Magazine.compatible(stats.itemId, stats.defaultMag), `{stats.itemId} default mag`)
			end
			for _, def in Items.all() do
				if def.category == "Magazine" then
					local fits = false
					for _, stats in Weapons.all() do
						if Magazine.compatible(stats.itemId, def.id) then
							fits = true
							break
						end
					end
					T.truthy(fits, `{def.id} fits some weapon`)
				end
			end
		end,
	},
	{
		name = "magazine wells: shared where the guns share, refused where they don't",
		run = function()
			T.truthy(Magazine.compatible("p9c_ember", "mag_p9_21"), "compact takes full-size P9 mags")
			T.truthy(Magazine.compatible("p9_warden", "mag_p9_33"), "P9 takes the stick")
			T.truthy(Magazine.compatible("dg556_falke", "mag_ar_30"), "bullpup takes AR mags")
			T.truthy(Magazine.compatible("lmg556_anvil", "mag_ar_60"), "LMG takes AR mags")
			T.truthy(Magazine.compatible("lmg556_anvil", "mag_anvil_200"), "LMG belt box")
			T.falsy(Magazine.compatible("ar556_sentry", "mag_anvil_100"), "belt box is LMG only")
			T.falsy(Magazine.compatible("t9_hornet", "mag_p9_15"), "same caliber, different well")
			T.falsy(Magazine.compatible("vk47_bastion", "mag_vk74_30"), "different caliber")
			T.falsy(Magazine.compatible("vm91_ploughman", "mag_vd54_10"), "internal magazine")
		end,
	},
	{
		name = "drums and long magazines cost ergonomics while inserted",
		run = function()
			local gun = WeaponMods.build("vk47_bastion")
			local base = WeaponMods.aggregate(gun).ergonomics
			local withStd = table.clone(gun)
			withStd.mag = item("m1", "mag_vk47_30")
			local withDrum = table.clone(gun)
			withDrum.mag = item("m2", "mag_vk47_75")
			T.eq(WeaponMods.aggregate(withStd).ergonomics, base, "standard mag is neutral")
			T.truthy(WeaponMods.aggregate(withDrum).ergonomics < base, "drum is clumsy")
		end,
	},
	{
		name = "the integrally suppressed rifle is quiet from the factory",
		run = function()
			local h = WeaponMods.aggregate(WeaponMods.build("vs9_hush"))
			T.truthy(h.suppressed and h.loudness < 0.5, "suppressed")
			T.falsy(WeaponMods.aggregate(WeaponMods.build("vk74_stray")).suppressed, "VK-74 is loud")
		end,
	},
	{
		name = "Varnhold furniture: dovetail mounts, railed covers, tube adapter",
		run = function()
			local vk = WeaponMods.build("vk74_stray")
			T.truthy(can(vk, "mount", "mount_dovetail_low"), "dovetail")
			T.falsy(can(vk, "mount", "mount_riser_q"), "picatinny riser needs a rail")
			local railed = WeaponMods.build("vk74_stray", { dustcover = "dc_vk_rail" })
			T.truthy(can(railed, "dustcover/rail_top", "optic_holo_box"), "optic on railed cover")
			T.truthy(can(railed, "dustcover/rail_top", "mount_riser_q"), "riser on railed cover")
			-- The tube adapter takes buffer-tube stocks from the Sentry family.
			local adapted = WeaponMods.build("vk47_bastion", { stock = "stock_vk_adapter" })
			T.truthy(can(adapted, "stock/stock", "stock_sentry_mod"), "AR stock on adapter")
			T.truthy(can(adapted, "stock/stock", "stock_heavy_brace"), "brace on adapter")
			T.falsy(can(adapted, "stock/stock", "stock_vk_fold"), "no VK stock on the adapter")
			-- Shared with the shotgun and the VS-9, not the VK-only parts.
			local brute = WeaponMods.build("vs12_brute")
			T.truthy(WeaponMods.fits("vs12_brute", "dc_vk_hinge"), "VK covers on the shotgun")
			T.falsy(can(brute, "handguard", "hg_vk_quad"), "VK handguards are rifle only")
			T.truthy(WeaponMods.fits("vs9_hush", "pg_vk_rubber"), "VK grips on the VS-9")
			-- 5.45 brakes don't thread onto 7.62x39.
			T.falsy(WeaponMods.fits("vk47_bastion", "brake_vk74"), "factory brake is 74 only")
			local bastion = WeaponMods.build("vk47_bastion", {})
			T.falsy(can(WeaponMods.detach(bastion, "muzzle"), "muzzle", "brake_545_shield"), "5.45 thread")
			T.truthy(can(WeaponMods.detach(bastion, "muzzle"), "muzzle", "comp_vk_vane"), "dual thread comp")
		end,
	},
	{
		name = "slotted handguards take rail segments, which take grips and devices",
		run = function()
			local ar = WeaponMods.build("ar556_sentry", {
				handguard = "hg_sentry_mlok",
				["handguard/mlok_bottom"] = "rail_seg_long",
			})
			T.truthy(can(ar, "handguard/mlok_bottom/rail", "grip_vert_long"), "grip on segment")
			T.truthy(can(ar, "handguard/mlok_bottom/rail", "bipod_strider"), "bipod on long segment")
			T.falsy(can(ar, "handguard/mlok_left", "grip_stubby"), "a grip needs a segment first")
			-- One foregrip per weapon, even across segments.
			local gripped = WeaponMods.build("ar556_sentry", {
				handguard = "hg_sentry_mlok",
				["handguard/mlok_bottom"] = "rail_seg_short",
				["handguard/mlok_bottom/rail"] = "grip_stubby",
				["handguard/mlok_left"] = "rail_seg_short",
			})
			T.falsy(can(gripped, "handguard/mlok_left/rail", "grip_handstop"), "second foregrip")
			T.truthy(can(gripped, "handguard/mlok_left/rail", "tac_combo"), "light on the side")
		end,
	},
	{
		name = "chassis stocks take AR grips; the QD hub carries a quick-detach can",
		run = function()
			local bolt = WeaponMods.build("hn308_vantage", {
				stock = "stock_vantage_chassis",
				["stock/pistolgrip"] = "pg_sentry_skel",
			})
			T.truthy((WeaponMods.isComplete(bolt)), "chassis with grip is complete")
			T.falsy(
				(WeaponMods.isComplete(WeaponMods.detach(bolt, "stock/pistolgrip"))),
				"chassis needs a grip"
			)
			T.truthy(can(bolt, "stock/rail_bottom", "bipod_strider"), "bipod under the chassis")
			local talon = WeaponMods.detach(WeaponMods.build("dw308_talon"), "muzzle")
			local hub = WeaponMods.attach(talon, "muzzle", item("h", "adapter_qd_hub"))
			T.truthy(can(hub, "muzzle/muzzle", "supp_qd_hub"), "QD can on the hub")
			T.falsy(can(hub, "muzzle/muzzle", "supp_308"), "threaded can needs the thread")
			T.truthy(
				WeaponMods.aggregate(WeaponMods.attach(hub, "muzzle/muzzle", item("s", "supp_qd_hub"))).suppressed
			)
		end,
	},
	{
		name = "batch 2 items are named Brand Model and use our own brands",
		run = function()
			for _, stats in Weapons.all() do
				local def = Items.getOrError(stats.itemId)
				T.truthy(def.brand ~= nil and table.find(BRANDS, def.brand) ~= nil, `{def.id} brand`)
				T.eq(
					string.sub(def.name, 1, #(def.brand :: string)),
					def.brand,
					`{def.id} name starts with brand`
				)
			end
			for _, def in WeaponMods.all() do
				local itemDef = Items.getOrError(def.id)
				if itemDef.brand ~= nil then
					T.truthy(table.find(BRANDS, itemDef.brand) ~= nil, `{def.id} brand {itemDef.brand}`)
				end
			end
			-- Magazines: factory mags carry their gun's brand, polymer
			-- aftermarket ones the furniture maker's.
			for _, def in Items.all() do
				if def.category == "Magazine" then
					local brand = def.brand
					T.truthy(brand ~= nil and table.find(BRANDS, brand) ~= nil, `{def.id} brand`)
					T.eq(
						string.sub(def.name, 1, #(brand :: string)),
						brand,
						`{def.id} name starts with brand`
					)
				end
			end
		end,
	},
}
