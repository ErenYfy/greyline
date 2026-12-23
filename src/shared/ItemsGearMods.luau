--!strict
-- Item data for modular gear: bolt-on helmet parts (category "GearPart",
-- rules in GearParts.luau / GearMods.luau). Pure data; Items.luau appends
-- these to its list.
--
-- Every item is named "<Colour> <product>" (ItemVariants.name), like the
-- other colourways. Ear pro copies its `hearing` here so Hearing.forHeadset
-- can read the part like a headset.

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
	brand: string,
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
		brand = brand,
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

return {
	-- Helmet parts.
	gearPart("hp_shroud_bk", "Strake", "Black", T.black, "Helmet Shroud", "Shrd BK", 1, 1, 0.08, 3_500),
	gearPart("hp_shroud_tn", "Strake", "Tan", T.tan, "Helmet Shroud", "Shrd TN", 1, 1, 0.08, 3_800),
	gearPart("hp_nvg_quad_bk", "Velmor", "Black", T.black, "Quad-Tube NVG", "Quad BK", 2, 1, 0.9, 240_000),
	gearPart("hp_nvg_dual_bk", "Velmor", "Black", T.black, "Dual-Tube NVG", "Dual BK", 2, 1, 0.55, 140_000),
	gearPart("hp_nvg_mono_od", "Pelyan", "Olive", T.olive, "Mono-Tube NVG", "Mono OD", 1, 1, 0.35, 72_000),
	gearPart(
		"hp_light_search_bk",
		"Lumivane",
		"Black",
		T.black,
		"Helmet Searchlight",
		"HLite BK",
		1,
		1,
		0.12,
		8_000
	),
	gearPart("hp_light_rail_tn", "Solveil", "Tan", T.tan, "Helmet Rail Light", "RLite TN", 1, 1, 0.06, 5_000),
	-- Retired (GearParts.RETIRED): the strobe, counterweight and flag patch
	-- are cut as items; kept so saved copies still load.
	gearPart("hp_strobe_bk", "Lumivane", "Black", T.black, "IR Strobe", "Strb BK", 1, 1, 0.04, 6_500),
	gearPart(
		"hp_counterweight_cy",
		"Varrow",
		"Coyote",
		T.coyote,
		"Counterweight Pouch",
		"CWgt CY",
		1,
		1,
		0.45,
		3_000
	),
	-- Not sold or looted any more (GearParts.RETIRED): the battery comes with
	-- the NVG. Kept so saved copies still load.
	gearPart("hp_battery_bk", "Velmor", "Black", T.black, "NVG Battery Pack", "Batt BK", 1, 1, 0.3, 9_000),
	gearPart("hp_earpro_od", "Quillmere", "Olive", T.olive, "Helmet Ear Pro", "EarP OD", 2, 1, 0.3, 16_000),
	gearPart(
		"hp_earpro_comms_bk",
		"Varrow",
		"Black",
		T.black,
		"Helmet Comms Ear Pro",
		"Comms BK",
		2,
		1,
		0.38,
		42_000
	),
	gearPart("hp_goggles_clear", "Brisa", "Clear", CLEAR, "Helmet Goggles", "Gogl CL", 2, 1, 0.18, 7_000),
	gearPart("hp_patch_flag_tn", "Cairnfield", "Tan", T.tan, "Flag Patch", "Flag TN", 1, 1, 0.01, 800),
	-- Our own Veldt camo print (the id predates the rename; ids stay stable).
	gearPart("hp_cover_multicam", "Wrenfold", "Veldt", T.veldt, "Helmet Cover", "Covr VD", 1, 1, 0.1, 4_500),
	-- 2026-12-21 art batch (art under the item id, placed in head space:
	-- GearArt.HEAD_PARTS).
	gearPart("hp_quad18_nvg", "Lumivane", "Tan", T.tan, "Quad-18 NVG", "Q-18 TN", 2, 1, 0.9, 260_000),
	gearPart(
		"hp_nvg_d31",
		"Lumivane",
		"Tan",
		T.tan,
		"Lumivane D-31 Binocular",
		"D-31 TN",
		2,
		1,
		0.55,
		150_000
	),
	gearPart("hp_nvg_b7", "Lumivane", "Black", T.black, "Lumivane B-7 NVG", "B-7 BK", 2, 1, 0.6, 95_000),
	gearPart(
		"hp_nvg_m14",
		"Lumivane",
		"Black",
		T.black,
		"Lumivane M-14 Monocular",
		"M-14 BK",
		1,
		1,
		0.35,
		78_000
	),
	-- Night vision mount (its own item: it clips on the helmet's shroud and
	-- carries the device), and what goes with it.
	gearPart(
		"hp_strake_g24",
		"Strake",
		"Black",
		T.black,
		"Strake G-24 Night Vision Mount",
		"G-24 BK",
		1,
		1,
		0.16,
		18_000
	),
	gearPart(
		"hp_thermal_mono",
		"Lumivane",
		"Black",
		T.black,
		"Lumivane T-1 Thermal Monocular",
		"T-1 BK",
		1,
		1,
		0.35,
		180_000
	),
	gearPart("hp_mandible", "Strake", "Grey", T.grey, "Strake Jaw Guard", "Jaw GY", 2, 1, 0.5, 26_000),
	gearPart(
		"hp_faceshield_clear",
		"Strake",
		"Clear",
		CLEAR,
		"Strake Face Shield",
		"Shld CL",
		2,
		2,
		0.9,
		32_000
	),
	gearPart("hp_light_k1", "Lumivane", "Tan", T.tan, "Lumivane K1 Helmet Light", "K1 TN", 1, 1, 0.08, 7_000),
	gearPart(
		"hp_light_surge",
		"Lumivane",
		"Tan",
		T.tan,
		"Lumivane Surge Helmet Light",
		"Surge TN",
		1,
		1,
		0.1,
		9_500
	),
	gearPart(
		"hp_light_duo",
		"Lumivane",
		"Black",
		T.black,
		"Lumivane Duo Helmet Light",
		"Duo BK",
		1,
		1,
		0.06,
		6_000
	),
	gearPart(
		"hp_cover_caiman",
		"Wrenfold",
		"Veldt",
		T.veldt,
		"Wrenfold Caiman Helmet Cover",
		"Caimn VD",
		1,
		1,
		0.1,
		5_500
	),
	gearPart(
		"hp_lynx_visor",
		"Kordava",
		"Black",
		T.black,
		"Lynx Armoured Visor",
		"Visor BK",
		2,
		2,
		1.4,
		38_000
	),
} :: { ItemDef }
