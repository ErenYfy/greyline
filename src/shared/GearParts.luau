--!strict
-- Modular gear data: which shell slots each helmet, carrier, rig and belt
-- has, and what every bolt-on part or pouch does. Pure data; the rules are in
-- GearMods.luau and the item data (names, size, weight, price) in
-- ItemsGearMods.luau. Same split as WeaponParts.luau / Items.luau for guns.
--
-- Shells are keyed by base item id: colour variants (ItemVariants.luau) share
-- their base's 3D model and so its slots. Every slot is an Attachment of the
-- same name on the shell's art (docs/art/gear-modular-requests.md).

local Types = require("./Types")

type GearPartDef = Types.GearPartDef

local GearParts = {}

-- Helmet slots, front to back.
GearParts.HELMET_SLOTS = table.freeze({
	"Shroud",
	"NVG",
	"LightLeft",
	"LightRight",
	"Strobe",
	"Counterweight",
	"EarPro",
	"Goggles",
	"PatchFront",
	"PatchSide",
	"Cover",
})

-- Plate carrier and chest rig slots.
GearParts.CARRIER_SLOTS =
	table.freeze({ "Placard", "Flap", "LeftChest", "RightChest", "LeftSide", "RightSide", "Back" })

-- Belt slots.
GearParts.BELT_SLOTS = table.freeze({ "Holster", "Dump", "MagPouch" })

-- Slot profiles shared by several shells.
local RAIL_HELMET = GearParts.HELMET_SLOTS
-- Mid-cut shells come down over the ears: no ear pro.
local MIDCUT = {
	"Shroud",
	"NVG",
	"LightLeft",
	"LightRight",
	"Strobe",
	"Counterweight",
	"Goggles",
	"PatchFront",
	"PatchSide",
	"Cover",
}
-- Shells with a fixed visor or faceplate: no goggles, no ear pro, no cover.
local VISOR_RAILS = { "Shroud", "NVG", "LightLeft", "LightRight", "Strobe", "Counterweight", "PatchSide" }
-- Classic full-cut (PASGT-style) and steel shells: no rails, no shroud.
local FULLCUT = { "Goggles", "PatchSide", "Cover" }
local PLATE_CARRIER = GearParts.CARRIER_SLOTS
-- Plain chest rigs: their own front pouches, no placard or back panel.
local CHEST_RIG = { "Flap", "LeftChest", "RightChest", "LeftSide", "RightSide" }
-- Body armour worn under a rig: only the cummerbund and back panel are free.
local ARMOR_CARRIER = { "LeftSide", "RightSide", "Back" }

-- Base item id -> slot names. Items not listed have no slots (caps, beanies,
-- boonies, soft vests, the bandolier).
GearParts.SHELLS = table.freeze({
	-- Helmets with rails and a shroud mount.
	helmet_ballistic = RAIL_HELMET, -- high-cut
	helmet_tidewater = RAIL_HELMET, -- bump
	helmet_ridge6 = MIDCUT,
	helmet_ridge6_mandible = MIDCUT,
	helmet_hc4_shield = VISOR_RAILS,
	helmet_halo_visor = VISOR_RAILS,
	helmet_anvil = VISOR_RAILS,
	-- Full-cut shells.
	helmet_pasgt = FULLCUT,
	helmet_steelpot = FULLCUT,
	helmet_sphere = FULLCUT,
	helmet_picket = { "PatchSide" },
	-- Plate carriers (armoured rigs: rig + armour slot).
	carrier_patrolman = PLATE_CARRIER,
	carrier_lpv2 = PLATE_CARRIER,
	carrier_drift3 = PLATE_CARRIER,
	carrier_lowline4 = PLATE_CARRIER,
	carrier_rook = PLATE_CARRIER,
	carrier_phalanx = PLATE_CARRIER,
	carrier_trench5 = PLATE_CARRIER,
	carrier_breacher = PLATE_CARRIER,
	carrier_hold6 = PLATE_CARRIER,
	-- Plain chest rigs (worn over separate armour).
	rig_strap = CHEST_RIG,
	rig_tactical = CHEST_RIG,
	rig_fieldman = CHEST_RIG,
	rig_recce = CHEST_RIG,
	rig_split6 = CHEST_RIG,
	rig_brigand = CHEST_RIG,
	rig_haul4 = CHEST_RIG,
	rig_packmule = CHEST_RIG,
	rig_minnow = { "Flap", "LeftChest", "RightChest" },
	rig_beltline = { "LeftSide", "RightSide", "Back" },
	-- Body armour that is a carrier underneath (front covered by the rig).
	vest_plate = ARMOR_CARRIER,
	vest_heavy = ARMOR_CARRIER,
	armor_featherline = ARMOR_CARRIER,
	armor_slab = ARMOR_CARRIER,
	armor_pi4 = ARMOR_CARRIER,
	armor_pi5s = ARMOR_CARRIER,
	armor_kiln = ARMOR_CARRIER,
	-- Belts.
	belt_cobra = GearParts.BELT_SLOTS,
	belt_duty = { "Holster", "MagPouch" },
} :: { [string]: { string } })

