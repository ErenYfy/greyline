--!strict
-- Batch 3 (gunsmith batch): our own names, caliber variants, upper receivers,
-- per-gun compatibility, magnifiers, IR devices and where the guns come from.
local AILoadouts = require("../src/shared/AILoadouts")
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local Magazine = require("../src/shared/Magazine")
local SoundBank = require("../src/shared/SoundBank")
local TraderStock = require("../src/shared/TraderStock")
local Types = require("../src/shared/Types")
local WeaponHold = require("../src/shared/WeaponHold")
local WeaponMods = require("../src/shared/WeaponMods")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

type ItemInstance = Types.ItemInstance

-- Batch 3 gun -> the tuned gun its hold derives from.
local BATCH_3: { [string]: string } = {
	hn556_lance = "ar556_sentry",
	hn762_halberd = "sr308_longrun",
	hn65_pike = "sr308_longrun",
	dk556_osprey = "ar556_sentry",
	dk762_gyr = "sr308_longrun",
	dg55_harrier = "ar556_sentry",
	kx556_vigil = "ar556_sentry",
	kx300_vigil = "ar556_sentry",
	kr55_tannen = "ar556_sentry",
	br556_corsair = "ar556_sentry",
	cb556_bulwark = "ar556_sentry",
	vk556_marten = "ar556_sentry",
	vk74k_spur = "ar556_sentry",
	vku74_cinder = "k45_bramble",
	vs9m_murmur = "ar556_sentry",
	vd54b_bittern = "sr308_longrun",
	dk46_wasp = "k45_bramble",
	vp9_ferret = "k45_bramble",
	km9_viper = "k45_bramble",
	vs21_lynx = "k45_bramble",
	cs12_drover = "m12_harrow",
	bg9_gallant = "p9_warden",
	dp45_rampart = "p9_warden",
}

-- Real-world model names and trademarks that must never appear in our names.
local REAL = {
	"416",
	"G36",
	"G28",
	"MP7",
	"MP9",
	"MP5",
	"SCAR",
	"AUG",
	"FAMAS",
	"L85",
	"MCX",
	"Rattler",
	"SG55",
	"Stgw",
	"PP-2000",
	"SR-2",
	"VSS",
	"Val",
	"OTs",
	"SVD",
	"M110",
	"M1014",
	"Beretta",
	"Glock",
	"Benelli",
	"Heckler",
	"SIG",
	"Kalashnikov",
	"AK-",
	"Blackout",
}

local function item(uid: string, defId: string): ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = false }
end

local function can(weapon: ItemInstance, path: string, partId: string): boolean
	return (WeaponMods.canAttach(weapon, path, partId))
end

