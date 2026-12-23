--!strict
-- Modular gear (GearMods): helmet shells with bolt-on parts (slots by helmet
-- structure), the ear pro / headset rule, quick keys, load-time sanitizing
-- and the retired belts and pouches (Retired), looks and the seed content.
local fs = require("@lune/fs")

local AILoadouts = require("../src/shared/AILoadouts")
local EquipSlots = require("../src/shared/EquipSlots")
local GearArt = require("../src/shared/GearArt")
local GearMods = require("../src/shared/GearMods")
local GearParts = require("../src/shared/GearParts")
local Grid = require("../src/shared/Grid")
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local Retired = require("../src/shared/Retired")
local TraderStock = require("../src/shared/TraderStock")
local Types = require("../src/shared/Types")
local Weight = require("../src/shared/Weight")
local T = require("./TestKit")

type ItemInstance = Types.ItemInstance

local n = 0
local function item(defId: string): ItemInstance
	n += 1
	return { uid = `t-{n}`, defId = defId, stack = 1, foundInRaid = false }
end

local function fit(shell: ItemInstance, slot: string, partId: string): ItemInstance
	local ok, reason = GearMods.canInstall(shell, slot, partId, nil)
	assert(ok, `{partId} in {slot}: {reason}`)
	local part = item(partId)
	GearMods.install(shell, slot, part)
	return part
end

local function near(a: number, b: number, label: string)
	if math.abs(a - b) > 1e-9 then
		error(`{label}: expected {b}, got {a}`, 2)
	end
end

