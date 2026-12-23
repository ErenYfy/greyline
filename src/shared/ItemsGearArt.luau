--!strict
-- Item data for the 2026-12-21 and 2026-12-23 wearables art batches: headsets, eyewear, face
-- covers, a ball cap, plate carriers, body armour and chest rigs whose 3D
-- art is filed under the item id (assets/Gear/<id>.rbxm). Pure data;
-- Items.luau appends these to its list. Stats follow the nearest older item
-- of the same type. Hats and backpacks from the same batch are older items'
-- art instead (GearArt.ART_ALIAS); helmet parts are in ItemsGearMods.luau.
--
-- Names: headsets and eyewear are "<brand> <model>" (ItemsGear.luau);
-- everything else is a colourway, "<colour> <brand> <model>", like the
-- helmet batch, so colour variants can follow.

local ItemVariants = require("./ItemVariants")
local Types = require("./Types")

type ItemDef = Types.ItemDef

local T = ItemVariants.TINTS

local function headset(
	id: string,
	brand: string,
	model: string,
	short: string,
	weight: number,
	price: number,
	hearing: number
): ItemDef
	return {
		id = id,
		name = `{brand} {model}`,
		brand = brand,
		shortName = short,
		category = "Headset",
		width = 2,
		height = 2,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		hearing = hearing,
		look = id,
	}
end

local function eyewear(
	id: string,
	brand: string,
	model: string,
	short: string,
	width: number,
	weight: number,
	price: number
): ItemDef
	return {
		id = id,
		name = `{brand} {model}`,
		brand = brand,
		shortName = short,
		category = "Eyewear",
		width = width,
		height = 1,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		look = id,
	}
end

