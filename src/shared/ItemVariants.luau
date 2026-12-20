--!strict
-- Colour variants: items that are the same product (one 3D model) as a base
-- item in another colour. A variant copies everything from its base (armor
-- class, durability, zones, weight, size, slots, blocks flags, price) unless
-- it overrides it here, and is named "<colour> <product>" from the base's
-- `product`. Pure data plus the merge rule; Items.luau appends the results.
--
-- Art: a variant uses its own Assets.Gear.<id> when that exists (own
-- textures on the shared mesh), else its base's art, recoloured to `tint`
-- where the art is tint-ready; the stand-in look is the base's, recoloured
-- (GearArt.artIds, GearLook). Worn kit (face covers) names its own look,
-- the base's shape drawn in the variant's colour.
--
-- Ids stay stable (saves, loot, AI and trader tables name them).

local Types = require("./Types")

type ItemDef = Types.ItemDef

export type Variant = {
	id: string,
	variantOf: string,
	colour: string,
	tint: { number },
	shortName: string,
	-- Optional overrides; anything not listed comes from the base.
	basePrice: number?,
	weight: number?,
	armor: Types.ArmorDef?,
	-- Worn kit (face covers): the variant's own GearLook id, so its stand-in
	-- shows its colour and its art is filed under it (GearArt.artId).
	look: string?,
	-- A printed camo pattern (ItemVariants.CAMO), not a solid colour: a tint
	-- can't paint it, so borrowed art is shown untinted (GearArt.artTint)
	-- until the variant has its own albedo map.
	camo: boolean?,
}

local ItemVariants = {}

-- The display name of a colourway.
function ItemVariants.name(colour: string, product: string): string
	return `{colour} {product}`
end

-- The item a variant becomes, given its base. Errors when the base can't
-- have colour variants (no product or colour, or itself a variant).
function ItemVariants.resolve(base: ItemDef, v: Variant): ItemDef
	local product = base.product
	if product == nil or base.colour == nil then
		error(`{v.id}: base {base.id} needs a product and a colour`)
	end
	if base.variantOf ~= nil then
		error(`{v.id}: base {base.id} is itself a variant of {base.variantOf}`)
	end
	local def = table.clone(base)
	def.id = v.id
	def.name = ItemVariants.name(v.colour, product)
	def.shortName = v.shortName
	def.colour = v.colour
	def.tint = v.tint
	def.variantOf = base.id
	def.basePrice = v.basePrice or base.basePrice
	def.weight = v.weight or base.weight
	def.armor = v.armor or base.armor
	def.look = v.look or base.look
	def.camo = v.camo
	return def
end

-- Colours shared with GearLook's stand-in palette.
ItemVariants.TINTS = table.freeze({
	olive = { 84, 90, 62 },
	tan = { 160, 140, 104 },
	coyote = { 118, 98, 72 },
	ranger = { 96, 100, 74 },
	black = { 24, 24, 24 },
	grey = { 98, 100, 98 },
	woodland = { 70, 78, 56 },
	-- Our own camo prints (main colour, for stand-ins): Veldt is the
	-- multi-tone blotch camo, Mossgrid the green and Ashgrid the grey pixel
	-- (digital) camo, Desert Digital the sand pixel camo. Never a real camo
	-- name.
	veldt = { 128, 118, 88 },
	mossgrid = { 78, 92, 62 },
	ashgrid = { 132, 136, 128 },
	desertdigital = { 150, 132, 100 },
} :: { [string]: { number } })

local T = ItemVariants.TINTS

-- Colour names that are camo prints rather than solid colours. Every item
-- in one of these has `camo = true` (Items.luau checks).
ItemVariants.CAMO = table.freeze({
	Veldt = true,
	Woodland = true,
	Mossgrid = true,
	Ashgrid = true,
	["Desert Digital"] = true,
} :: { [string]: boolean })

-- Tint for each colour name used by the colourway sets below.
local BY_NAME: { [string]: { number } } = {
	Black = T.black,
	Tan = T.tan,
	Coyote = T.coyote,
	Olive = T.olive,
	["Ranger Green"] = T.ranger,
	Grey = T.grey,
	Woodland = T.woodland,
	Veldt = T.veldt,
	Mossgrid = T.mossgrid,
	Ashgrid = T.ashgrid,
	["Desert Digital"] = T.desertdigital,
}

-- A colourway of `base` in the named colour: tint and camo follow the name.
local function cw(base: string, id: string, colour: string, shortName: string, price: number?): Variant
	local tint = BY_NAME[colour]
	if tint == nil then
		error(`{id}: unknown colour {colour}`)
	end
	return {
		id = id,
		variantOf = base,
		colour = colour,
		tint = tint,
		shortName = shortName,
		basePrice = price,
		camo = if ItemVariants.CAMO[colour] then true else nil,
	}
