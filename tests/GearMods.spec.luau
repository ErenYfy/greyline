--!strict
-- Modular gear (GearMods): helmet shells with bolt-on parts, carrier / rig /
-- belt pouches, the ear pro / headset rule, quick-slot capacity, pouch grids,
-- load-time sanitizing, looks and the seed content.
local fs = require("@lune/fs")

local AILoadouts = require("../src/shared/AILoadouts")
local ArmorSlots = require("../src/shared/ArmorSlots")
local EquipSlots = require("../src/shared/EquipSlots")
local GearArt = require("../src/shared/GearArt")
local GearMods = require("../src/shared/GearMods")
local GearParts = require("../src/shared/GearParts")
local Grid = require("../src/shared/Grid")
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local TraderStock = require("../src/shared/TraderStock")
local Trading = require("../src/shared/Trading")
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

local SHELL_CATEGORIES = { Helmet = true, Rig = true, Armor = true, Belt = true }

return {
	{
		name = "every gear part has item data, known slots and a mount",
		run = function()
			local all: { [string]: boolean } = {}
			for _, list in { GearParts.HELMET_SLOTS, GearParts.CARRIER_SLOTS, GearParts.BELT_SLOTS } do
				for _, slot in list do
					all[slot] = true
					T.truthy(GearArt.MOUNTS[slot] ~= nil, `mount for {slot}`)
				end
			end
			for _, def in GearMods.all() do
				local itemDef = Items.getOrError(def.id)
				T.eq(itemDef.category, "GearPart", def.id)
				T.truthy(#def.slots > 0, `{def.id} slots`)
				for _, slot in def.slots do
					T.truthy(all[slot], `{def.id}: unknown slot {slot}`)
					T.truthy(table.find(itemDef.gearSlots or {}, slot) ~= nil, `{def.id} item lists {slot}`)
				end
				if def.grid ~= nil then
					T.truthy(def.grid.width >= 1 and def.grid.height >= 1, `{def.id} grid`)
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
		name = "shell slot lists name real base items of shell categories",
		run = function()
			for id, slots in GearParts.SHELLS do
				local def = Items.getOrError(id)
				T.truthy(SHELL_CATEGORIES[def.category], `{id} category {def.category}`)
				T.eq(def.variantOf, nil, `{id} must be a base item`)
				T.truthy(#slots > 0, `{id} has slots`)
			end
			-- Every belt can take something.
			for _, def in Items.all() do
				if def.category == "Belt" then
					T.truthy(GearMods.isShell(def.id), `{def.id} has belt slots`)
				end
			end
		end,
	},
	{
		name = "helmet shells: rails, full-cut and soft headwear",
		run = function()
			T.eq(#GearMods.slotsOf("helmet_ballistic"), 11, "high-cut has every slot")
			T.eq(#GearMods.slotsOf("helmet_tidewater"), 11, "bump has every slot")
			local pasgt = GearMods.slotsOf("helmet_pasgt")
			T.eq(#pasgt, 3, "PASGT slots")
			for _, slot in { "Goggles", "Cover", "PatchSide" } do
				T.truthy(table.find(pasgt, slot) ~= nil, `PASGT has {slot}`)
			end
			T.falsy(GearMods.hasSlot("helmet_pasgt", "NVG"), "no NVG on PASGT")
			T.falsy(GearMods.isShell("helmet_beanie"), "beanie has no slots")
			T.falsy(GearMods.isShell("helmet_cap"), "cap has no slots")
			T.falsy(GearMods.isShell("helmet_fieldcap"), "boonie has no slots")
			T.falsy(GearMods.isShell("helmet_beret"), "beret has no slots")
			T.falsy(GearMods.isShell("helmet_beret_bk"), "beret variant has no slots")
			T.falsy(GearMods.isShell("helmet_patrolcap"), "patrol cap has no slots")
			T.falsy(GearMods.isShell("helmet_cap_back"), "backwards cap has no slots")
			-- Colour variants share their base's model and slots.
			T.eq(#GearMods.slotsOf("helmet_hc1"), 11, "tan variant")
			T.eq(#GearMods.slotsOf("helmet_ventline"), 11, "black bump variant")
			-- Face plates and shields leave no room for goggles or ear pro.
			T.falsy(GearMods.hasSlot("helmet_anvil", "Goggles"), "anvil goggles")
			T.falsy(GearMods.hasSlot("helmet_ridge6", "EarPro"), "mid-cut covers the ears")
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
			T.falsy(
				GearMods.canInstall(helmet, "Placard", "pc_placard_triple_cy", nil),
				"no placard on a helmet"
			)
			T.falsy(GearMods.canInstall(helmet, "Strobe", "bandage", nil), "not a gear part")
			local beanie = item("helmet_beanie")
			T.falsy(GearMods.canInstall(beanie, "Cover", "hp_cover_multicam", nil), "beanie takes nothing")
			-- Lights fill the left rail, then the right.
			T.eq(GearMods.findSlotFor(helmet, "hp_light_rail_tn", nil), "LightLeft")
			fit(helmet, "LightLeft", "hp_light_rail_tn")
			T.eq(GearMods.findSlotFor(helmet, "hp_light_search_bk", nil), "LightRight")
			fit(helmet, "LightRight", "hp_light_search_bk")
			T.eq(GearMods.findSlotFor(helmet, "hp_light_rail_tn", nil), nil, "both rails taken")
			-- A placard only fits carriers, not plain chest rigs.
			T.truthy(GearMods.findSlotFor(item("carrier_rook"), "pc_placard_triple_cy", nil) == "Placard")
			T.eq(GearMods.findSlotFor(item("rig_strap"), "pc_placard_triple_cy", nil), nil, "chest rig")
			T.eq(GearMods.findSlotFor(item("belt_cobra"), "pc_holster_bk", nil), "Holster")
		end,
	},
	{
		name = "pouches get a grid while fitted and come off only when empty",
		run = function()
			local rig = item("carrier_rook")
			local pouch = fit(rig, "LeftSide", "pc_med_cy")
			local grid = pouch.contents
			assert(grid ~= nil, "pouch grid")
			T.eq(grid.width, 2)
			T.eq(grid.height, 1)
			T.truthy(Grid.autoPlace(grid, item("bandage")) ~= nil, "bandage fits")
			local ok, reason = GearMods.canRemove(rig, "LeftSide")
			T.falsy(ok, "not while full")
			T.eq(reason, "empty the pouch first")
			for uid in grid.entries do
				Grid.remove(grid, uid)
			end
			T.truthy(GearMods.canRemove(rig, "LeftSide"), "empty now")
			local loose = GearMods.remove(rig, "LeftSide")
			assert(loose ~= nil, "removed")
			T.eq(loose.contents, nil, "loose pouches carry no grid")
			-- A holster has no grid.
			local belt = item("belt_duty")
			T.eq(fit(belt, "Holster", "pc_holster_bk").contents, nil, "holster")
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
		name = "the belt slot takes belts only",
		run = function()
			T.truthy(table.find(EquipSlots.LIST, "belt") ~= nil, "belt slot exists")
			T.truthy(EquipSlots.accepts("belt", Items.getOrError("belt_cobra")), "cobra")
			T.truthy(EquipSlots.accepts("belt", Items.getOrError("belt_duty")), "duty")
			T.falsy(EquipSlots.accepts("belt", Items.getOrError("rig_beltline")), "a rig is not a belt")
			T.falsy(EquipSlots.accepts("rig", Items.getOrError("belt_cobra")), "a belt is not a rig")
		end,
	},
	{
		name = "every quick key is always open; pouches expose grids by id",
		run = function()
			local loadout: { [string]: any } = {}
			T.eq(GearMods.quickSlotCount(loadout), #GearMods.QUICK_KEYS, "all keys with no gear")
			T.truthy(GearMods.quickKeyOpen(loadout, "9"), "9 open without pouches")
			T.falsy(GearMods.quickKeyOpen(loadout, "x"), "not a key")
			local rig = item("carrier_rook")
			fit(rig, "LeftChest", "pc_tq_bk")
			loadout.rig = rig
			local belt = item("belt_cobra")
			fit(belt, "MagPouch", "pc_frag_od")
			fit(belt, "Dump", "pc_med_cy")
			loadout.belt = belt
			T.eq(GearMods.quickSlotCount(loadout), #GearMods.QUICK_KEYS, "pouches change nothing")
			-- Pouch grids, rig first, in slot order.
			local grids = GearMods.pouchGrids(loadout)
			T.eq(#grids, 3)
			T.eq(grids[1].id, "gear:rig/LeftChest")
			T.eq(grids[2].id, "gear:belt/Dump")
			T.eq(grids[3].id, "gear:belt/MagPouch")
			T.eq(GearMods.pouchGrid(loadout, "gear:belt/Dump"), grids[2].grid)
			T.eq(GearMods.pouchGrid(loadout, "gear:belt/Holster"), nil, "empty slot")
			T.eq(GearMods.pouchGrid(loadout, "gear:stash/Dump"), nil, "not an equip slot")
			T.eq(GearMods.pouchGrid(loadout, "gear:belt/../x"), nil, "malformed")
			local equipSlot, slot = GearMods.parseGridId("gear:rig/LeftChest")
			T.eq(equipSlot, "rig")
			T.eq(slot, "LeftChest")
			T.truthy(GearMods.holdsGrids(belt), "a belt with pouches is a container")
			T.falsy(GearMods.holdsGrids(item("belt_duty")), "an empty belt is not")
		end,
	},
	{
		name = "weight counts parts and what the pouches hold",
		run = function()
			local rig = item("rig_strap")
			local pouch = fit(rig, "LeftSide", "pc_mag_double_cy")
			local contents = pouch.contents
			assert(contents ~= nil, "grid")
			Grid.autoPlace(contents, item("mag_ar_30"))
			near(
				Weight.ofItem(rig),
				Items.getOrError("rig_strap").weight
					+ Items.getOrError("pc_mag_double_cy").weight
					+ Items.getOrError("mag_ar_30").weight,
				"rig weight"
			)
			near(GearMods.weight(rig), Weight.ofItem(rig), "GearMods.weight")
		end,
	},
	{
		name = "traders refuse gear with full pouches and pay for fitted parts",
		run = function()
			local rig = item("rig_split6")
			local bare = Trading.sellPrice("quartermaster", rig)
			local pouch = fit(rig, "LeftChest", "pc_radio_bk")
			local fitted = Trading.sellPrice("quartermaster", rig)
			T.truthy(bare ~= nil and fitted ~= nil and fitted > bare, "parts add value")
			Grid.autoPlace(pouch.contents :: Types.GridState, item("bandage"))
			local price, reason = Trading.sellPrice("quartermaster", rig)
			T.eq(price, nil, "full pouch")
			T.eq(reason, "Empty its pouches first.")
		end,
	},
	{
		name = "the armour / rig slot rule still holds with pouches fitted",
		run = function()
			local carrier = item("carrier_hold6")
			fit(carrier, "Placard", "pc_placard_triple_cy")
			T.truthy(ArmorSlots.armorBlocked({ rig = carrier }), "armoured rig still fills the armour slot")
			local plain = item("rig_split6")
			fit(plain, "Flap", "pc_dump_cy")
			T.falsy(ArmorSlots.armorBlocked({ rig = plain }), "plain rig still goes over armour")
		end,
	},
	{
		name = "sanitize takes out parts that don't belong",
		run = function()
			local helmet = item("helmet_pasgt")
			helmet.mods = {
				NVG = item("hp_nvg_quad_bk"), -- PASGT has no NVG slot
				Cover = item("hp_cover_multicam"),
				PatchSide = item("bandage"), -- not a gear part
			}
			local out = GearMods.sanitize(helmet)
			T.eq(#out, 2, "two evicted")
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
		name = "looks list every fitted part with its state",
		run = function()
			local helmet = item("helmet_ballistic")
			fit(helmet, "Shroud", "hp_shroud_bk")
			fit(helmet, "NVG", "hp_nvg_quad_bk")
			GearMods.setActive(helmet, "NVG", true)
			local belt = item("belt_cobra")
			fit(belt, "Holster", "pc_holster_bk")
			local parts = GearMods.lookParts({ helmet = helmet, belt = belt })
			T.eq(#parts, 3)
			T.eq(parts[1].on, "helmet")
			T.eq(parts[1].slot, "Shroud")
			T.eq(parts[2].id, "hp_nvg_quad_bk")
			T.eq(parts[2].active, true)
			T.eq(parts[3].on, "belt")
			local key = GearMods.lookKey(parts)
			GearMods.setActive(helmet, "NVG", false)
			T.truthy(
				GearMods.lookKey(GearMods.lookParts({ helmet = helmet, belt = belt })) ~= key,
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
					for _, pair in
						{
							{ spec.helmet, spec.helmetParts },
							{ spec.rig, spec.rigParts },
							{ spec.belt, spec.beltParts },
						} :: { { any } }
					do
						local shellId: string?, parts: { [string]: string }? = pair[1], pair[2]
						if parts ~= nil then
							assert(shellId ~= nil, `{name} #{i}: parts without a shell`)
							local ok, reason = GearMods.fit(item(shellId), parts, item)
							T.truthy(ok, `{name} #{i} {shellId}: {reason}`)
							checked += 1
						end
					end
					if spec.belt ~= nil then
						T.eq(Items.getOrError(spec.belt).category, "Belt", `{name} #{i} belt`)
					end
				end
			end
			T.truthy(checked >= 5, `checked {checked}`)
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
			local parts, pouches, belts = 0, 0, 0
			for _, def in Items.all() do
				if def.category == "GearPart" or def.category == "Belt" then
					T.truthy(seen[def.id], `{def.id} has a source`)
					T.truthy(def.colour ~= nil and def.product ~= nil, `{def.id} is a colourway`)
					if def.category == "Belt" then
						belts += 1
					elseif string.sub(def.id, 1, 3) == "hp_" then
						parts += 1
					else
						pouches += 1
					end
				end
			end
			T.truthy(parts >= 12, `helmet parts {parts}`)
			T.truthy(pouches >= 12, `pouches {pouches}`)
			T.truthy(belts >= 1, `belts {belts}`)
		end,
	},
	{
		name = "the modular art brief lists every part, belt and slot attachment",
		run = function()
			local brief = fs.readFile("docs/art/gear-modular-requests.md")
			for _, def in Items.all() do
				if def.category == "GearPart" or def.category == "Belt" then
					T.truthy(string.find(brief, `**{def.id}**`, 1, true), `{def.id} in the brief`)
				end
			end
			for _, list in { GearParts.HELMET_SLOTS, GearParts.CARRIER_SLOTS, GearParts.BELT_SLOTS } do
				for _, slot in list do
					T.truthy(string.find(brief, `\`{slot}\``, 1, true), `{slot} attachment in the brief`)
				end
			end
			for id in GearParts.SHELLS do
				T.truthy(string.find(brief, id, 1, true), `shell {id} in the brief`)
			end
		end,
	},
}
