--!strict
-- Item data for modular gear: bolt-on helmet parts, placards and pouches
-- (category "GearPart", rules in GearParts.luau / GearMods.luau) and belts
-- (category "Belt", the belt equipment slot). Pure data; Items.luau appends
-- these to its list.
--
-- Every item is named "<Colour> <product>" (ItemVariants.name), like the
-- other colourways. A pouch is small when loose (folded flat); the grid it
-- adds only exists while it is fitted (GearParts `grid`). Ear pro copies its
-- `hearing` here so Hearing.forHeadset can read the part like a headset.

local GearParts = require("./GearParts")
local ItemVariants = require("./ItemVariants")
local Types = require("./Types")

type ItemDef = Types.ItemDef

local T = ItemVariants.TINTS
local CLEAR = { 196, 206, 206 }

local partOf: { [string]: Types.GearPartDef } = {}
for _, def in GearParts.LIST do
	partOf[def.id] = def
end

local function gearPart(
	id: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	width: number,
	height: number,
	weight: number,
	price: number
): ItemDef
	local part = partOf[id]
	assert(part ~= nil, `gear part {id} has no GearParts entry`)
	return {
		id = id,
		name = ItemVariants.name(colour, product),
		shortName = short,
		category = "GearPart",
		width = width,
		height = height,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		gearSlots = part.slots,
		-- Ear pro hears like a headset (Hearing.forHeadset reads `hearing`).
		hearing = part.hearing,
		product = product,
		colour = colour,
		tint = tint,
		camo = if ItemVariants.CAMO[colour] then true else nil,
	}
end

local function belt(
	id: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	weight: number,
	price: number
): ItemDef
	return {
		id = id,
		name = ItemVariants.name(colour, product),
		shortName = short,
		category = "Belt",
		width = 2,
		height = 1,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		product = product,
		colour = colour,
		tint = tint,
		camo = if ItemVariants.CAMO[colour] then true else nil,
	}
end

return {
	-- Helmet parts.
	gearPart("hp_shroud_bk", "Black", T.black, "Helmet Shroud", "Shrd BK", 1, 1, 0.08, 3_500),
	gearPart("hp_shroud_tn", "Tan", T.tan, "Helmet Shroud", "Shrd TN", 1, 1, 0.08, 3_800),
	gearPart("hp_nvg_quad_bk", "Black", T.black, "Quad-Tube NVG", "Quad BK", 2, 1, 0.9, 240_000),
	gearPart("hp_nvg_dual_bk", "Black", T.black, "Dual-Tube NVG", "Dual BK", 2, 1, 0.55, 140_000),
	gearPart("hp_nvg_mono_od", "Olive", T.olive, "Mono-Tube NVG", "Mono OD", 1, 1, 0.35, 72_000),
	gearPart("hp_light_search_bk", "Black", T.black, "Helmet Searchlight", "HLite BK", 1, 1, 0.12, 8_000),
	gearPart("hp_light_rail_tn", "Tan", T.tan, "Helmet Rail Light", "RLite TN", 1, 1, 0.06, 5_000),
	gearPart("hp_strobe_bk", "Black", T.black, "IR Strobe", "Strb BK", 1, 1, 0.04, 6_500),
	gearPart("hp_counterweight_cy", "Coyote", T.coyote, "Counterweight Pouch", "CWgt CY", 1, 1, 0.45, 3_000),
	gearPart("hp_battery_bk", "Black", T.black, "NVG Battery Pack", "Batt BK", 1, 1, 0.3, 9_000),
	gearPart("hp_earpro_od", "Olive", T.olive, "Helmet Ear Pro", "EarP OD", 2, 1, 0.3, 16_000),
	gearPart("hp_earpro_comms_bk", "Black", T.black, "Helmet Comms Ear Pro", "Comms BK", 2, 1, 0.38, 42_000),
	gearPart("hp_goggles_clear", "Clear", CLEAR, "Helmet Goggles", "Gogl CL", 2, 1, 0.18, 7_000),
	gearPart("hp_patch_flag_tn", "Tan", T.tan, "Flag Patch", "Flag TN", 1, 1, 0.01, 800),
	-- Our own Veldt camo print (the id predates the rename; ids stay stable).
	gearPart("hp_cover_multicam", "Veldt", T.veldt, "Helmet Cover", "Covr VD", 1, 1, 0.1, 4_500),
	-- Placards, pouches and the holster.
	gearPart("pc_placard_triple_cy", "Coyote", T.coyote, "Triple Mag Placard", "Plcd CY", 2, 1, 0.3, 8_500),
	gearPart("pc_placard_closed_bk", "Black", T.black, "Closed Placard", "ClPl BK", 2, 1, 0.2, 4_000),
	gearPart(
		"pc_placard_pistol_rg",
		"Ranger Green",
		T.ranger,
		"Pistol Mag Placard",
		"PsPl RG",
		2,
		1,
		0.22,
		5_500
	),
	gearPart("pc_admin_tn", "Tan", T.tan, "Admin Flap", "Admn TN", 1, 1, 0.12, 2_500),
	gearPart("pc_dump_cy", "Coyote", T.coyote, "Dump Pouch", "Dump CY", 1, 1, 0.15, 3_000),
	gearPart("pc_radio_bk", "Black", T.black, "Radio Pouch", "Radio BK", 1, 1, 0.1, 2_200),
	gearPart("pc_tq_bk", "Black", T.black, "Tourniquet Pouch", "TQ BK", 1, 1, 0.05, 1_800),
	gearPart("pc_med_cy", "Coyote", T.coyote, "Med Pouch", "Med CY", 1, 1, 0.14, 3_200),
	gearPart("pc_frag_od", "Olive", T.olive, "Grenade Pouch", "Frag OD", 1, 1, 0.07, 1_600),
	gearPart("pc_mag_double_cy", "Coyote", T.coyote, "Double Mag Pouch", "DMag CY", 1, 1, 0.12, 2_800),
	gearPart("pc_bottle_rg", "Ranger Green", T.ranger, "Bottle Pouch", "Btl RG", 1, 1, 0.1, 1_800),
	gearPart("pc_hydration_tn", "Tan", T.tan, "Hydration Carrier", "Hydr TN", 2, 1, 0.25, 4_800),
	gearPart("pc_holster_bk", "Black", T.black, "Belt Holster", "Hlst BK", 1, 2, 0.2, 5_000),
	-- Belts.
	belt("belt_cobra", "Coyote", T.coyote, "Cobra Battle Belt", "Cobra CY", 0.55, 12_000),
	belt("belt_duty", "Black", T.black, "Duty Belt", "Duty BK", 0.35, 6_000),
} :: { ItemDef }