end

ItemVariants.LIST = table.freeze({
	-- Ballistic Helmet (high-cut, base helmet_ballistic in olive).
	{
		id = "helmet_hc1",
		variantOf = "helmet_ballistic",
		colour = "Tan",
		tint = T.tan,
		shortName = "Balst TN",
	},
	{
		id = "helmet_bulwark",
		variantOf = "helmet_ballistic",
		colour = "Coyote",
		tint = T.coyote,
		shortName = "Balst CY",
	},
	{
		id = "helmet_arc3",
		variantOf = "helmet_ballistic",
		colour = "Ranger Green",
		tint = T.ranger,
		shortName = "Balst RG",
	},
	-- HC-4 Shield Helmet (base helmet_hc4_shield in olive).
	{
		id = "helmet_visor",
		variantOf = "helmet_hc4_shield",
		colour = "Black",
		tint = T.black,
		shortName = "HC-4 BK",
	},
	-- Tidewater Bump Helmet (base helmet_tidewater in grey).
	{
		id = "helmet_ventline",
		variantOf = "helmet_tidewater",
		colour = "Black",
		tint = T.black,
		shortName = "Tidew BK",
	},
	{
		id = "helmet_tidewater_tn",
		variantOf = "helmet_tidewater",
		colour = "Tan",
		tint = T.tan,
		shortName = "Tidew TN",
	},
	-- Service Beret (soft, base helmet_beret in maroon).
	{
		id = "helmet_beret_bk",
		variantOf = "helmet_beret",
		colour = "Black",
		tint = T.black,
		shortName = "Beret BK",
	},
	{
		id = "helmet_beret_rg",
		variantOf = "helmet_beret",
		colour = "Ranger Green",
		tint = T.ranger,
		shortName = "Beret RG",
	},
	{
		id = "helmet_beret_tn",
		variantOf = "helmet_beret",
		colour = "Tan",
		tint = T.tan,
		shortName = "Beret TN",
	},
	-- Open-Face Balaclava (base face_balaclava_od in olive).
	{
		id = "face_balaclava_bk",
		variantOf = "face_balaclava_od",
		colour = "Black",
		tint = T.black,
		shortName = "Balac BK",
		look = "balaclava",
	},
	{
		id = "face_balaclava_tn",
		variantOf = "face_balaclava_od",
		colour = "Tan",
		tint = T.tan,
		shortName = "Balac TN",
		basePrice = 2_800,
		look = "balaclava_tan",
	},
	-- Shemagh (base face_shemagh_sd in sand).
	{
		id = "face_shemagh_od",
		variantOf = "face_shemagh_sd",
		colour = "Olive",
		tint = T.olive,
		shortName = "Shmg OD",
		look = "shemagh_olive",
	},
	-- Neck Gaiter (base face_gaiter in Veldt camo).
	{
		id = "face_gaiter_cy",
		variantOf = "face_gaiter",
		colour = "Coyote",
		tint = T.coyote,
		shortName = "Gaitr CY",
		look = "gaiter_coyote",
	},
	-- Colourway sets (Eren: "have tan / black or other versions"). Only the
	-- colours the real kind of kit comes in; camo prints cost a little more.
	-- Plate carriers.
	cw("carrier_lpv2", "carrier_lpv2_bk", "Black", "LPV2 BK"),
	cw("carrier_lpv2", "carrier_lpv2_rg", "Ranger Green", "LPV2 RG"),
	cw("carrier_lpv2", "carrier_lpv2_vd", "Veldt", "LPV2 VD", 62_000),
	cw("carrier_drift3", "carrier_drift3_bk", "Black", "Drft BK"),
	cw("carrier_drift3", "carrier_drift3_cy", "Coyote", "Drft CY"),
	cw("carrier_rook", "carrier_rook_cy", "Coyote", "Rook CY"),
	cw("carrier_rook", "carrier_rook_rg", "Ranger Green", "Rook RG"),
	cw("carrier_rook", "carrier_rook_vd", "Veldt", "Rook VD", 118_000),
	cw("carrier_phalanx", "carrier_phalanx_bk", "Black", "Phlx BK"),
	cw("carrier_phalanx", "carrier_phalanx_cy", "Coyote", "Phlx CY"),
	cw("carrier_trench5", "carrier_trench5_vd", "Veldt", "Trnch VD"),
	cw("carrier_trench5", "carrier_trench5_rg", "Ranger Green", "Trnch RG"),
	cw("carrier_breacher", "carrier_breacher_cy", "Coyote", "Brch CY"),
	cw("carrier_breacher", "carrier_breacher_vd", "Veldt", "Brch VD", 226_000),
	cw("carrier_hold6", "carrier_hold6_bk", "Black", "Hold BK"),
	cw("carrier_lowline4", "carrier_lowline4_cy", "Coyote", "Lowl CY"),
	-- Chest rigs.
	cw("rig_strap", "rig_strap_bk", "Black", "Strap BK"),
	cw("rig_strap", "rig_strap_cy", "Coyote", "Strap CY"),
	cw("rig_fieldman", "rig_fieldman_od", "Olive", "Fldmn OD"),
	cw("rig_fieldman", "rig_fieldman_bk", "Black", "Fldmn BK"),
	cw("rig_recce", "rig_recce_bk", "Black", "Recce BK"),
	cw("rig_recce", "rig_recce_vd", "Veldt", "Recce VD", 26_000),
	cw("rig_split6", "rig_split6_bk", "Black", "Split BK"),
	cw("rig_split6", "rig_split6_cy", "Coyote", "Split CY"),
	cw("rig_split6", "rig_split6_vd", "Veldt", "Split VD", 39_000),
	cw("rig_minnow", "rig_minnow_cy", "Coyote", "Minno CY"),
	cw("rig_minnow", "rig_minnow_rg", "Ranger Green", "Minno RG"),
	cw("rig_haul4", "rig_haul4_bk", "Black", "Haul BK"),
	-- Body armour: soft vests in woodland and the two pixel camos.
	cw("armor_flak9", "armor_flak9_wl", "Woodland", "Flak9 WL", 36_000),
	cw("armor_flak9", "armor_flak9_mg", "Mossgrid", "Flak9 MG", 36_000),
	cw("armor_flak9", "armor_flak9_ag", "Ashgrid", "Flak9 AG", 36_000),
	cw("armor_gatekeeper", "armor_gatekeeper_ag", "Ashgrid", "Gate AG", 62_000),
	cw("armor_gatekeeper", "armor_gatekeeper_bk", "Black", "Gate BK"),
	cw("armor_pi4", "armor_pi4_bk", "Black", "PI4 BK"),
	cw("armor_pi4", "armor_pi4_mg", "Mossgrid", "PI4 MG", 90_000),
	cw("armor_undercover", "armor_undercover_tn", "Tan", "Undcv TN"),
	cw("armor_featherline", "armor_featherline_bk", "Black", "Fthr BK"),
	-- Helmets and soft headwear.
	cw("helmet_ridge6", "helmet_ridge6_bk", "Black", "Rdg6 BK"),
	cw("helmet_ridge6", "helmet_ridge6_cy", "Coyote", "Rdg6 CY"),
	cw("helmet_ridge6", "helmet_ridge6_vd", "Veldt", "Rdg6 VD", 158_000),
	cw("helmet_pasgt", "helmet_pasgt_od", "Olive", "K-85 OD"),
	cw("helmet_fieldcap", "helmet_fieldcap_vd", "Veldt", "Boon VD"),
	cw("helmet_fieldcap", "helmet_fieldcap_tn", "Tan", "Boon TN"),
	cw("helmet_beanie", "helmet_beanie_od", "Olive", "Bean OD"),
	cw("helmet_beanie", "helmet_beanie_cy", "Coyote", "Bean CY"),
	-- Backpacks.
	cw("daypack", "daypack_bk", "Black", "Dpack BK"),
	cw("daypack", "daypack_vd", "Veldt", "Dpack VD", 15_000),
	cw("pack_medic", "pack_medic_bk", "Black", "Medic BK"),
	cw("pack_medic", "pack_medic_vd", "Veldt", "Medic VD", 20_500),
	cw("pack_assault", "pack_assault_bk", "Black", "Aslt BK"),
	cw("pack_assault", "pack_assault_rg", "Ranger Green", "Aslt RG"),
	cw("pack_assault", "pack_assault_vd", "Veldt", "Aslt VD", 34_500),
	cw("pack_patrol", "pack_patrol_cy", "Coyote", "PPack CY"),
	cw("pack_patrol", "pack_patrol_rg", "Ranger Green", "PPack RG"),
	cw("pack_ruck", "pack_ruck_od", "Olive", "Ruck OD"),
	cw("pack_ruck", "pack_ruck_wl", "Woodland", "Ruck WL", 51_000),
} :: { Variant })

return table.freeze(ItemVariants)