local function part(
	id: string,
	kind: Types.GearPartKind,
	slots: { string },
	extra: { [string]: any }?
): GearPartDef
	local def: { [string]: any } = { id = id, kind = kind, slots = slots }
	for k, v in extra or {} do
		def[k] = v
	end
	return def :: any
end

local SIDES = { "LightLeft", "LightRight" }
local CHEST = { "LeftChest", "RightChest" }

GearParts.LIST = table.freeze({
	-- Helmet parts --------------------------------------------------------
	part("hp_shroud_bk", "shroud", { "Shroud" }),
	part("hp_shroud_tn", "shroud", { "Shroud" }),
	part("hp_nvg_quad_bk", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.9 }),
	part("hp_nvg_dual_bk", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.55 }),
	part("hp_nvg_mono_od", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.35 }),
	part("hp_light_search_bk", "light", SIDES, { toggle = true, frontLoad = 0.12 }),
	part("hp_light_rail_tn", "light", SIDES, { toggle = true, frontLoad = 0.06 }),
	part("hp_strobe_bk", "strobe", { "Strobe" }, { toggle = true }),
	part("hp_counterweight_cy", "counterweight", { "Counterweight" }, { frontLoad = -0.5 }),
	part("hp_battery_bk", "counterweight", { "Counterweight" }, { frontLoad = -0.35 }),
	part("hp_earpro_od", "earpro", { "EarPro" }, { hearing = 1.15 }),
	part("hp_earpro_comms_bk", "earpro", { "EarPro" }, { hearing = 1.3 }),
	part("hp_goggles_clear", "goggles", { "Goggles" }),
	part("hp_patch_flag_tn", "patch", { "PatchFront", "PatchSide" }),
	part("hp_cover_multicam", "cover", { "Cover" }),
	-- Placards, pouches and belt items ---------------------------------------
	part("pc_placard_triple_cy", "placard", { "Placard" }, { grid = { width = 3, height = 2 } }),
	part("pc_placard_closed_bk", "placard", { "Placard" }, { grid = { width = 2, height = 1 } }),
	part("pc_placard_pistol_rg", "placard", { "Placard" }, { grid = { width = 3, height = 1 } }),
	part("pc_admin_tn", "pouch", { "Flap" }, { grid = { width = 2, height = 1 } }),
	part("pc_dump_cy", "pouch", { "Flap", "Dump", "Back" }, { grid = { width = 2, height = 2 } }),
	part("pc_radio_bk", "pouch", CHEST, { grid = { width = 1, height = 2 } }),
	part("pc_tq_bk", "pouch", CHEST, { grid = { width = 1, height = 1 }, quickSlots = 1 }),
	part("pc_med_cy", "pouch", { "LeftSide", "RightSide", "Back", "Dump" }, {
		grid = { width = 2, height = 1 },
		quickSlots = 1,
	}),
	part("pc_frag_od", "pouch", { "LeftSide", "RightSide", "MagPouch" }, {
		grid = { width = 1, height = 1 },
		quickSlots = 1,
	}),
	part(
		"pc_mag_double_cy",
		"pouch",
		{ "LeftSide", "RightSide", "MagPouch" },
		{ grid = { width = 2, height = 2 } }
	),
	part("pc_bottle_rg", "pouch", { "LeftSide", "RightSide", "Back" }, { grid = { width = 1, height = 2 } }),
	part("pc_hydration_tn", "pouch", { "Back" }, { grid = { width = 2, height = 2 } }),
	part("pc_holster_bk", "holster", { "Holster" }),
} :: { GearPartDef })

return table.freeze(GearParts)
