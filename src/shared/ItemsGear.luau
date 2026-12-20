--!strict
-- Worn kit beyond helmets and armor: headsets, face covers, eyewear,
-- armbands and melee weapons, one equipment slot each (EquipSlots). Pure
-- data; Items.luau appends these to its list. Names are "Brand Model kind",
-- brands are Greyline's own.
--
-- `look` names the GearLook piece set drawn on the body while worn.
-- Headset `hearing` shapes what the wearer hears (Hearing.luau, applied on
-- the client by HeadsetHearing); melee stats drive the melee attack
-- (Melee.luau, MeleeCombat on the server).

local ItemVariants = require("./ItemVariants")
local Types = require("./Types")

type ItemDef = Types.ItemDef

local function headset(
	id: string,
	brand: string,
	model: string,
	short: string,
	width: number,
	height: number,
	weight: number,
	price: number,
	hearing: number,
	look: string
): ItemDef
	return {
		id = id,
		name = `{brand} {model}`,
		brand = brand,
		shortName = short,
		category = "Headset",
		width = width,
		height = height,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		hearing = hearing,
		look = look,
	}
end

local function faceCover(
	id: string,
	brand: string,
	model: string,
	short: string,
	width: number,
	height: number,
	weight: number,
	price: number,
	look: string,
	armor: Types.ArmorDef?
): ItemDef
	return {
		id = id,
		name = `{brand} {model}`,
		brand = brand,
		shortName = short,
		category = "FaceCover",
		width = width,
		height = height,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		look = look,
		armor = armor,
	}
end

-- A cloth face cover sold as a colourway: named "<colour> <product>", `tint`
-- its main colour (stand-ins and tint-ready art). No protection.
local function clothCover(
	id: string,
	brand: string,
	product: string,
	colour: string,
	tint: { number },
	short: string,
	price: number,
	look: string,
	weight: number?
): ItemDef
	local def = faceCover(id, brand, product, short, 1, 1, weight or 0.08, price, look)
	def.name = `{colour} {product}`
	def.product = product
	def.colour = colour
	def.tint = tint
	def.camo = if ItemVariants.CAMO[colour] then true else nil
	return def
end

local function eyewear(
	id: string,
	brand: string,
	model: string,
	short: string,
	width: number,
	weight: number,
	price: number,
	look: string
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
		look = look,
	}
end

local function armband(id: string, colorName: string, short: string, color: { number }): ItemDef
	return {
		id = id,
		name = `{colorName} armband`,
		shortName = short,
		category = "Armband",
		width = 1,
		height = 1,
		weight = 0.02,
		basePrice = 900,
		maxStack = 1,
		color = color,
		colorName = colorName,
		look = id,
	}
end

local function melee(
	id: string,
	brand: string,
	model: string,
	short: string,
	height: number,
	weight: number,
	price: number,
	stats: Types.MeleeDef,
	look: string
): ItemDef
	return {
		id = id,
		name = `{brand} {model}`,
		brand = brand,
		shortName = short,
		category = "Melee",
		width = 1,
		height = height,
		weight = weight,
		basePrice = price,
		maxStack = 1,
		melee = stats,
		look = look,
	}
end

-- Armored masks cover the face and jaw only; a helmet that covers the same
-- zone is checked first (ArmorSlots.protector).
local function faceArmor(class: number, durability: number, ricochet: number?): Types.ArmorDef
	return {
		class = class,
		durability = durability,
		zones = { "head" },
		coverage = { "head.face", "head.jaw" },
		ricochet = ricochet,
	}
end

