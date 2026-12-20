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
} :: { [string]: { number } })

local T = ItemVariants.TINTS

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
} :: { Variant })

return table.freeze(ItemVariants)