return {
	{
		name = "every gear part has item data, known slots and a mount",
		run = function()
			local all: { [string]: boolean } = {}
			for _, slot in GearParts.HELMET_SLOTS do
				all[slot] = true
				T.truthy(GearArt.MOUNTS[slot] ~= nil, `mount for {slot}`)
			end
			for _, def in GearMods.all() do
				local itemDef = Items.getOrError(def.id)
				T.eq(itemDef.category, "GearPart", def.id)
				T.truthy(#def.slots > 0, `{def.id} slots`)
				for _, slot in def.slots do
					T.truthy(all[slot], `{def.id}: unknown slot {slot}`)
					T.truthy(table.find(itemDef.gearSlots or {}, slot) ~= nil, `{def.id} item lists {slot}`)
				end
			end
			for _, itemDef in Items.all() do
				if itemDef.category == "GearPart" then
					T.truthy(GearMods.get(itemDef.id) ~= nil, `{itemDef.id} has part data`)
				end
			end
		end,
	},
	{
		name = "only helmets are shells: slot lists name real base helmets",
		run = function()
			for id, slots in GearParts.SHELLS do
				local def = Items.getOrError(id)
				T.eq(def.category, "Helmet", `{id} category`)
				T.eq(def.variantOf, nil, `{id} must be a base item`)
				T.truthy(#slots > 0, `{id} has slots`)
				-- Slots keep HELMET_SLOTS order (requirements first) and exist.
				local last = 0
				for _, slot in slots do
					local at = table.find(GearParts.HELMET_SLOTS, slot)
					T.truthy(at ~= nil and at > last, `{id}: {slot} in order`)
					last = at or last
				end
			end
			-- Vests, rigs, armour and backpacks are not modular any more.
			for _, def in Items.all() do
				if def.category ~= "Helmet" then
					T.falsy(GearMods.isShell(def.id), `{def.id} has no gear slots`)
				end
			end
			T.eq(table.concat(GearMods.EQUIP_SLOTS, ","), "helmet", "only the helmet slot")
		end,
	},
	{
		name = "helmet slots follow the shell's structure",
		run = function()
			local function slots(id: string): string
				return table.concat(GearMods.slotsOf(id), " ")
			end
			-- Rail high-cuts (and the railed bump shell): every slot but the
			-- Lynx's own visor.
			local all = table.concat(GearParts.RAIL_HIGHCUT, " ")
			T.eq(slots("helmet_kordava_lynx"), "Goggles Cover Visor", "lynx")
			T.eq(slots("helmet_ballistic"), all, "high-cut")
			T.eq(slots("helmet_tidewater"), `{all} Visor Mandible`, "railed bump")
			-- Mid-cut, no rails: shroud, NVG, goggles, patches, cover.
			for _, id in { "helmet_ridge6", "helmet_ridge6_mandible" } do
				T.eq(slots(id), "Shroud NVG Goggles PatchFront PatchSide Cover", id)
				for _, slot in { "LightLeft", "LightRight", "Strobe", "Counterweight", "EarPro" } do
					T.falsy(GearMods.hasSlot(id, slot), `{id} has no {slot}`)
				end
			end
			-- PASGT-style kevlar and steel pots: goggles and a cover only.
			for _, id in { "helmet_pasgt", "helmet_steelpot", "helmet_sphere" } do
				T.eq(slots(id), "Goggles Cover", id)
			end
			-- Visor and faceplate shells: a side patch and a cover; riot: a patch.
			for _, id in { "helmet_hc4_shield", "helmet_halo_visor", "helmet_anvil" } do
				T.eq(slots(id), "PatchSide Cover", id)
			end
			T.eq(slots("helmet_picket"), "PatchSide", "riot")
			-- Soft headwear: nothing.
			for _, id in
				{ "helmet_beanie", "helmet_cap", "helmet_cap_back", "helmet_fieldcap", "helmet_beret" }
			do
				T.falsy(GearMods.isShell(id), `{id} has no slots`)
			end
			T.falsy(GearMods.isShell("helmet_beret_bk"), "beret variant")
			T.falsy(GearMods.isShell("helmet_patrolcap"), "patrol cap")
			-- Every slot of every structure takes at least one part.
			for id, list in GearParts.SHELLS do
				for _, slot in list do
					local any = false
					for _, def in GearMods.all() do
						if table.find(def.slots, slot) ~= nil then
							any = true
						end
					end
					T.truthy(any, `{id} {slot} takes a part`)
				end
			end
			-- Colour variants share their base's model and slots.
			T.eq(slots("helmet_hc1"), all, "high-cut variant")
			T.eq(slots("helmet_ventline"), slots("helmet_tidewater"), "bump variant")
			T.eq(slots("helmet_visor"), slots("helmet_hc4_shield"), "shield variant")
			T.eq(slots("helmet_ridge6_vd"), slots("helmet_ridge6"), "mid-cut variant")
		end,
	},
	{
		name = "night vision chain: shroud on the helmet, then the mount, then the device",
		run = function()
			local helmet = item("helmet_varrow_hc")
			local ok, reason = GearMods.canInstall(helmet, "NVG", "hp_thermal_mono", nil)
			T.falsy(ok, "no device without the mount")
			T.eq(reason, "needs a Mount first")
			fit(helmet, "Mount", "hp_strake_g24")
			fit(helmet, "NVG", "hp_thermal_mono")
			T.falsy(GearMods.canRemove(helmet, "Mount"), "device still on it")
			-- The arm swings with the device.
			local function mountDown(): boolean
				for _, look in GearMods.lookParts({ helmet = helmet }) do
					if look.slot == "Mount" then
						return look.active == true
					end
				end
				error("no mount drawn")
			end
			T.falsy(mountDown(), "up at first")
			GearMods.setActive(helmet, "NVG", true)
			T.truthy(mountDown(), "down with the device")
			-- Devices that bring their own mount can't share the shroud.
			local other = item("helmet_varrow_hc")
			fit(other, "Shroud", "hp_shroud_bk")
			fit(other, "NVG", "hp_nvg_b7")
			T.falsy(GearMods.canInstall(other, "Mount", "hp_strake_g24", nil), "shroud is taken")
			GearMods.remove(other, "NVG")
			fit(other, "Mount", "hp_strake_g24")
			T.falsy(GearMods.canInstall(other, "NVG", "hp_nvg_b7", nil), "mount is in the way")
			-- Nothing to evict from a good helmet.
			T.eq(#GearMods.sanitize(helmet), 0, "survives a load")
		end,
	},
	{
		name = "fitted parts go only on helmets they were measured for",
		run = function()
			for id, fits in GearParts.FITS do
				local def = GearMods.get(id)
				assert(def ~= nil, `{id} is a gear part`)
				for helmet in fits do
					T.truthy(GearMods.hasSlot(helmet, def.slots[1]), `{helmet} offers {def.slots[1]}`)
				end
			end
			local lynx = item("helmet_kordava_lynx")
			T.falsy(GearMods.canInstall(lynx, "Visor", "hp_faceshield_clear", nil), "shield on a Lynx")
			local rail = item("helmet_varrow_hc")
			T.falsy(GearMods.canInstall(rail, "Visor", "hp_lynx_visor", nil), "Lynx visor on a rail helmet")
			T.falsy(GearMods.hasSlot("helmet_ballistic", "Mount"), "not measured, no slot")
			-- A part saved on a helmet it isn't made for comes off on load.
			rail.mods = { Visor = item("hp_lynx_visor") }
			T.eq(#GearMods.sanitize(rail), 1, "evicted")
		end,
	},
	{
		name = "face shield, jaw guard, night vision mount and face covers don't overlap",
		run = function()
			local shield = item("helmet_varrow_hc")
			fit(shield, "Visor", "hp_faceshield_clear")
			T.falsy(GearMods.canInstall(shield, "Mount", "hp_strake_g24", nil), "mount under a shield")
			T.falsy(GearMods.canInstall(shield, "Mandible", "hp_mandible", nil), "jaw guard under a shield")
			fit(shield, "Shroud", "hp_shroud_bk")
			T.falsy(GearMods.canInstall(shield, "NVG", "hp_nvg_b7", nil), "NVG under a shield")
			local jaw = item("helmet_varrow_hc")
			local ctx = { equipSlot = "helmet", loadout = { faceCover = item("face_strake_m50") } }
			T.falsy(GearMods.canInstall(jaw, "Mandible", "hp_mandible", ctx), "mask worn")
			fit(jaw, "Mandible", "hp_mandible")
			local mask = Items.getOrError("face_strake_respirator")
			T.falsy(EquipSlots.canEquip("faceCover", mask, { helmet = jaw }, Items.get), "jaw guard worn")
			T.truthy(EquipSlots.canEquip("faceCover", mask, { helmet = shield }, Items.get), "shield is fine")
			local hc = Items.getOrError("helmet_varrow_hc")
			T.falsy(
				EquipSlots.canEquip("helmet", hc, { faceCover = item("face_strake_m50") }, Items.get, jaw),
				"helmet with a jaw guard over a mask"
			)
		end,
	},
	{
		name = "a mid-cut takes an NVG but no rail kit; a PASGT no NVG",
		run = function()
			local mid = item("helmet_ridge6")
			fit(mid, "Shroud", "hp_shroud_bk")
			fit(mid, "NVG", "hp_nvg_dual_bk")
			T.eq(GearMods.findSlotFor(mid, "hp_light_rail_tn", nil), nil, "no rails for a light")
			T.eq(GearMods.findSlotFor(mid, "hp_counterweight_cy", nil), nil, "no counterweight mount")
			T.eq(GearMods.findSlotFor(mid, "hp_earpro_od", nil), nil, "no rail ear pro")
			T.eq(GearMods.findSlotFor(mid, "hp_goggles_clear", nil), "Goggles")
			local pasgt = item("helmet_pasgt")
			T.eq(GearMods.findSlotFor(pasgt, "hp_shroud_bk", nil), nil, "no shroud on a PASGT")
			T.eq(GearMods.findSlotFor(pasgt, "hp_cover_multicam", nil), "Cover")
			T.eq(GearMods.findSlotFor(item("helmet_anvil"), "hp_goggles_clear", nil), nil, "faceplate")
			T.eq(GearMods.findSlotFor(item("helmet_picket"), "hp_cover_multicam", nil), nil, "riot")
		end,
	},
	{
		name = "NVG needs a shroud; the shroud stays while an NVG hangs on it",
		run = function()
			local helmet = item("helmet_ballistic")
			local ok, reason = GearMods.canInstall(helmet, "NVG", "hp_nvg_quad_bk", nil)
			T.falsy(ok, "no shroud yet")
			T.eq(reason, "needs a Shroud first")
			fit(helmet, "Shroud", "hp_shroud_bk")
			fit(helmet, "NVG", "hp_nvg_quad_bk")
			T.falsy(GearMods.canInstall(helmet, "NVG", "hp_nvg_dual_bk", nil), "slot taken")
			T.falsy(GearMods.canRemove(helmet, "Shroud"), "NVG still on it")
			T.truthy(GearMods.canRemove(helmet, "NVG"), "NVG comes off")
			local nvg = GearMods.remove(helmet, "NVG")
			T.eq(nvg and nvg.defId, "hp_nvg_quad_bk")
			T.truthy(GearMods.canRemove(helmet, "Shroud"), "now the shroud comes off")
			GearMods.remove(helmet, "Shroud")
			T.eq(helmet.mods, nil, "empty mods table is dropped")
		end,
	},
	{
		name = "parts only go in slots they list and the shell has",
		run = function()
			local helmet = item("helmet_ballistic")
			T.falsy(GearMods.canInstall(helmet, "Cover", "hp_strobe_bk", nil), "strobe is not a cover")
			T.falsy(GearMods.canInstall(helmet, "Placard", "hp_patch_flag_tn", nil), "no such slot")
			T.falsy(GearMods.canInstall(helmet, "Strobe", "bandage", nil), "not a gear part")
			local beanie = item("helmet_beanie")
			T.falsy(GearMods.canInstall(beanie, "Cover", "hp_cover_multicam", nil), "beanie takes nothing")
			-- Lights fill the left rail, then the right.
			T.eq(GearMods.findSlotFor(helmet, "hp_light_rail_tn", nil), "LightLeft")
			fit(helmet, "LightLeft", "hp_light_rail_tn")
			T.eq(GearMods.findSlotFor(helmet, "hp_light_search_bk", nil), "LightRight")
			fit(helmet, "LightRight", "hp_light_search_bk")
			T.eq(GearMods.findSlotFor(helmet, "hp_light_rail_tn", nil), nil, "both rails taken")
			-- Rigs and vests take nothing.
			T.eq(GearMods.findSlotFor(item("carrier_rook"), "hp_patch_flag_tn", nil), nil, "carrier")
			T.eq(GearMods.findSlotFor(item("rig_strap"), "hp_patch_flag_tn", nil), nil, "chest rig")
		end,
	},
	{
		name = "two-state parts switch; plain parts refuse",
		run = function()
			local helmet = item("helmet_ballistic")
			fit(helmet, "Shroud", "hp_shroud_tn")
			local nvg = fit(helmet, "NVG", "hp_nvg_dual_bk")
			T.eq(nvg.active, nil, "fitted flipped up")
			T.truthy(GearMods.setActive(helmet, "NVG", true), "flip down")
			T.eq(nvg.active, true)
			T.truthy(GearMods.helmetStats(helmet).nvgDown, "stats see it down")
			T.truthy(GearMods.setActive(helmet, "NVG", false), "flip up")
			T.eq(nvg.active, nil)
			T.falsy(GearMods.setActive(helmet, "Shroud", true), "a shroud has no switch")
			T.falsy(GearMods.setActive(helmet, "Strobe", true), "empty slot")
			fit(helmet, "LightLeft", "hp_light_search_bk")
			GearMods.setActive(helmet, "LightLeft", true)
			T.eq(GearMods.helmetStats(helmet).lightsOn, 1)
		end,
	},
	{
		name = "helmet weight and balance: NVGs pull forward, a counterweight evens it out",
		run = function()
			local helmet = item("helmet_ballistic")
			local bare = GearMods.helmetStats(helmet)
			T.eq(bare.ergonomics, 0, "bare shell")
			near(bare.weight, Items.getOrError("helmet_ballistic").weight, "bare weight")
			fit(helmet, "Shroud", "hp_shroud_bk")
			fit(helmet, "NVG", "hp_nvg_quad_bk")
			local heavy = GearMods.helmetStats(helmet)
			T.eq(heavy.nvg, "hp_nvg_quad_bk")
			T.eq(heavy.ergonomics, -9, "quad tubes strain the neck")
			near(
				heavy.weight,
				Items.getOrError("helmet_ballistic").weight
					+ Items.getOrError("hp_shroud_bk").weight
					+ Items.getOrError("hp_nvg_quad_bk").weight,
				"parts add weight"
			)
			fit(helmet, "Counterweight", "hp_counterweight_cy")
			local balanced = GearMods.helmetStats(helmet)
			T.eq(balanced.ergonomics, -4, "counterweight takes most of it back")
			T.truthy(balanced.weight > heavy.weight, "but adds weight")
			-- A counterweight with nothing in front is tail-heavy.
			local tail = item("helmet_tidewater")
			fit(tail, "Counterweight", "hp_counterweight_cy")
			T.eq(GearMods.helmetStats(tail).ergonomics, -3, "rear load")
		end,
	},
	{
		name = "helmet ear pro counts as the headset and closes the headset slot",
		run = function()
			local helmet = item("helmet_ballistic")
			fit(helmet, "EarPro", "hp_earpro_comms_bk")
			T.truthy(EquipSlots.hasEarPro(helmet), "has ear pro")
			local headsetDef = Items.getOrError("headset_relay")
			local loadout: { [string]: any } = { helmet = helmet }
			local ok, reason = EquipSlots.canEquip("headset", headsetDef, loadout, Items.get)
			T.falsy(ok, "headset refused")
			T.eq(reason, EquipSlots.EARS_BLOCKED_REASON)
			T.truthy(EquipSlots.blockedByItem("headset", helmet, Items.get), "card shows blocked")
			-- Hearing comes from the ear pro item, which hears like a headset.
			T.eq(GearMods.hearingDefId(loadout), "hp_earpro_comms_bk")
			T.eq(Items.getOrError("hp_earpro_comms_bk").hearing, GearMods.helmetStats(helmet).hearing)
			-- Putting that helmet on over a worn headset is refused.
			local worn: { [string]: any } = { headset = item("headset_relay") }
			ok, reason =
				EquipSlots.canEquip("helmet", Items.getOrError("helmet_ballistic"), worn, Items.get, helmet)
			T.falsy(ok, "helmet with ear pro over a headset")
			T.eq(reason, EquipSlots.EARS_WORN_REASON)
			T.truthy(
				EquipSlots.canEquip(
					"helmet",
					Items.getOrError("helmet_ballistic"),
					worn,
					Items.get,
					item("helmet_ballistic")
				),
				"a helmet without ear pro is fine"
			)
			-- Fitting ear pro to the worn helmet while a headset is worn is refused.
			local bare = item("helmet_ballistic")
			worn.helmet = bare
			ok, reason =
				GearMods.canInstall(bare, "EarPro", "hp_earpro_od", { equipSlot = "helmet", loadout = worn })
			T.falsy(ok, "ear pro over a headset")
			T.eq(reason, GearMods.HEADSET_WORN_REASON)
			T.truthy(
				GearMods.canInstall(bare, "EarPro", "hp_earpro_od", nil),
				"fine on a helmet in the stash"
			)
			T.eq(GearMods.hearingDefId(worn), "headset_relay", "headset hearing")
			-- A saved profile with both: the headset comes off.
			local saved: { [string]: any } = { helmet = helmet, headset = item("headset_relay") }
			local evicted = EquipSlots.sanitize(saved, Items.get)
			T.eq(saved.headset, nil, "headset evicted")
			T.eq(#evicted, 1)
			-- Looks: the headset is not drawn under ear pro.
			local looks = EquipSlots.wornLooks({ helmet = helmet }, { headset = "headset_comms" }, Items.get)
			T.eq(looks.headset, nil, "no headset look under ear pro")
		end,
	},
	{
		name = "every quick key is always open",
		run = function()
			local loadout: { [string]: any } = {}
			T.eq(GearMods.quickSlotCount(loadout), #GearMods.QUICK_KEYS, "all keys with no gear")
			T.truthy(GearMods.quickKeyOpen(loadout, "9"), "9 open without pouches")
			T.falsy(GearMods.quickKeyOpen(loadout, "x"), "not a key")
			T.eq(#GearMods.QUICK_KEYS, 6, "keys 4-9")
			loadout.rig = item("carrier_rook")
			loadout.helmet = item("helmet_ballistic")
			T.eq(GearMods.quickSlotCount(loadout), 6, "gear changes nothing")
		end,
	},
	{
		name = "weight counts fitted helmet parts",
		run = function()
			local helmet = item("helmet_ballistic")
			fit(helmet, "Shroud", "hp_shroud_bk")
			near(
				Weight.ofItem(helmet),
				Items.getOrError("helmet_ballistic").weight + Items.getOrError("hp_shroud_bk").weight,
				"helmet weight"
			)
			near(GearMods.weight(helmet), Weight.ofItem(helmet), "GearMods.weight")
		end,
	},
	{
		name = "sanitize takes out parts that don't belong",
		run = function()
			local helmet = item("helmet_pasgt")
			helmet.mods = {
				NVG = item("hp_nvg_quad_bk"), -- PASGT has no NVG slot
				Cover = item("hp_cover_multicam"),
				PatchSide = item("hp_patch_flag_tn"), -- lost with the structure table
				Goggles = item("bandage"), -- not a gear part
			}
			local out = GearMods.sanitize(helmet)
			T.eq(#out, 3, "three evicted")
			T.truthy(helmet.mods ~= nil and helmet.mods.Cover ~= nil, "cover stays")
			-- An NVG whose shroud is gone.
			local rail = item("helmet_ballistic")
			rail.mods = { NVG = item("hp_nvg_mono_od") }
			out = GearMods.sanitize(rail)
			T.eq(#out, 1, "orphan NVG")
			T.eq(rail.mods, nil, "nothing left")
			-- A light saved in a slot it doesn't list.
			local wrong = item("helmet_ballistic")
			wrong.mods = { Strobe = item("hp_light_rail_tn") }
			T.eq(#GearMods.sanitize(wrong), 1, "light in the strobe slot")
		end,
	},
	{
		name = "old saves: belts and pouches go, what they held goes to the stash",
		run = function()
			-- A save from the modular-pouch days: a worn belt with a filled
			-- pouch, a carrier with a placard holding a mag, loose pouches and
			-- a belt in the stash, a helmet part on a slot the helmet lost.
			local bandage = item("bandage")
			local mag = item("mag_ar_30")
			local tq = item("tourniquet")
			local holster = item("pc_holster_bk")
			local dump = item("pc_dump_cy")
			dump.contents = Grid.new(2, 2)
			Grid.place(dump.contents, bandage, { x = 0, y = 0, rotated = false })
			local belt = item("belt_cobra")
			belt.mods = { Holster = holster, Dump = dump }
			local placard = item("pc_placard_triple_cy")
			placard.contents = { width = 3, height = 2, entries = {} }
			placard.contents.entries[mag.uid] = { item = mag, placement = { x = 0, y = 0, rotated = false } }
			local carrier = item("carrier_rook")
			carrier.mods = { Placard = placard }
			local helmet = item("helmet_ridge6")
			local light = item("hp_light_rail_tn")
			helmet.mods = { Shroud = item("hp_shroud_bk"), LightLeft = light }
			local stash = Grid.new(10, 10)
			Grid.place(stash, item("bandage"), { x = 0, y = 0, rotated = false })
			-- Retired ids can't go through Grid (unknown footprint): raw entries.
			local oldPouch = item("pc_med_cy")
			oldPouch.contents = { width = 2, height = 1, entries = {} }
			oldPouch.contents.entries[tq.uid] = { item = tq, placement = { x = 0, y = 0, rotated = false } }
			stash.entries[oldPouch.uid] = { item = oldPouch, placement = { x = 5, y = 5, rotated = false } }
			local oldBelt = item("belt_duty")
			stash.entries[oldBelt.uid] = { item = oldBelt, placement = { x = 7, y = 7, rotated = false } }
			local profile = {
				stash = stash,
				secure = Grid.new(2, 2),
				loadout = {
					pockets = Grid.new(4, 1),
					quickSlots = {},
					belt = belt,
					rig = carrier,
					helmet = helmet,
				} :: { [string]: any },
			}
			local loose = Retired.sweep(profile)
			T.eq(profile.loadout.belt, nil, "belt slot emptied")
			T.eq(carrier.mods, nil, "placard off the carrier")
			T.eq(stash.entries[oldPouch.uid], nil, "retired pouch gone from the stash")
			T.eq(stash.entries[oldBelt.uid], nil, "retired belt gone from the stash")
			T.truthy(helmet.mods ~= nil and helmet.mods.Shroud ~= nil, "shroud stays on the mid-cut")
			T.eq(helmet.mods and helmet.mods.LightLeft, nil, "light comes off the mid-cut")
			local got: { [string]: boolean } = {}
			for _, it in loose do
				T.truthy(Items.get(it.defId) ~= nil, `{it.defId} is a known item`)
				got[it.uid] = true
			end
			T.truthy(got[bandage.uid], "bandage from the belt's dump pouch")
			T.truthy(got[mag.uid], "mag from the placard")
			T.truthy(got[tq.uid], "tourniquet from the stashed pouch")
			T.truthy(got[light.uid], "light from the helmet")
			T.eq(#loose, 4, "nothing else")
			-- Every loose item now fits through Grid (the caller stashes them).
			for _, it in loose do
				T.truthy(Grid.autoPlace(stash, it) ~= nil, `{it.defId} stashed`)
			end
			-- A second load changes nothing.
			T.eq(#Retired.sweep(profile), 0, "idempotent")
		end,
	},
	{
		name = "looks list every fitted part with its state",
		run = function()
			local helmet = item("helmet_ballistic")
			fit(helmet, "Shroud", "hp_shroud_bk")
			fit(helmet, "NVG", "hp_nvg_quad_bk")
			GearMods.setActive(helmet, "NVG", true)
			local parts = GearMods.lookParts({ helmet = helmet })
			T.eq(#parts, 2)
			T.eq(parts[1].on, "helmet")
			T.eq(parts[1].slot, "Shroud")
			T.eq(parts[2].id, "hp_nvg_quad_bk")
			T.eq(parts[2].active, true)
			local key = GearMods.lookKey(parts)
			GearMods.setActive(helmet, "NVG", false)
			T.truthy(
				GearMods.lookKey(GearMods.lookParts({ helmet = helmet })) ~= key,
				"state changes the key"
			)
			T.eq(GearArt.attachmentName("NVG"), "NVG", "attachment named after the slot")
			T.truthy(GearArt.MOUNTS.NVG.activeOffset ~= nil, "NVG has a down position")
		end,
	},
	{
		name = "AI part specs fit their shells",
		run = function()
			local checked = 0
			for name, specs in AILoadouts.all() do
				for i, spec in specs do
					local parts = spec.helmetParts
					if parts ~= nil then
						local shellId = spec.helmet
						assert(shellId ~= nil, `{name} #{i}: parts without a helmet`)
						local ok, reason = GearMods.fit(item(shellId), parts, item)
						T.truthy(ok, `{name} #{i} {shellId}: {reason}`)
						checked += 1
					end
				end
			end
			T.truthy(checked >= 4, `checked {checked}`)
		end,
	},
	{
		name = "seed content is named by colour and can be found or bought",
		run = function()
			local seen: { [string]: boolean } = {}
			for _, id in LootTables.allItemIds() do
				seen[id] = true
			end
			for _, id in TraderStock.allItemIds() do
				seen[id] = true
			end
			local parts = 0
			for _, def in Items.all() do
				if def.category == "GearPart" then
					-- Retired parts (cut as items) have no source; everything else does.
					if GearParts.RETIRED[def.id] then
						T.falsy(seen[def.id] == true, `{def.id} is retired but still has a source`)
					else
						T.truthy(seen[def.id] == true, `{def.id} has no source`)
					end
					T.truthy(def.colour ~= nil and def.product ~= nil, `{def.id} is a colourway`)
					T.eq(string.sub(def.id, 1, 3), "hp_", `{def.id} is a helmet part`)
					parts += 1
				end
			end
			T.eq(parts, 28, "helmet parts")
			-- The belts and pouches are gone for good.
			for _, id in { "belt_cobra", "belt_duty", "pc_placard_triple_cy", "pc_med_cy", "pc_holster_bk" } do
				T.eq(Items.get(id), nil, `{id} retired`)
				T.falsy(seen[id], `{id} has no source`)
			end
		end,
	},
	{
		name = "the modular art brief lists every part and slot attachment",
		run = function()
			local brief = fs.readFile("docs/art/gear-modular-requests.md")
			for _, def in Items.all() do
				if def.category == "GearPart" then
					T.truthy(string.find(brief, `**{def.id}**`, 1, true), `{def.id} in the brief`)
				end
			end
			for _, slot in GearParts.HELMET_SLOTS do
				T.truthy(string.find(brief, `\`{slot}\``, 1, true), `{slot} attachment in the brief`)
			end
			for _, gone in { "pc_", "belt_cobra", "belt_duty", "`Placard`", "`MagPouch`" } do
				T.falsy(string.find(brief, gone, 1, true), `{gone} gone from the brief`)
			end
			for id in GearParts.SHELLS do
				T.truthy(string.find(brief, id, 1, true), `shell {id} in the brief`)
			end
		end,
	},
}
