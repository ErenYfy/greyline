--!strict
local AILoadouts = require("../src/shared/AILoadouts")
local Items = require("../src/shared/Items")
local LootTables = require("../src/shared/LootTables")
local Types = require("../src/shared/Types")
local WeaponMods = require("../src/shared/WeaponMods")
local Weapons = require("../src/shared/Weapons")
local T = require("./TestKit")

type ItemInstance = Types.ItemInstance

local function near(actual: number, expected: number, label: string?)
	if math.abs(actual - expected) > 1e-6 then
		error(`{label or "value"}: expected {expected}, got {actual}`, 2)
	end
end

local function item(uid: string, defId: string): ItemInstance
	return { uid = uid, defId = defId, stack = 1, foundInRaid = false }
end

local function mod(id: string): Types.ModDef
	local def = WeaponMods.get(id)
	assert(def ~= nil, id)
	return def
end

local function count(t: { [string]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- Every id a `fits` list may name: weapons, platforms and parts.
local function knownRef(id: string): boolean
	if Weapons.get(id) ~= nil or WeaponMods.get(id) ~= nil then
		return true
	end
	for _, stats in Weapons.all() do
		if stats.platform == id then
			return true
		end
	end
	for _, def in WeaponMods.all() do
		if def.platform == id then
			return true
		end
	end
	return false
end

return {
	---------------------------------------------------------------- data integrity
	{
		name = "every part has a matching Items entry and every Mod item is a part",
		run = function()
			local parts = WeaponMods.all()
			T.truthy(#parts >= 180, `part count {#parts}`)
			for _, def in parts do
				local itemDef = Items.getOrError(def.id)
				T.eq(itemDef.category, "Mod", `{def.id} category`)
				T.eq(itemDef.modSlot, def.slot, `{def.id} modSlot`)
				T.truthy(itemDef.weight > 0 and itemDef.basePrice > 0, `{def.id} weight and price`)
				T.eq(itemDef.maxStack, 1, `{def.id} not stackable`)
				if def.slot == "optic" then
					T.truthy(
						def.magnification ~= nil and def.adsFov ~= nil and def.reticle ~= nil,
						`{def.id} optic data`
					)
				end
			end
			for _, def in Items.all() do
				if def.category == "Mod" then
					T.truthy(WeaponMods.get(def.id) ~= nil, `item {def.id} has part data`)
				end
			end
		end,
	},
	{
		name = "every fits / conflicts reference exists and every part has somewhere to go",
		run = function()
			-- All slot types any weapon or part offers, with their tags.
			local offered: { Types.SlotDef } = {}
			for _, stats in Weapons.all() do
				for _, s in stats.slots do
					table.insert(offered, s)
				end
			end
			local tags: { [string]: boolean } = {}
			for _, def in WeaponMods.all() do
				for _, s in def.slots or {} do
					table.insert(offered, s)
				end
				for _, tag in def.tags or {} do
					tags[tag] = true
				end
			end
			for _, def in WeaponMods.all() do
				for _, ref in def.fits or {} do
					T.truthy(knownRef(ref), `{def.id} fits unknown {ref}`)
				end
				for _, ref in def.conflicts or {} do
					T.truthy(WeaponMods.get(ref) ~= nil or tags[ref], `{def.id} conflicts with unknown {ref}`)
				end
				local somewhere = false
				for _, s in offered do
					if WeaponMods.slotAccepts(s, def) then
						somewhere = true
						break
					end
				end
				T.truthy(somewhere, `{def.id} ({def.slot}) has a slot that takes it`)
			end
			-- Child slot names are unique per part / weapon.
			local function unique(owner: string, slots: { Types.SlotDef })
				local seen: { [string]: boolean } = {}
				for _, s in slots do
					T.falsy(seen[s.name], `{owner} repeats slot {s.name}`)
					seen[s.name] = true
					T.truthy(WeaponMods.splitPath(s.name) ~= nil, `{owner} slot name {s.name}`)
					T.truthy(#s.types >= 1, `{owner} {s.name} takes something`)
				end
			end
			for _, stats in Weapons.all() do
				unique(stats.itemId, stats.slots)
			end
			for _, def in WeaponMods.all() do
				unique(def.id, def.slots or {})
			end
		end,
	},
	{
		name = "no slot cycles: no part can end up nested inside itself",
		run = function()
			-- Graph: part -> parts that its child slots accept (type and tags). A
			-- cycle would let a tree grow forever; MAX_DEPTH also caps it, but the
			-- data must not need that.
			local edges: { [string]: { [string]: boolean } } = {}
			for _, def in WeaponMods.all() do
				local from: { [string]: boolean } = {}
				edges[def.id] = from
				for _, s in def.slots or {} do
					for _, other in WeaponMods.all() do
						if WeaponMods.slotAccepts(s, other) then
							from[other.id] = true
						end
					end
				end
			end
			local state: { [string]: string } = {}
			local function visit(node: string, trail: string)
				if state[node] == "done" then
					return
				end
				T.falsy(state[node] == "open", `slot cycle: {trail}`)
				state[node] = "open"
				for nextType in edges[node] or {} do
					visit(nextType, `{trail} -> {nextType}`)
				end
				state[node] = "done"
			end
			for node in edges do
				visit(node, node)
			end
			-- And the adapter can't take itself.
			local rifle = WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_18",
				["barrel/gasblock"] = "gas_sentry_low",
				["barrel/muzzle"] = "adapter_wide_556",
			})
			T.falsy(
				(WeaponMods.canAttach(rifle, "barrel/muzzle/muzzle", "adapter_wide_556")),
				"no adapter chain"
			)
		end,
	},
	{
		name = "every weapon's factory build is complete, valid and neutral",
		run = function()
			for _, stats in Weapons.all() do
				local weapon = WeaponMods.build(stats.itemId)
				local complete, missing = WeaponMods.isComplete(weapon)
				T.truthy(complete, `{stats.itemId} complete (missing {missing})`)
				T.eq(
					count(WeaponMods.flatten(weapon)),
					count(stats.defaultParts),
					`{stats.itemId} all defaults in`
				)
				for path, partId in stats.defaultParts do
					T.eq(WeaponMods.flatten(weapon)[path], partId, `{stats.itemId} {path}`)
					local def = mod(partId)
					T.falsy(
						def.recoil
							or def.ergonomics
							or def.adsTime
							or def.velocity
							or def.spread
							or def.loudness,
						`{partId} factory part is neutral`
					)
				end
				-- Factory weight = the weapon's old all-in weight; handling = the base stats.
				local h = WeaponMods.aggregate(weapon)
				near(h.recoilVertical, stats.recoil, `{stats.itemId} recoil`)
				near(h.recoilHorizontal, stats.recoilHorizontal)
				near(h.ergonomics, stats.ergonomics)
				near(h.adsTime, stats.adsTime * (1 - (stats.ergonomics - 50) / 200), `{stats.itemId} ads`)
				-- A rifle without iron sights ships with a scope, which sets the view.
				local factoryOptic = if stats.defaultParts.optic then mod(stats.defaultParts.optic) else nil
				if factoryOptic ~= nil then
					T.eq(h.adsFov, factoryOptic.adsFov)
					T.eq(h.magnification, factoryOptic.magnification)
					T.eq(h.reticle, factoryOptic.reticle)
				else
					T.eq(h.adsFov, stats.adsFov)
					T.eq(h.magnification, 1)
					T.eq(h.reticle, nil)
				end
				T.eq(h.loudness, stats.loudness or 1)
				T.eq(h.velocity, 1)
				T.eq(h.spread, 1)
				T.falsy(h.light or h.laser, "no extras")
				T.eq(h.suppressed, stats.loudness ~= nil, `{stats.itemId} suppressed only when integral`)
			end
			local factoryWeight: { [string]: number } = {
				p9_warden = 0.8,
				ar556_sentry = 3.2,
				m12_harrow = 3.4,
				k45_bramble = 2.6,
				sr308_longrun = 4.6,
				b338_ridge = 6.8, -- with its factory scope
			}
			for id, kg in factoryWeight do
				near(WeaponMods.aggregate(WeaponMods.build(id)).weight, kg, `{id} factory weight`)
			end
		end,
	},
	{
		name = "AI weapon parts install cleanly and stay complete",
		run = function()
			local function check(key: string, w: AILoadouts.WeaponSpec?)
				local mods = if w ~= nil then w.mods else nil
				if w == nil or mods == nil then
					return
				end
				local ok, weapon = pcall(WeaponMods.build, w.weapon, mods)
				T.truthy(ok, `{key} {w.weapon}: {weapon}`)
				if ok then
					T.truthy((WeaponMods.isComplete(weapon)), `{key} {w.weapon} complete`)
				end
			end
			for key, specs in AILoadouts.all() do
				for _, spec in specs do
					check(key, spec.primary)
					check(key, spec.holster)
				end
			end
		end,
	},
	{
		name = "every part drops somewhere",
		run = function()
			local seen: { [string]: boolean } = {}
			for _, id in LootTables.allItemIds() do
				seen[id] = true
			end
			for _, def in WeaponMods.all() do
				T.truthy(seen[def.id], `{def.id} is in a loot table`)
			end
		end,
	},
	---------------------------------------------------------------- paths and walking
	{
		name = "paths split and join; bad paths are refused",
		run = function()
			local seg = WeaponMods.splitPath("handguard/rail_top/optic") :: { string }
			T.eq(#seg, 3)
			T.eq(seg[2], "rail_top")
			T.eq(WeaponMods.joinPath(seg), "handguard/rail_top/optic")
			for _, bad in { "", "/", "a//b", "a/", "../x", "a b", "a/b/c/d/e/f/g/h/i" } do
				T.eq(WeaponMods.splitPath(bad), nil, `bad path "{bad}"`)
			end
		end,
	},
	{
		name = "walk, slotTree, openSlots, flatten and fromFlat agree",
		run = function()
			local rifle = WeaponMods.build("ar556_sentry", {
				optic = "mount_riser_q",
				["optic/optic"] = "optic_holo_box",
				["handguard/rail_bottom"] = "grip_vert_post",
			})
			local walked = WeaponMods.walk(rifle)
			-- Parents come before their children.
			local index: { [string]: number } = {}
			for i, e in walked do
				index[e.path] = i
				T.eq(e.depth, #e.segments)
			end
			T.truthy(index["optic"] < index["optic/optic"], "mount before its optic")
			T.truthy(index["barrel"] < index["barrel/gasblock"], "barrel before gas block")
			local flat = WeaponMods.flatten(rifle)
			T.eq(flat["optic/optic"], "optic_holo_box")
			T.eq(flat["handguard/rail_bottom"], "grip_vert_post")
			T.eq(count(flat), #walked)
			T.eq(#WeaponMods.modIdsOf(rifle), #walked)
			-- Every walked part is in the slot tree; open slots are the empty ones.
			local open = WeaponMods.openSlots(rifle)
			T.eq(#WeaponMods.slotTree(rifle), #walked + #open)
			local openPaths: { [string]: boolean } = {}
			for _, s in open do
				openPaths[s.path] = true
			end
			T.truthy(openPaths["barrel/muzzle"] and openPaths["handguard/rail_right"], "open slots")
			T.truthy(openPaths["handguard/extension"] and openPaths["stock/buttpad"], "nested open slots")
			T.falsy(openPaths["optic"], "filled slot is not open")
			-- The client rebuilds the same tree from the payload.
			local back = WeaponMods.fromFlat("ar556_sentry", flat)
			local again = WeaponMods.flatten(back)
			T.eq(count(again), count(flat))
			for path, id in flat do
				T.eq(again[path], id, path)
			end
			-- Orphans (no parent path) are dropped.
			T.eq(count(WeaponMods.flatten(WeaponMods.fromFlat("ar556_sentry", { ["nope/optic"] = "x" }))), 0)
			-- slotsOf by weapon id, part id and instance.
			T.eq(#WeaponMods.slotsOf("ar556_sentry"), 7)
			T.eq(#WeaponMods.slotsOf("hg_sentry_long"), 4)
			T.eq(#WeaponMods.slotsOf(item("x", "tac_light")), 0)
			T.eq(#WeaponMods.slotsOf("bandage"), 0)
		end,
	},
	---------------------------------------------------------------- attach / detach
	{
		name = "attach into a nested slot; the old tree is not changed",
		run = function()
			local rifle = WeaponMods.build("ar556_sentry")
			local before = WeaponMods.flatten(rifle)
			-- The factory handguard has a bottom rail.
			T.truthy(
				(WeaponMods.canAttach(rifle, "handguard/rail_bottom", "grip_angle_fin")),
				"foregrip on rail"
			)
			local grip = item("g", "grip_angle_fin")
			local after = WeaponMods.attach(rifle, "handguard/rail_bottom", grip)
			T.eq(WeaponMods.partAt(after, "handguard/rail_bottom"), grip)
			T.eq(WeaponMods.partAt(rifle, "handguard/rail_bottom"), nil, "pure: original untouched")
			T.eq(count(WeaponMods.flatten(rifle)), count(before))
			-- Untouched branches are shared, the edited spine is copied.
			T.eq(WeaponMods.partAt(after, "stock"), WeaponMods.partAt(rifle, "stock"), "shared branch")
			T.truthy(
				WeaponMods.partAt(after, "handguard") ~= WeaponMods.partAt(rifle, "handguard"),
				"copied spine"
			)
			-- Three levels deep: handguard -> top rail -> mount -> optic.
			local long = WeaponMods.build("ar556_sentry", {
				handguard = "hg_sentry_long",
				["handguard/rail_top"] = "mount_offset_45",
			})
			T.truthy(
				(WeaponMods.canAttach(long, { "handguard", "rail_top", "optic" }, "optic_dot_micro")),
				"deep"
			)
			-- Path problems.
			local ok, reason = WeaponMods.canAttach(rifle, "handguard/rail_top", "tac_light")
			T.falsy(ok, "factory handguard has no top rail")
			T.eq(reason, "no such slot")
			T.falsy((WeaponMods.canAttach(rifle, "optic/optic", "optic_rd_pip")), "nothing in optic yet")
			T.falsy((WeaponMods.canAttach(rifle, "barrel", "barrel_sentry_10")), "slot taken")
			T.falsy((WeaponMods.canAttach(rifle, "optic", "nope")), "unknown part")
			T.falsy((WeaponMods.canAttach(item("b", "bandage"), "optic", "optic_rd_pip")), "not a weapon")
		end,
	},
	{
		name = "detach takes the whole subtree with it",
		run = function()
			local rifle = WeaponMods.build("ar556_sentry", {
				["handguard/rail_bottom"] = "grip_vert_post",
				["handguard/rail_right"] = "tac_light",
			})
			local without, hg = WeaponMods.detach(rifle, "handguard")
			assert(hg ~= nil, "removed the handguard")
			T.eq(hg.defId, "hg_sentry_std")
			T.eq(WeaponMods.partAt(without, "handguard"), nil)
			T.eq(WeaponMods.partAt(without, "handguard/rail_bottom"), nil, "children went with it")
			-- They stay mounted on the part item.
			local kept = WeaponMods.flatten(hg)
			T.eq(kept.rail_bottom, "grip_vert_post")
			T.eq(kept.rail_right, "tac_light")
			-- The weapon is now incomplete and can't fire.
			local complete, missing = WeaponMods.isComplete(without)
			T.falsy(complete)
			T.eq(missing, "handguard")
			-- Put it back with its subtree.
			T.truthy((WeaponMods.canAttachItem(without, "handguard", hg)), "handguard with grip goes back")
			local back = WeaponMods.attach(without, "handguard", hg)
			T.eq(WeaponMods.partAt(back, "handguard/rail_right") ~= nil, true)
			T.truthy((WeaponMods.isComplete(back)))
			-- Detaching an empty path changes nothing.
			local same, none = WeaponMods.detach(rifle, "optic")
			T.eq(same, rifle)
			T.eq(none, nil)
		end,
	},
	{
		name = "a carried subtree must fit its new home",
		run = function()
			-- An SR-308 handguard with a foregrip can't go on the AR-556.
			local dmr = WeaponMods.build("sr308_longrun", { ["handguard/rail_bottom"] = "grip_vert_post" })
			local _, hg = WeaponMods.detach(dmr, "handguard")
			local rifle = WeaponMods.detach(WeaponMods.build("ar556_sentry"), "handguard")
			T.falsy((WeaponMods.canAttachItem(rifle, "handguard", hg :: ItemInstance)), "wrong platform")
			-- A suppressor carried on an adapter only fits a wide-thread barrel...
			local adapter = item("a", "adapter_wide_556")
			adapter.mods = { muzzle = item("s", "supp_556") }
			local factory = WeaponMods.build("ar556_sentry")
			T.falsy(
				(WeaponMods.canAttachItem(factory, "barrel/muzzle", adapter)),
				"14.5in barrel has a 5.56 thread"
			)
			local long = WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_18",
				["barrel/gasblock"] = "gas_sentry_low",
			})
			T.truthy(
				(WeaponMods.canAttachItem(long, "barrel/muzzle", adapter)),
				"18in barrel takes the adapter"
			)
			-- ...and a carried part that conflicts is refused.
			local ext = item("e", "rail_ext_long")
			local short = WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_10",
				["barrel/gasblock"] = "gas_sentry_low",
			})
			T.falsy(
				(WeaponMods.canAttachItem(short, "handguard/extension", ext)),
				"extension overhangs a short barrel"
			)
			-- findSlotFor picks the first open slot that takes it.
			T.eq(WeaponMods.findSlotFor(long, adapter), "barrel/muzzle")
			T.eq(WeaponMods.findSlotFor(factory, item("t", "tac_laser")), "handguard/rail_right")
			T.eq(
				WeaponMods.findSlotFor(factory, item("o", "optic_8x_long")),
				nil,
				"8x only on marksman rifles"
			)
		end,
	},
	---------------------------------------------------------------- compatibility
	{
		name = "compatibility by weapon, platform, part and tags",
		run = function()
			local ar = WeaponMods.build("ar556_sentry")
			local sr = WeaponMods.build("sr308_longrun")
			local bareAr = WeaponMods.detach(ar, "barrel")
			local bareSr = WeaponMods.detach(sr, "barrel")
			-- Platform: barrels belong to their own receiver family.
			T.truthy((WeaponMods.canAttach(bareAr, "barrel", "barrel_sentry_10")), "AR barrel on AR")
			T.falsy((WeaponMods.canAttach(bareAr, "barrel", "barrel_heavy_20")), ".308 barrel on AR")
			T.truthy((WeaponMods.canAttach(bareSr, "barrel", "barrel_heavy_20")), ".308 barrel on SR")
			-- Shared family: grips, stocks and handles fit both.
			for _, w in { ar, sr } do
				local noGrip = WeaponMods.detach(w, "pistolgrip")
				T.truthy((WeaponMods.canAttach(noGrip, "pistolgrip", "pg_sentry_ergo")), `{w.defId} grip`)
				local noHandle = WeaponMods.detach(w, "charging")
				T.truthy((WeaponMods.canAttach(noHandle, "charging", "ch_sentry_ext")), `{w.defId} handle`)
			end
			T.falsy(
				(WeaponMods.canAttach(WeaponMods.build("k45_bramble"), "foregrip", "pg_sentry_ergo")),
				"type"
			)
			-- Weapon ids: the 8x scope only goes on the DMR and the sniper, wherever it sits.
			T.truthy((WeaponMods.canAttach(sr, "optic", "optic_8x_long")), "8x on DMR")
			T.falsy((WeaponMods.canAttach(ar, "optic", "optic_8x_long")), "no 8x on the AR")
			local riser = WeaponMods.build("ar556_sentry", { optic = "mount_riser_q" })
			T.falsy((WeaponMods.canAttach(riser, "optic/optic", "optic_8x_long")), "not even on a riser")
			T.truthy((WeaponMods.canAttach(riser, "optic/optic", "optic_4x_tube")), "4x on a riser")
			T.truthy(WeaponMods.fits("b338_ridge", "optic_8x_long"))
			T.falsy(WeaponMods.fits("ar556_sentry", "optic_8x_long"))
			-- Part ids: a gas block fits by its barrel's platform.
			T.truthy(WeaponMods.fitsOn(mod("gas_sentry_low"), "barrel_sentry_18", "ar556_sentry"))
			T.falsy(WeaponMods.fitsOn(mod("gas_sentry_low"), "barrel_heavy_16", "sr308_longrun"))
			-- Tags: suppressors need the right thread; pistols need a threaded barrel.
			T.truthy((WeaponMods.canAttach(ar, "barrel/muzzle", "supp_556")), "5.56 can on 5.56 thread")
			T.falsy((WeaponMods.canAttach(ar, "barrel/muzzle", "supp_308")), ".308 can on 5.56 thread")
			T.truthy((WeaponMods.canAttach(sr, "barrel/muzzle", "supp_308")), ".308 can on .308")
			local p9 = WeaponMods.build("p9_warden")
			T.falsy(
				(WeaponMods.canAttach(p9, "barrel/muzzle", "supp_9_45")),
				"factory P9 barrel has no thread"
			)
			local p9t = WeaponMods.build("p9_warden", { barrel = "barrel_p9_thread" })
			T.truthy((WeaponMods.canAttach(p9t, "barrel/muzzle", "supp_9_45")), "threaded P9 barrel")
			T.truthy((WeaponMods.canAttach(p9, "optic", "optic_dot_micro")), "micro dot on pistol")
			T.falsy((WeaponMods.canAttach(p9, "optic", "optic_holo_box")), "no holo on pistol")
			-- Thread adapter: the long barrel needs it before any 5.56 device.
			local long = WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_18",
				["barrel/gasblock"] = "gas_sentry_low",
			})
			T.falsy((WeaponMods.canAttach(long, "barrel/muzzle", "comp_556")), "wide thread")
			local adapted = WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_18",
				["barrel/gasblock"] = "gas_sentry_low",
				["barrel/muzzle"] = "adapter_wide_556",
			})
			T.truthy((WeaponMods.canAttach(adapted, "barrel/muzzle/muzzle", "comp_556")), "adapter thread")
			-- Backup-sight slots only take micro dots.
			local scoped = WeaponMods.build("sr308_longrun", { optic = "optic_4x_tube" })
			T.truthy((WeaponMods.canAttach(scoped, "optic/piggyback", "optic_dot_micro")), "piggyback dot")
			T.falsy((WeaponMods.canAttach(scoped, "optic/piggyback", "optic_holo_box")), "no holo piggyback")
		end,
	},
	{
		name = "conflicts by tag and part, either way round",
		run = function()
			-- A long free-float handguard can't pass a tall gas block...
			local post = WeaponMods.build("ar556_sentry", { ["barrel/gasblock"] = "gas_sentry_post" })
			local noHg = WeaponMods.detach(post, "handguard")
			local ok, reason = WeaponMods.canAttach(noHg, "handguard", "hg_sentry_long")
			T.falsy(ok, "long handguard vs tall gas block")
			T.truthy(reason ~= nil and string.find(reason, "conflicts", 1, true) ~= nil, `reason {reason}`)
			-- ...and the other way round.
			local long = WeaponMods.build("ar556_sentry", { handguard = "hg_sentry_long" })
			local noGas = WeaponMods.detach(long, "barrel/gasblock")
			T.falsy(
				(WeaponMods.canAttach(noGas, "barrel/gasblock", "gas_sentry_post")),
				"tall gas under long hg"
			)
			T.truthy(
				(WeaponMods.canAttach(noGas, "barrel/gasblock", "gas_tune_adj")),
				"low gas block is fine"
			)
			-- Short barrel vs long handguard.
			local noBarrel = WeaponMods.detach(long, "barrel")
			T.falsy(
				(WeaponMods.canAttach(noBarrel, "barrel", "barrel_sentry_10")),
				"short barrel under long hg"
			)
			-- One foregrip per weapon (a tag conflicting with itself).
			local gripped = WeaponMods.build("m12_harrow", { extension = "rail_ext_long" })
			T.truthy((WeaponMods.canAttach(gripped, "extension/rail_bottom", "grip_vert_post")), "first grip")
			local two = WeaponMods.build("ar556_sentry", {
				["handguard/rail_bottom"] = "grip_vert_post",
				["handguard/extension"] = "rail_ext_long",
			})
			T.falsy(
				(WeaponMods.canAttach(two, "handguard/extension/rail_bottom", "grip_angle_fin")),
				"second grip"
			)
			T.truthy(WeaponMods.conflicts(mod("hg_sentry_long"), mod("gas_sentry_post")))
			T.truthy(WeaponMods.conflicts(mod("gas_sentry_post"), mod("hg_sentry_long")))
			T.falsy(WeaponMods.conflicts(mod("hg_sentry_std"), mod("gas_sentry_post")))
		end,
	},
	{
		name = "required slots: missing parts make a weapon incomplete",
		run = function()
			local rifle = WeaponMods.build("ar556_sentry")
			T.truthy((WeaponMods.isComplete(rifle)))
			-- A barrel without its gas block.
			local noGas = WeaponMods.detach(rifle, "barrel/gasblock")
			local complete, missing = WeaponMods.isComplete(noGas)
			T.falsy(complete)
			T.eq(missing, "barrel/gasblock")
			-- No barrel at all: the missing gas block under it no longer counts.
			local _, missingBarrel = WeaponMods.isComplete(WeaponMods.detach(rifle, "barrel"))
			T.eq(missingBarrel, "barrel")
			-- A stock is optional (with a handling penalty); an optic is optional.
			local noStock = WeaponMods.detach(rifle, "stock")
			T.truthy((WeaponMods.isComplete(noStock)))
			T.truthy(
				WeaponMods.aggregate(noStock).recoilVertical > WeaponMods.aggregate(rifle).recoilVertical
			)
			-- A bare receiver is incomplete; the shotgun and sniper need nothing.
			T.falsy((WeaponMods.isComplete(WeaponMods.build("ar556_sentry", nil, true))))
			T.truthy((WeaponMods.isComplete(WeaponMods.build("m12_harrow", nil, true))))
			-- A pistol needs its barrel.
			T.falsy((WeaponMods.isComplete(WeaponMods.build("p9_warden", nil, true))))
		end,
	},
	---------------------------------------------------------------- handling
	{
		name = "aggregate sums the whole tree, nested parts included",
		run = function()
			local base = WeaponMods.aggregate(WeaponMods.build("ar556_sentry"))
			local paths = {
				barrel = "barrel_sentry_18",
				["barrel/gasblock"] = "gas_tune_adj",
				["barrel/muzzle"] = "adapter_wide_556",
				["barrel/muzzle/muzzle"] = "supp_556",
				handguard = "hg_sentry_long",
				["handguard/rail_bottom"] = "grip_vert_post",
				["handguard/rail_left"] = "tac_laser",
				["handguard/rail_top"] = "mount_offset_45",
				["handguard/rail_top/optic"] = "optic_dot_micro",
				optic = "optic_4x_tube",
				stock = "stock_heavy_brace",
				["stock/buttpad"] = "pad_thick_gel",
			}
			local rifle = WeaponMods.build("ar556_sentry", paths)
			T.truthy((WeaponMods.isComplete(rifle)))
			local h = WeaponMods.aggregate(rifle)
			-- Fractions add: barrel -0.03, gas -0.04, can -0.08, hg -0.04, grip -0.07, brace -0.18, pad -0.04.
			near(
				h.recoilVertical,
				base.recoilVertical * (1 - 0.03 - 0.04 - 0.08 - 0.04 - 0.07 - 0.18 - 0.04),
				"recoil"
			)
			T.truthy(h.recoilHorizontal < base.recoilHorizontal, "horizontal too")
			near(h.ergonomics, 55 - 4 - 1 - 6 - 2 + 3 - 1 - 1 + 0 - 5 - 6 - 1, "ergonomics")
			near(h.velocity, 1 + 0.05 + 0.01, "velocity")
			near(h.spread, 1 - 0.1, "spread")
			near(h.loudness, 0.95 * 0.32, "loudness multiplies")
			T.truthy(h.suppressed, "suppressed through the adapter")
			T.truthy(h.laser and not h.light, "laser on the left rail")
			-- The main sight is the scope, not the offset backup dot.
			T.eq(h.magnification, 4)
			T.eq(h.adsFov, 20)
			T.eq(h.reticle, "mil")
			local optic, opticPath = WeaponMods.mainOptic(rifle)
			T.eq((optic :: Types.ModDef).id, "optic_4x_tube")
			T.eq(opticPath, "optic")
			-- Weight: receiver + every part in the tree.
			local expected = Items.getOrError("ar556_sentry").weight
			for _, e in WeaponMods.walk(rifle) do
				expected += Items.getOrError(e.part.defId).weight
			end
			near(h.weight, expected, "weight")
			-- Only a backup dot: it becomes the sight.
			local dotOnly = WeaponMods.build("ar556_sentry", {
				handguard = "hg_sentry_long",
				["handguard/rail_top"] = "mount_offset_45",
				["handguard/rail_top/optic"] = "optic_dot_micro",
			})
			T.eq(WeaponMods.aggregate(dotOnly).reticle, "dot")
			-- Quick build: light stock, angled grip, short handguard, upright grip.
			local quick = WeaponMods.aggregate(WeaponMods.build("ar556_sentry", {
				stock = "stock_light_wire",
				handguard = "hg_sentry_short",
				["handguard/rail_bottom"] = "grip_angle_fin",
				pistolgrip = "pg_sentry_vert",
			}))
			T.truthy(quick.adsTime < base.adsTime and quick.ergonomics > base.ergonomics, "quick handling")
			-- Short barrel: louder, slower bullets, less accurate.
			local short = WeaponMods.aggregate(WeaponMods.build("ar556_sentry", {
				barrel = "barrel_sentry_10",
				["barrel/gasblock"] = "gas_sentry_low",
			}))
			T.truthy(short.velocity < 1 and short.loudness > 1 and short.spread > 1, "short barrel")
			T.falsy(pcall(WeaponMods.aggregate, item("b", "bandage")), "unknown weapon errors")
		end,
	},
	{
		name = "install replaces by path; legacy flat mods are upgraded",
		run = function()
			local n = 0
			local function make(defId: string): ItemInstance
				n += 1
				return item(`u{n}`, defId)
			end
			local rifle = item("r", "ar556_sentry")
			WeaponMods.installDefaults(rifle, make)
			T.truthy((WeaponMods.isComplete(rifle)))
			local ok, reason = WeaponMods.install(rifle, { stock = "stock_light_wire" }, make)
			T.truthy(ok, reason)
			T.eq(WeaponMods.flatten(rifle).stock, "stock_light_wire")
			local bad, why = WeaponMods.install(rifle, { optic = "optic_8x_long" }, make)
			T.falsy(bad)
			T.truthy(why ~= nil and string.find(why, "optic", 1, true) == 1, `reason {why}`)
			-- Old save: { optic, muzzle, grip, stock, handguard, tactical } on the weapon itself.
			local old = item("o", "ar556_sentry")
			local dot = item("m1", "optic_rd_pip")
			old.mods = {
				optic = dot,
				muzzle = item("m2", "supp_556"),
				grip = item("m3", "grip_vert_post"),
				stock = item("m4", "stock_heavy_brace"),
				handguard = item("m5", "rail_ext_long"),
				tactical = item("m6", "tac_light"),
			}
			local left = WeaponMods.upgradeLegacy(old, make)
			T.eq(#left, 0, "everything found a place")
			T.truthy((WeaponMods.isComplete(old)), "factory parts added")
			local flat = WeaponMods.flatten(old)
			T.eq(flat.optic, "optic_rd_pip")
			T.eq(flat["barrel/muzzle"], "supp_556")
			T.eq(flat.stock, "stock_heavy_brace", "replaced the factory stock")
			T.eq(flat["handguard/extension"], "rail_ext_long")
			T.eq(flat["handguard/rail_bottom"], "grip_vert_post")
			T.eq(flat["handguard/rail_right"], "tac_light")
			T.eq(WeaponMods.partAt(old, "optic"), dot, "same item kept (uid)")
			-- A mod with no place comes back as a leftover.
			local pistol = item("p", "p9_warden")
			pistol.mods = { muzzle = item("m7", "supp_9_45") }
			local spare = WeaponMods.upgradeLegacy(pistol, make)
			T.eq(#spare, 1, "factory P9 barrel has no thread")
			T.eq(spare[1].defId, "supp_9_45")
			T.truthy((WeaponMods.isComplete(pistol)))
		end,
	},
}