return {
	{
		name = "batch 3 guns exist, use our brands and no real model names",
		run = function()
			local n = 0
			for id in BATCH_3 do
				n += 1
				local stats = Weapons.get(id)
				T.truthy(stats ~= nil, `{id} has stats`)
				local def = Items.getOrError(id)
				T.eq(def.category, "Weapon", id)
				local name = string.lower(def.name)
				for _, word in REAL do
					local w = string.lower(word)
					-- Plain words match whole words only ("Val" is not "Valdorno").
					local hit = if string.match(w, "^%w+$")
						then string.find(name, `%f[%w]{w}%f[%W]`)
						else string.find(name, w, 1, true)
					T.falsy(hit, `{id} name has {word}`)
				end
			end
			T.eq(n, 23, "batch 3 size")
			-- Parts and magazines added with them avoid real names too.
			for _, def in Items.all() do
				if def.category == "Mod" or def.category == "Magazine" or def.category == "Ammo" then
					for _, word in { "SCAR", "Blackout", "Picatinny", "M-LOK", "KeyMod", "ACOG", "PEQ" } do
						T.falsy(string.find(def.name, word, 1, true), `{def.id} name has {word}`)
					end
				end
			end
		end,
	},
	{
		name = "short names are unique among weapons",
		run = function()
			local seen: { [string]: string } = {}
			for _, s in Weapons.all() do
				local short = Items.getOrError(s.itemId).shortName
				T.falsy(seen[short], `{s.itemId} short name {short} also on {seen[short]}`)
				seen[short] = s.itemId
			end
		end,
	},
	{
		name = "every batch 3 gun has its own hold from a tuned gun of its class",
		run = function()
			for id, from in BATCH_3 do
				T.truthy(WeaponHold.isExplicit(id), `{id} explicit hold`)
				local h = WeaponHold.resolve(id)
				T.eq(h.from, from, `{id} source`)
				T.eq(h.twoHand ~= nil, from == "p9_warden", `{id} two hands only on handguns`)
			end
			-- Bullpups sit further back than the rifle they derive from.
			local ar = WeaponHold.resolve("ar556_sentry").hip
			T.truthy(WeaponHold.resolve("br556_corsair").hip.z > ar.z + 0.05, "bullpup held further back")
		end,
	},
	{
		name = "caliber swaps are variant guns on one platform: furniture shared, barrels and mags not",
		run = function()
			local a, b = Weapons.get("kx556_vigil"), Weapons.get("kx300_vigil")
			assert(a ~= nil and b ~= nil, "KX variants exist")
			T.eq(a.platform, b.platform, "KX platform")
			T.eq(a.caliber, "556", "KX-556")
			T.eq(b.caliber, "300", "KX-300")
			for _, shared in { "hg_kx_slim", "stock_kx_mini", "ch_kx_ambi", "pg_ar_low", "irons_kx_flip" } do
				T.truthy(WeaponMods.fits("kx556_vigil", shared), `{shared} on the 5.56`)
				T.truthy(WeaponMods.fits("kx300_vigil", shared), `{shared} on the .300`)
			end
			T.falsy(WeaponMods.fits("kx300_vigil", "barrel_kx556_11"), "5.56 barrel off the .300")
			T.falsy(WeaponMods.fits("kx556_vigil", "barrel_kx300_9"), ".300 barrel off the 5.56")
			-- Same AR well, the caliber keeps the magazines apart.
			T.truthy(Magazine.compatible("kx300_vigil", "mag_ar300_30"), ".300 mag")
			T.falsy(Magazine.compatible("kx300_vigil", "mag_ar_30"), "5.56 mag refused by the .300")
			T.falsy(Magazine.compatible("ar556_sentry", "mag_ar300_30"), ".300 mag refused by the AR")
			T.truthy(Magazine.compatible("kx556_vigil", "mag_ar_60"), "5.56 KX takes AR mags")
			-- The heavy H&N receiver: 7.62 and 6.5 share the well but not the rounds.
			T.truthy(Magazine.compatible("hn65_pike", "mag_hn65_10"), "6.5 mag")
			T.falsy(Magazine.compatible("hn65_pike", "mag_hn762_20"), "7.62 mag refused by the 6.5")
			T.truthy(WeaponMods.fits("hn65_pike", "stock_hn_fold"), "Halberd stock on the Pike")
			T.falsy(WeaponMods.fits("hn65_pike", "barrel_hn762_20"), "7.62 barrel off the Pike")
			-- .300 and 6.5 barrels take .308-pitch cans.
			local kx = WeaponMods.detach(WeaponMods.build("kx300_vigil"), "barrel/muzzle")
			T.truthy(can(kx, "barrel/muzzle", "supp_300"), ".300 can")
			T.truthy(can(kx, "barrel/muzzle", "supp_308"), ".308 can on the .300")
			T.falsy(can(kx, "barrel/muzzle", "supp_556"), "5.56 can refused")
		end,
	},
	{
		name = "upper receivers carry their barrel, handguard and charging handle",
		run = function()
			local gun = WeaponMods.build("dk556_osprey", { ["upper/handguard/rail_bottom"] = "grip_squad" })
			local bare, upper = WeaponMods.detach(gun, "upper")
			assert(upper ~= nil, "upper detached")
			T.falsy((WeaponMods.isComplete(bare)), "no upper: incomplete")
			T.truthy((WeaponMods.canAttachItem(bare, "upper", upper)), "upper goes back")
			-- Swap in the ambi upper and move the factory barrel group over.
			local ambi = item("u", "upper_dk556_ambi")
			ambi.mods = table.clone(upper.mods :: { [string]: ItemInstance })
			T.truthy((WeaponMods.canAttachItem(bare, "upper", ambi)), "ambi upper with the same parts")
			local swapped = WeaponMods.attach(bare, "upper", ambi)
			T.truthy((WeaponMods.isComplete(swapped)), "complete with the ambi upper")
			local before = WeaponMods.aggregate(gun).ergonomics
			T.eq(WeaponMods.aggregate(swapped).ergonomics, before + 3, "ambi upper is handier")
			-- A DK-556 upper doesn't go on the DK-762 lower.
			local dmr = WeaponMods.detach(WeaponMods.build("dk762_gyr"), "upper")
			T.falsy((WeaponMods.canAttachItem(dmr, "upper", upper)), "wrong platform")
			-- AR charging handles, grips and stocks fit the DK lowers and uppers.
			T.truthy(WeaponMods.fits("dk556_osprey", "ch_ar_wing"), "AR charging handle")
			T.truthy(WeaponMods.fits("dk762_gyr", "stock_sentry_std"), "AR stock")
			T.truthy(WeaponMods.fits("dk556_osprey", "pg_ar_battle"), "AR grip")
			T.truthy(WeaponMods.fits("ar556_sentry", "ch_ar_wing"), "the AR takes the new handle too")
		end,
	},
	{
		name = "not every attachment fits every gun",
		run = function()
			-- AR grips only where there is an AR-pattern grip.
			T.truthy(WeaponMods.fits("hn556_lance", "pg_ar_battle"), "H&N takes AR grips")
			T.falsy(WeaponMods.fits("dg55_harrier", "pg_ar_battle"), "integral grip")
			T.falsy(WeaponMods.fits("vk556_marten", "pg_ar_low"), "VK grip only")
			-- The chassis handguard is VK only, and puts a top rail over the gas tube.
			T.truthy(WeaponMods.fits("vk74k_spur", "hg_vk_chassis"), "chassis on the short VK")
			T.falsy(WeaponMods.fits("vku74_cinder", "hg_vk_chassis"), "not on the stub carbine")
			local spur = WeaponMods.build("vk74k_spur", { handguard = "hg_vk_chassis" })
			T.truthy(can(spur, "handguard/rail_top", "mount_riser_q"), "riser on the chassis top rail")
			-- Factory muzzle devices stay on their own barrels.
			local dk = WeaponMods.detach(WeaponMods.build("dk556_osprey"), "upper/barrel/muzzle")
			T.falsy(can(dk, "upper/barrel/muzzle", "fh_hn556"), "H&N flash hider off the DK")
			T.truthy(can(dk, "upper/barrel/muzzle", "fh_556_prong"), "generic 5.56 hider fits")
			-- Thread pitch: the 4.6 can only on the 4.6 PDW.
			T.truthy(can(WeaponMods.build("dk46_wasp"), "muzzle", "supp_46"), "4.6 can")
			T.falsy(can(WeaponMods.build("vp9_ferret"), "muzzle", "supp_46"), "not on a 9mm")
			T.truthy(can(WeaponMods.build("vp9_ferret"), "muzzle", "supp_9_45"), "9mm can on the Ferret")
			-- A long handguard overhangs a short barrel.
			local kx = WeaponMods.build("kx556_vigil")
			local noBarrel = WeaponMods.detach(kx, "barrel")
			T.falsy(can(noBarrel, "barrel", "barrel_kx556_55"), "stub barrel under the long handguard")
			local slim = WeaponMods.build("kx556_vigil", { handguard = "hg_kx_slim" })
			local slimBare = WeaponMods.detach(slim, "barrel")
			T.truthy(can(slimBare, "barrel", "barrel_kx556_55"), "stub barrel under the slim handguard")
			-- The VS-9M shares the VS-9's magazines and handguards, but not its stock.
			T.truthy(Magazine.compatible("vs9m_murmur", "mag_vs9_20"), "VS-9 mag")
			T.truthy(WeaponMods.fits("vs9m_murmur", "hg_vs9_rail"), "VS-9 handguard")
			T.truthy(WeaponMods.fits("vs9_hush", "hg_vs9m_wood"), "wooden handguard on the VS-9")
			T.falsy(WeaponMods.fits("vs9m_murmur", "stock_vs9_skel"), "skeleton stock needs a grip")
			T.truthy(WeaponMods.aggregate(WeaponMods.build("vs9m_murmur")).suppressed, "integral can")
			-- The bullpup 7.62x54R takes the VD-54 magazines.
			T.truthy(Magazine.compatible("vd54b_bittern", "mag_vd54_20"), "VD-54 mag")
			-- Tube shotgun: choke thread, fixed tube.
			T.truthy(can(WeaponMods.build("cs12_drover"), "muzzle", "choke_12_full"), "choke")
			local drover = Weapons.get("cs12_drover")
			T.truthy(drover ~= nil and drover.internalMag == true, "fixed tube")
		end,
	},
	{
		name = "a flip magnifier zooms a 1x sight; IR devices and pressure switches",
		run = function()
			local plain = WeaponMods.aggregate(WeaponMods.build("ar556_sentry", { optic = "optic_dot_tube" }))
			T.eq(plain.magnification, 1, "dot alone")
			local zoomed = WeaponMods.aggregate(WeaponMods.build("ar556_sentry", {
				optic = "optic_dot_tube",
				["optic/magnifier"] = "magnifier_3x",
			}))
			T.eq(zoomed.magnification, 3, "magnified")
			T.eq(zoomed.adsFov, 26, "magnified view")
			T.eq(zoomed.reticle, "dot", "the dot's reticle")
			T.truthy(zoomed.adsTime > plain.adsTime, "slower to aim")
			-- Magnified optics have no magnifier slot.
			local scoped = WeaponMods.build("ar556_sentry", { optic = "optic_prism_quad" })
			T.falsy(can(scoped, "optic/magnifier", "magnifier_3x"), "no magnifier behind a 4x")
			T.truthy(can(scoped, "optic/piggyback", "optic_dot_micro"), "piggyback dot on the 4x")
			-- IR: the pointer is invisible (no hip-fire laser), the box is both.
			local ir = WeaponMods.aggregate(
				WeaponMods.build("ar556_sentry", { ["handguard/rail_right"] = "tac_ir_pointer" })
			)
			T.truthy(ir.ir and not ir.laser, "IR only")
			local box = WeaponMods.aggregate(
				WeaponMods.build("ar556_sentry", { ["handguard/rail_right"] = "tac_ir_box" })
			)
			T.truthy(box.ir and box.laser, "visible and IR")
			T.falsy(WeaponMods.aggregate(WeaponMods.build("ar556_sentry")).ir, "no IR from the factory")
			local light = WeaponMods.build("ar556_sentry", { ["handguard/rail_right"] = "tac_light_long" })
			local switched = WeaponMods.build("ar556_sentry", {
				["handguard/rail_right"] = "tac_light_long",
				["handguard/rail_right/switch"] = "sw_pressure",
			})
			T.eq(
				WeaponMods.aggregate(switched).ergonomics,
				WeaponMods.aggregate(light).ergonomics + 2,
				"pressure switch"
			)
		end,
	},
	{
		name = "batch 3 guns have sounds, drop, and the cheaper ones are sold",
		run = function()
			local loot: { [string]: boolean } = {}
			for _, id in LootTables.allItemIds() do
				loot[id] = true
			end
			local sold: { [string]: boolean } = {}
			for _, id in TraderStock.allItemIds() do
				sold[id] = true
			end
			for id in BATCH_3 do
				T.truthy(table.find(SoundBank.WEAPONS, id) ~= nil, `{id} sounds`)
				T.truthy(loot[id], `{id} drops`)
				local stats = Weapons.get(id)
				assert(stats ~= nil, id)
				T.truthy(loot[stats.defaultMag] or stats.internalMag == true, `{id} default mag drops`)
			end
			for _, id in { "bg9_gallant", "vk556_marten", "dk556_osprey", "hn762_halberd", "magnifier_3x" } do
				T.truthy(sold[id], `{id} is sold`)
			end
			-- Some AI carry the new guns.
			local carried: { [string]: boolean } = {}
			for _, specs in AILoadouts.all() do
				for _, spec in specs do
					for _, w in { spec.primary, spec.holster } do
						if w ~= nil then
							carried[w.weapon] = true
						end
					end
				end
			end
			for _, id in { "vk556_marten", "vp9_ferret", "dk556_osprey", "kx300_vigil", "dk46_wasp" } do
				T.truthy(carried[id], `{id} carried by AI`)
			end
		end,
	},
}