return {
	-- Headsets: an earpiece, passive muffs, then electronic comms headsets
	-- that pass quiet sounds through (hearing > 1) and shut out gunfire.
	headset(
		"headset_tap1",
		"Quillmere",
		"Tap-1 radio earpiece",
		"Tap-1",
		1,
		1,
		0.05,
		6_500,
		1.0,
		"headset_earbud"
	),
	headset(
		"headset_shell",
		"Tolvane",
		"Shell passive ear defenders",
		"Shell ED",
		2,
		2,
		0.32,
		4_000,
		0.8,
		"headset_earpro"
	),
	headset(
		"headset_hush3",
		"Quillmere",
		"Hush-3 electronic ear protection",
		"Hush-3",
		2,
		2,
		0.36,
		18_000,
		1.15,
		"headset_slim"
	),
	headset(
		"headset_relay",
		"Tolvane",
		"Relay comms headset",
		"Relay",
		2,
		2,
		0.42,
		32_000,
		1.25,
		"headset_comms"
	),
	headset(
		"headset_sentinel",
		"Quillmere",
		"Sentinel-6 comms headset",
		"Sentinel",
		2,
		2,
		0.44,
		48_000,
		1.35,
		"headset_comms_tan"
	),
	headset(
		"headset_ridgeline",
		"Strake",
		"Ridgeline amplified headset",
		"Ridgeln",
		2,
		2,
		0.4,
		62_000,
		1.4,
		"headset_comms_olive"
	),
	-- Face covers: cloth (no protection) and two armored masks. One shape per
	-- type; other colours of a cloth cover are colour variants
	-- (ItemVariants.luau).
	clothCover(
		"face_balaclava_od",
		"Hollowmere",
		"Open-Face Balaclava",
		"Olive",
		{ 84, 90, 62 },
		"Balac OD",
		2_500,
		"balaclava_olive"
	),
	clothCover(
		"face_balaclava_slot",
		"Hollowmere",
		"Eye-Slot Balaclava",
		"Black",
		{ 24, 24, 24 },
		"Slot BK",
		2_900,
		"balaclava_slot"
	),
	clothCover(
		"face_skimask",
		"Eldmark",
		"Three-Hole Ski Mask",
		"Black",
		{ 24, 24, 24 },
		"Ski BK",
		2_200,
		"skimask"
	),
	clothCover(
		"face_gaiter",
		"Cairnfield",
		"Neck Gaiter",
		"Veldt",
		{ 128, 118, 88 },
		"Gaitr VD",
		1_800,
		"gaiter",
		0.05
	),
	clothCover(
		"face_shemagh_sd",
		"Cairnfield",
		"Shemagh",
		"Sand",
		{ 150, 132, 100 },
		"Shemagh",
		3_200,
		"shemagh",
		0.15
	),
	faceCover("face_halfmask", "Hollowmere", "Rook half-mask", "Rook HM", 1, 1, 0.12, 4_800, "halfmask"),
	faceCover(
		"face_visage",
		"Grimwald",
		"Visage steel face mask",
		"Visage",
		2,
		1,
		1.1,
		42_000,
		"mask_steel",
		faceArmor(2, 20, 0.2)
	),
	faceCover(
		"face_fm3",
		"Varrow",
		"FM-3 ballistic face mask",
		"FM-3",
		2,
		2,
		0.9,
		86_000,
		"mask_ballistic",
		faceArmor(3, 26, 0.25)
	),
	-- Eyewear.
	eyewear(
		"eyes_clearline",
		"Lumivane",
		"Clearline shooting glasses",
		"Clearln",
		1,
		0.04,
		2_200,
		"glasses_clear"
	),
	eyewear(
		"eyes_rimline",
		"Lumivane",
		"Rimline framed shooting glasses",
		"Rimline",
		1,
		0.03,
		2_600,
		"glasses_rim"
	),
	eyewear("eyes_pilot", "Lumivane", "Pilot sunglasses", "Pilot", 1, 0.03, 3_000, "glasses_pilot"),
	eyewear(
		"eyes_shade2",
		"Ostrin Optics",
		"Shade-2 ballistic glasses",
		"Shade-2",
		1,
		0.05,
		5_400,
		"glasses"
	),
	eyewear(
		"eyes_amberline",
		"Ostrin Optics",
		"Amberline ballistic glasses",
		"Amberln",
		1,
		0.05,
		6_800,
		"glasses_amber"
	),
	eyewear("eyes_gale", "Lumivane", "Gale ballistic goggles", "Gale", 2, 0.18, 9_500, "goggles"),
	eyewear(
		"eyes_dustguard",
		"Ostrin Optics",
		"Dustguard goggles",
		"Dustgard",
		2,
		0.2,
		12_000,
		"goggles_tan"
	),
	-- Armbands (team colours).
	armband("armband_red", "Red", "Band RD", { 168, 44, 40 }),
	armband("armband_blue", "Blue", "Band BL", { 44, 78, 156 }),
	armband("armband_yellow", "Yellow", "Band YL", { 196, 164, 40 }),
	armband("armband_white", "White", "Band WH", { 220, 220, 214 }),
	-- Melee weapons, worn in the sheath slot.
	melee(
		"melee_fold9",
		"Strake",
		"Fold-9 multitool knife",
		"Fold-9",
		1,
		0.2,
		4_200,
		{ damage = 16, reach = 2.5, swingTime = 0.4 },
		"melee_folder"
	),
	melee(
		"melee_k4",
		"Kessmark",
		"K-4 fixed-blade knife",
		"K-4",
		2,
		0.24,
		7_500,
		{ damage = 28, reach = 3, swingTime = 0.45 },
		"melee_knife"
	),
	melee(
		"melee_cane",
		"Brannoch",
		"Cane machete",
		"Cane",
		3,
		0.55,
		14_000,
		{ damage = 42, reach = 4, swingTime = 0.65 },
		"melee_machete"
	),
	melee(
		"melee_splitter",
		"Grimwald",
		"Splitter hatchet",
		"Splitter",
		2,
		0.7,
		12_000,
		{ damage = 48, reach = 3.5, swingTime = 0.75 },
		"melee_hatchet"
	),
	melee(
		"melee_breach2",
		"Kessmark",
		"Breach-2 tactical axe",
		"Breach-2",
		3,
		0.9,
		38_000,
		{ damage = 58, reach = 3.8, swingTime = 0.8 },
		"melee_axe"
	),
} :: { ItemDef }