-- A colourway item: named "<colour> <product>", tint for stand-ins.
local function colourway(
	id: string,
	category: Types.ItemCategory,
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
	return {
		id = id,
		name = ItemVariants.name(colour, product),
		brand = brand,
		shortName = short,
		category = category,
		width = width,
		height = height,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		product = product,
		colour = colour,
		tint = tint,
		camo = if ItemVariants.CAMO[colour] then true else nil,
	}
end

local function faceCover(
	id: string,
	brand: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	weight: number,
	price: number
): ItemDef
	local def = colourway(id, "FaceCover", brand, colour, tint, product, short, 1, 1, weight, price)
	def.look = id
	return def
end

-- A mask over the whole face with its own eye pieces: two cells tall and wide,
-- and no eyewear under it.
local function gasMask(
	id: string,
	brand: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	weight: number,
	price: number
): ItemDef
	local def = colourway(id, "FaceCover", brand, colour, tint, product, short, 2, 2, weight, price)
	def.look = id
	def.blocksEyewear = true
	return def
end

local function backpack(
	id: string,
	brand: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	height: number,
	weight: number,
	price: number,
	gridHeight: number
): ItemDef
	local def = colourway(id, "Backpack", brand, colour, tint, product, short, 4, height, weight, price)
	def.gridWidth = 5
	def.gridHeight = gridHeight
	return def
end

-- Plate carrier: an armoured rig (ArmorSlots), thorax plates front and back.
local function carrier(
	id: string,
	brand: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	class: number,
	durability: number,
	weight: number,
	price: number,
	gridWidth: number,
	gridHeight: number,
	speedPenalty: number
): ItemDef
	local def = colourway(id, "Rig", brand, colour, tint, product, short, 3, 3, weight, price)
	def.armor = {
		class = class,
		durability = durability,
		zones = { "thorax" },
		coverage = { "thorax.front", "thorax.back" },
		speedPenalty = speedPenalty,
	}
	def.gridWidth = gridWidth
	def.gridHeight = gridHeight
	return def
end

-- Full-coverage body armour: thorax and stomach, wrapping the sides.
local function armour(
	id: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	class: number,
	durability: number,
	weight: number,
	price: number,
	speedPenalty: number
): ItemDef
	local def = colourway(id, "Armor", "Grimwald", colour, tint, product, short, 3, 3, weight, price)
	def.armor = {
		class = class,
		durability = durability,
		zones = { "thorax", "stomach" },
		coverage = { "thorax.front", "thorax.back", "thorax.side", "stomach.front", "stomach.back" },
		speedPenalty = speedPenalty,
	}
	return def
end

-- Plain chest rig: pockets only, worn over body armour.
local function rig(
	id: string,
	brand: string,
	colour: string,
	tint: { number },
	product: string,
	short: string,
	width: number,
	height: number,
	weight: number,
	price: number,
	gridWidth: number,
	gridHeight: number
): ItemDef
	local def = colourway(id, "Rig", brand, colour, tint, product, short, width, height, weight, price)
	def.gridWidth = gridWidth
	def.gridHeight = gridHeight
	return def
end

return {
	-- Headsets (electronic comms sets; hearing as the older comms headsets).
	headset("headset_tolvane_bastion", "Tolvane", "Bastion", "Bastion", 0.42, 36_000, 1.3),
	headset("headset_quillmere_c3", "Quillmere", "Comline III", "Coml III", 0.4, 28_000, 1.2),
	headset("headset_quillmere_c4", "Quillmere", "Comline IV", "Coml IV", 0.42, 34_000, 1.25),
	headset("headset_quillmere_c5", "Quillmere", "Comline V", "Coml V", 0.44, 46_000, 1.35),
	headset("headset_strake_g1_mic", "Strake", "G-1 Comms", "G-1", 0.4, 30_000, 1.25),
	headset("headset_strake_freeman", "Strake", "Freeman V", "Freeman", 0.43, 44_000, 1.35),
	-- Eyewear: glasses are one cell wide, goggles two.
	eyewear("eyes_ostrin_roamer", "Ostrin", "Roamer", "Roamer", 1, 0.04, 3_200),
	eyewear("eyes_ostrin_diffract", "Ostrin", "Diffract", "Diffract", 1, 0.05, 5_800),
	eyewear("eyes_ostrin_jshield", "Ostrin", "J-Shield", "J-Shield", 1, 0.05, 6_400),
	eyewear("eyes_lumivane_gk50", "Lumivane", "GK-50 Goggles", "GK-50", 2, 0.2, 11_000),
	eyewear("eyes_ostrin_lowline", "Ostrin", "Lowline Goggles", "Lowline", 2, 0.18, 10_500),
	eyewear("eyes_lumivane_crossline", "Lumivane", "Crossline", "Crosslin", 1, 0.05, 6_000),
	eyewear("eyes_ostrin_navigator", "Ostrin", "Navigator", "Navigatr", 1, 0.03, 3_400),
	-- Cloth face covers (no protection).
	faceCover(
		"face_hollowmere_kv_open",
		"Hollowmere",
		"Olive",
		T.olive,
		"Hollowmere KV Hood",
		"KV OD",
		0.08,
		2_800
	),
	faceCover(
		"face_hollowmere_bala",
		"Hollowmere",
		"Black",
		T.black,
		"Hollowmere Fleece Balaclava",
		"Fleece",
		0.1,
		3_400
	),
	faceCover(
		"face_hollowmere_ski",
		"Hollowmere",
		"Black",
		T.black,
		"Hollowmere Knit Ski Mask",
		"Knit BK",
		0.08,
		2_400
	),
	-- Masks.
	faceCover(
		"face_strake_respirator",
		"Strake",
		"Black",
		T.black,
		"Strake Half Respirator",
		"Respr BK",
		0.3,
		5_200
	),
	gasMask("face_strake_m50", "Strake", "Black", T.black, "Strake M-50 Gas Mask", "M-50 BK", 0.8, 24_000),
	gasMask(
		"face_grimwald_gp5",
		"Grimwald",
		"Grey",
		{ 176, 178, 166 },
		"Grimwald GP-5 Gas Mask",
		"GP-5 GY",
		0.9,
		9_000
	),
	-- Soft headwear in the helmet slot (no armour, no part slots).
	colourway(
		"hat_ballcap",
		"Helmet",
		"Cairnfield",
		"Ranger Green",
		T.ranger,
		"Ball Cap",
		"Cap RG",
		2,
		1,
		0.1,
		1_800
	),
	-- Plate carriers.
	carrier(
		"carrier_hollowmere_slick",
		"Hollowmere",
		"Veldt",
		T.veldt,
		"Hollowmere Slick Carrier",
		"Slick VD",
		3,
		38,
		2.9,
		52_000,
		3,
		2,
		0.02
	),
	carrier(
		"carrier_strake_ranger",
		"Strake",
		"Ranger Green",
		T.ranger,
		"Strake Ranger Carrier",
		"Rangr RG",
		3,
		40,
		3.2,
		60_000,
		4,
		2,
		0.02
	),
	carrier(
		"carrier_strake_lv",
		"Strake",
		"Veldt",
		T.veldt,
		"Strake LV Carrier",
		"LV VD",
		4,
		42,
		3.6,
		78_000,
		4,
		2,
		0.03
	),
	carrier(
		"carrier_grimwald_jump",
		"Grimwald",
		"Veldt",
		T.veldt,
		"Grimwald Jump Carrier",
		"Jump VD",
		4,
		44,
		3.9,
		84_000,
		4,
		3,
		0.03
	),
	carrier(
		"carrier_hollowmere_lasercut",
		"Hollowmere",
		"Veldt",
		T.veldt,
		"Hollowmere Lasercut Carrier",
		"Laser VD",
		4,
		44,
		3.8,
		88_000,
		4,
		2,
		0.03
	),
	carrier(
		"carrier_grimwald_assaulter",
		"Grimwald",
		"Veldt",
		T.veldt,
		"Grimwald Assaulter Carrier",
		"Asslt VD",
		4,
		46,
		4.6,
		96_000,
		4,
		3,
		0.04
	),
	carrier(
		"carrier_strake_op6",
		"Strake",
		"Coyote",
		T.coyote,
		"Strake OP-6 Carrier",
		"OP-6 CY",
		4,
		45,
		4.2,
		92_000,
		4,
		3,
		0.03
	),
	-- Full-coverage body armour.
	armour(
		"armor_grimwald_ot2",
		"Woodland",
		T.woodland,
		"Grimwald OT-2 Vest",
		"OT-2 WL",
		3,
		60,
		4.6,
		46_000,
		0.03
	),
	armour("armor_grimwald_iv", "Ashgrid", T.ashgrid, "Grimwald IV Vest", "IV AG", 4, 66, 7.0, 98_000, 0.05),
	armour(
		"armor_grimwald_k45",
		"Mossgrid",
		T.mossgrid,
		"Grimwald K-45 Armour",
		"K-45 MG",
		4,
		70,
		7.5,
		110_000,
		0.05
	),
	-- Plain chest rigs.
	rig(
		"rig_hollowmere_micro",
		"Hollowmere",
		"Veldt",
		T.veldt,
		"Hollowmere Micro Rig",
		"Micro VD",
		2,
		1,
		0.4,
		14_000,
		3,
		1
	),
	rig(
		"rig_strake_ak5",
		"Strake",
		"Ranger Green",
		T.ranger,
		"Strake AK-5 Rig",
		"AK-5 RG",
		3,
		2,
		0.7,
		18_000,
		4,
		2
	),
	rig(
		"rig_hollowmere_mk3",
		"Hollowmere",
		"Veldt",
		T.veldt,
		"Hollowmere MK-3 Rig",
		"MK-3 VD",
		3,
		2,
		0.9,
		26_000,
		5,
		2
	),
	rig(
		"rig_grimwald_t56",
		"Grimwald",
		"Olive",
		T.olive,
		"Grimwald T-56 Chest Rig",
		"T-56 OD",
		3,
		2,
		0.6,
		12_000,
		5,
		1
	),
	-- A belt harness, worn in the rig slot (there is no belt slot).
	rig(
		"rig_grimwald_harrier",
		"Grimwald",
		"Olive",
		T.olive,
		"Grimwald Harrier Harness",
		"Harri OD",
		3,
		3,
		1.3,
		30_000,
		4,
		3
	),
	-- Backpacks.
	backpack(
		"pack_grimwald_trizip",
		"Grimwald",
		"Coyote",
		T.coyote,
		"Grimwald Tri-Zip Pack",
		"TriZp CY",
		4,
		1.5,
		28_000,
		5
	),
	backpack(
		"pack_strake_longgun",
		"Strake",
		"Coyote",
		T.coyote,
		"Strake Long-Gun Pack",
		"LGun CY",
		5,
		2.1,
		42_000,
		6
	),
} :: { ItemDef }
