--!strict
local EquipSlots = require("../src/shared/EquipSlots")
local Items = require("../src/shared/Items")
local Types = require("../src/shared/Types")
local T = require("./TestKit")

local function item(defId: string): Types.ItemInstance
	return { uid = `t-{defId}`, defId = defId, stack = 1, foundInRaid = false }
end

local function def(defId: string): Types.ItemDef
	local d = Items.get(defId)
	assert(d ~= nil, `missing item def {defId}`)
	return d
end

return {
	{
		name = "primary2 accepts exactly what primary accepts",
		run = function()
			T.truthy(table.find(EquipSlots.LIST, "primary2"), "primary2 in slot list")
			for _, d in Items.all() do
				T.eq(EquipSlots.accepts("primary2", d), EquipSlots.accepts("primary", d), d.id)
			end
			T.truthy(EquipSlots.accepts("primary2", def("ar556_sentry")), "rifle")
			T.truthy(EquipSlots.accepts("primary2", def("m12_harrow")), "shotgun")
			T.falsy(EquipSlots.accepts("primary2", def("p9_warden")), "pistol")
			T.falsy(EquipSlots.accepts("primary2", def("helmet_cap")), "helmet")
			T.truthy(EquipSlots.accepts("holster", def("p9_warden")), "pistol in holster")
			T.falsy(EquipSlots.accepts("holster", def("ar556_sentry")), "rifle not in holster")
		end,
	},
	{
		name = "profile check: old loadouts untouched, misplaced items evicted",
		run = function()
			-- A profile saved before primary2 existed: nothing to move.
			local old: { [string]: any } = {
				primary = item("ar556_sentry"),
				holster = item("p9_warden"),
				helmet = item("helmet_cap"),
			}
			T.eq(#EquipSlots.sanitize(old, Items.get), 0, "nothing evicted")
			T.eq(old.primary2, nil, "primary2 stays empty")
			T.eq(old.primary.defId, "ar556_sentry", "primary kept")

			-- A pistol or a helmet in primary2 does not belong there.
			local bad: { [string]: any } = {
				primary2 = item("p9_warden"),
				holster = item("helmet_cap"),
				primary = item("m12_harrow"),
			}
			local evicted = EquipSlots.sanitize(bad, Items.get)
			T.eq(#evicted, 2, "two evicted")
			T.eq(bad.primary2, nil, "pistol out of primary2")
			T.eq(bad.holster, nil, "helmet out of holster")
			T.eq(bad.primary.defId, "m12_harrow", "valid primary kept")
			local slots: { [string]: string } = {}
			for _, e in evicted do
				slots[e.slot] = e.item.defId
			end
			T.eq(slots.primary2, "p9_warden", "reports primary2 slot")
			T.eq(slots.holster, "helmet_cap", "reports holster slot")

			-- Garbage data is dropped; unknown item kinds are left for other code.
			local junk: { [string]: any } = { primary2 = "nope", primary = item("retired_gun_x") }
			T.eq(#EquipSlots.sanitize(junk, Items.get), 0, "nothing to stash")
			T.eq(junk.primary2, nil, "junk cleared")
			T.truthy(junk.primary ~= nil, "unknown kind left")
		end,
	},
	{
		name = "a full gas mask leaves no room for eyewear, a half mask does",
		run = function()
			local glasses = def("eyes_ostrin_roamer")
			for _, id in { "face_strake_m50", "face_grimwald_gp5" } do
				T.falsy(EquipSlots.canEquip("eyewear", glasses, { faceCover = item(id) }, Items.get), id)
				T.falsy(
					EquipSlots.canEquip("faceCover", def(id), { eyewear = item(glasses.id) }, Items.get),
					`{id} over glasses`
				)
			end
			local half = { faceCover = item("face_strake_respirator") }
			T.truthy(EquipSlots.canEquip("eyewear", glasses, half, Items.get), "half mask")
		end,
	},
	{
		name = "primary and primary2 swap; other slots do not",
		run = function()
			T.truthy(EquipSlots.canSwap("primary", "primary2"), "p1 -> p2")
			T.truthy(EquipSlots.canSwap("primary2", "primary"), "p2 -> p1")
			T.falsy(EquipSlots.canSwap("primary", "primary"), "same slot")
			T.falsy(EquipSlots.canSwap("primary", "holster"), "primary -> holster")
			T.falsy(EquipSlots.canSwap("helmet", "primary2"), "helmet -> primary2")

			local loadout: { [string]: any } =
				{ primary = item("ar556_sentry"), primary2 = item("m12_harrow") }
			T.truthy(EquipSlots.swap(loadout, "primary", "primary2", Items.get), "swapped")
			T.eq(loadout.primary.defId, "m12_harrow", "shotgun in hand")
			T.eq(loadout.primary2.defId, "ar556_sentry", "rifle slung")
			T.truthy(EquipSlots.swap(loadout, "primary2", "primary", Items.get), "swapped back")
			T.eq(loadout.primary.defId, "ar556_sentry", "rifle back in hand")

			-- Refused: an empty side, a slot pair that isn't two primaries, or an
			-- item that the other slot doesn't take (nothing changes).
			local one: { [string]: any } = { primary = item("ar556_sentry") }
			T.falsy(EquipSlots.swap(one, "primary", "primary2", Items.get), "empty primary2")
			T.eq(one.primary.defId, "ar556_sentry", "unchanged")
			local mixed: { [string]: any } = { primary = item("ar556_sentry"), holster = item("p9_warden") }
			T.falsy(EquipSlots.swap(mixed, "primary", "holster", Items.get), "primary <-> holster")
			local wrong: { [string]: any } = { primary = item("ar556_sentry"), primary2 = item("p9_warden") }
			T.falsy(EquipSlots.swap(wrong, "primary", "primary2", Items.get), "pistol can't go to primary")
			T.eq(wrong.primary.defId, "ar556_sentry", "wrong swap left alone")
		end,
	},
	{
		name = "death strip drops both primaries and empties every slot",
		run = function()
			local loadout: { [string]: any } = {
				primary = item("ar556_sentry"),
				primary2 = item("m12_harrow"),
				holster = item("p9_warden"),
				helmet = item("helmet_cap"),
			}
			local lost = EquipSlots.strip(loadout)
			T.eq(#lost, 4, "four items lost")
			local ids: { [string]: boolean } = {}
			for _, it in lost do
				ids[it.defId] = true
			end
			T.truthy(ids.ar556_sentry, "primary dropped")
			T.truthy(ids.m12_harrow, "primary2 dropped")
			T.truthy(ids.p9_warden, "holster dropped")
			for _, slot in EquipSlots.LIST do
				T.eq(loadout[slot], nil, `{slot} emptied`)
			end
			-- Extraction keeps gear: items() only reads.
			local kept: { [string]: any } = { primary = item("ar556_sentry"), primary2 = item("m12_harrow") }
			T.eq(#EquipSlots.items(kept), 2, "both listed")
			T.truthy(kept.primary ~= nil and kept.primary2 ~= nil, "both still equipped")
		end,
	},
}
