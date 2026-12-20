--!strict
-- Colour variants (ItemVariants.luau): one product in several colours shares
-- its base's stats and mesh, and is named "<colour> <product>". Also the
-- distinct helmet types of the gear variety plan.
local GearArt = require("../src/shared/GearArt")
local ItemVariants = require("../src/shared/ItemVariants")
local Items = require("../src/shared/Items")
local T = require("./TestKit")

local fs = require("@lune/fs")

-- Fields a colour variant takes from its base unless ItemVariants overrides them.
local INHERITED = {
	"category",
	"brand",
	"product",
	"width",
	"height",
	"maxStack",
	"gridWidth",
	"gridHeight",
	"blocksFaceCover",
	"blocksEyewear",
}

local function sameArmor(a: any, b: any, label: string)
	T.eq(a ~= nil, b ~= nil, `{label} armor present`)
	if a == nil or b == nil then
		return
	end
	T.eq(a.class, b.class, `{label} class`)
	T.eq(a.durability, b.durability, `{label} durability`)
	T.eq(a.ricochet, b.ricochet, `{label} ricochet`)
	T.eq(a.speedPenalty, b.speedPenalty, `{label} speed penalty`)
	T.eq(table.concat(a.zones, ","), table.concat(b.zones, ","), `{label} zones`)
	T.eq(table.concat(a.coverage or {}, ","), table.concat(b.coverage or {}, ","), `{label} coverage`)
end

local function covers(id: string, zone: string): boolean
	local armor = Items.getOrError(id).armor
	return armor ~= nil and armor.coverage ~= nil and table.find(armor.coverage, zone :: any) ~= nil
end

return {
	{
		name = "every colour variant inherits its base's stats, size, slots and price",
		run = function()
			T.truthy(#ItemVariants.LIST >= 5, "variant count")
			for _, v in ItemVariants.LIST do
				local def = Items.getOrError(v.id)
				local base = Items.getOrError(v.variantOf)
				T.eq(def.variantOf, base.id, `{v.id} variantOf`)
				T.eq(base.variantOf, nil, `{base.id} is not itself a variant`)
				for _, field in INHERITED do
					T.eq((def :: any)[field], (base :: any)[field], `{v.id} {field}`)
				end
				T.eq(def.basePrice, v.basePrice or base.basePrice, `{v.id} price`)
				T.eq(def.weight, v.weight or base.weight, `{v.id} weight`)
				sameArmor(def.armor, v.armor or base.armor, v.id)
			end
		end,
	},
	{
		name = "colourways are named <colour> <product>",
		run = function()
			local want = {
				helmet_ballistic = "Olive Ballistic Helmet",
				helmet_hc1 = "Tan Ballistic Helmet",
				helmet_bulwark = "Coyote Ballistic Helmet",
				helmet_arc3 = "Ranger Green Ballistic Helmet",
				helmet_hc4_shield = "Olive HC-4 Shield Helmet",
				helmet_visor = "Black HC-4 Shield Helmet",
				helmet_tidewater = "Grey Tidewater Bump Helmet",
				helmet_ventline = "Black Tidewater Bump Helmet",
				helmet_beret = "Maroon Service Beret",
				helmet_beret_bk = "Black Service Beret",
				helmet_beret_rg = "Ranger Green Service Beret",
				helmet_beret_tn = "Tan Service Beret",
				helmet_patrolcap = "Veldt Patrol Cap",
				helmet_cap_back = "Black Backwards Ball Cap",
				face_balaclava_od = "Olive Open-Face Balaclava",
				face_balaclava_bk = "Black Open-Face Balaclava",
				face_balaclava_tn = "Tan Open-Face Balaclava",
				face_balaclava_slot = "Black Eye-Slot Balaclava",
				face_skimask = "Black Three-Hole Ski Mask",
				face_gaiter = "Veldt Neck Gaiter",
				face_gaiter_cy = "Coyote Neck Gaiter",
				face_shemagh_sd = "Sand Shemagh",
				face_shemagh_od = "Olive Shemagh",
			}
			for id, name in want do
				T.eq(Items.getOrError(id).name, name, id)
			end
			for _, def in Items.all() do
				if def.product ~= nil then
					T.eq(def.name, ItemVariants.name(def.colour :: string, def.product :: string), def.id)
					T.truthy(def.tint ~= nil and #(def.tint :: { number }) == 3, `{def.id} tint`)
				end
				T.truthy(#def.shortName <= Items.SHORT_NAME_MAX, `{def.id} short name`)
			end
			-- Colourways of one product have different colours and short names.
			local seen: { [string]: boolean } = {}
			for _, def in Items.colourways("helmet_hc1") do
				T.falsy(seen[def.colour :: string], `{def.id} colour repeats`)
				seen[def.colour :: string] = true
			end
		end,
	},
	{
		name = "baseOf and colourways group a product, base first",
		run = function()
			T.eq(Items.baseOf("helmet_arc3"), "helmet_ballistic")
			T.eq(Items.baseOf("helmet_ballistic"), "helmet_ballistic")
			T.eq(Items.baseOf("helmet_anvil"), "helmet_anvil", "no variants")
			T.eq(Items.baseOf("nope"), "nope", "unknown id")
			local ids = {}
			for _, def in Items.colourways("helmet_bulwark") do
				table.insert(ids, def.id)
			end
			T.eq(table.concat(ids, ","), "helmet_ballistic,helmet_hc1,helmet_bulwark,helmet_arc3")
			T.eq(#Items.colourways("helmet_anvil"), 1)
			T.eq(Items.colourways("helmet_visor")[1].id, "helmet_hc4_shield")
		end,
	},
	{
		name = "resolve copies the base, applies overrides and refuses bad bases",
		run = function()
			local base = Items.getOrError("helmet_ballistic")
			local v = ItemVariants.resolve(base, {
				id = "helmet_test_bk",
				variantOf = base.id,
				colour = "Black",
				tint = { 24, 24, 24 },
				shortName = "Balst BK",
				basePrice = 70_000,
			})
			T.eq(v.name, "Black Ballistic Helmet")
			T.eq(v.basePrice, 70_000, "price override")
			T.eq(v.weight, base.weight, "weight inherited")
			T.eq(v.armor, base.armor, "armor inherited")
			T.eq(v.variantOf, base.id)
			T.eq(base.colour, "Olive", "base untouched")
			local spec: ItemVariants.Variant =
				{ id = "x", variantOf = "helmet_anvil", colour = "Red", tint = { 1, 2, 3 }, shortName = "X" }
			T.falsy(pcall(ItemVariants.resolve, Items.getOrError("helmet_anvil"), spec), "no product")
			spec.variantOf = "helmet_hc1"
			T.falsy(pcall(ItemVariants.resolve, Items.getOrError("helmet_hc1"), spec), "variant of a variant")
		end,
	},
	{
		name = "variants fall back to the base's art and stand-in, repainted",
		run = function()
			T.eq(table.concat(GearArt.artIds("helmet_hc1"), ","), "helmet_hc1,helmet_ballistic")
			T.eq(table.concat(GearArt.artIds("helmet_ballistic"), ","), "helmet_ballistic")
			T.eq(
				table.concat(GearArt.artIds("balaclava"), ","),
				"face_balaclava_bk,face_balaclava_od",
				"worn-kit look of a variant"
			)
			T.eq(table.concat(GearArt.artIds("halfmask"), ","), "face_halfmask", "worn-kit look")
			T.eq(GearArt.lookId("helmet_ventline"), "helmet_tidewater")
			local to, from = GearArt.tint("helmet_hc1", "helmet_ballistic")
			T.eq(table.concat(to or {}, ","), "160,140,104", "tan")
			T.eq(table.concat(from or {}, ","), "84,90,62", "olive")
			T.eq(GearArt.tint("helmet_hc1", "helmet_hc1"), nil, "own art: no repaint")
			T.eq(GearArt.tint("balaclava", "face_balaclava_bk"), nil, "own art by look: no repaint")
			local fto, ffrom = GearArt.tint("balaclava", "face_balaclava_od")
			T.eq(table.concat(fto or {}, ","), "24,24,24", "black balaclava")
			T.eq(table.concat(ffrom or {}, ","), "84,90,62", "olive base")
			T.eq(GearArt.tint("halfmask", "face_halfmask"), nil, "no tints")
		end,
	},
	{
		name = "every helmet, armor, rig and pack has a stand-in look (own or its base's)",
		run = function()
			-- GearLook builds Roblox instances, so read its source for the ids.
			local source = fs.readFile("src/shared/GearLook.luau")
			local function has(id: string): boolean
				return string.find(source, `\n\t{id} = `, 1, true) ~= nil
			end
			for _, def in Items.all() do
				local c = def.category
				if c == "Helmet" or c == "Armor" or c == "Rig" or c == "Backpack" then
					if def.variantOf ~= nil then
						T.falsy(has(def.id), `{def.id} borrows its base's look`)
						T.truthy(has(def.variantOf :: string), `{def.id} base look`)
					else
						T.truthy(has(def.id), `{def.id} look`)
					end
				end
			end
		end,
	},
	{
		name = "distinct helmet types: coverage and protection fit the shape",
		run = function()
			-- High-cut ballistic leaves the ears open; mid-cut and deep shells cover them.
			T.falsy(covers("helmet_ballistic", "head.ears"), "high-cut ears")
			for _, id in { "helmet_ridge6", "helmet_ridge6_mandible", "helmet_pasgt", "helmet_sphere" } do
				T.truthy(covers(id, "head.ears"), `{id} ears`)
				T.truthy(covers(id, "head.back"), `{id} nape`)
			end
			T.truthy(covers("helmet_ridge6_mandible", "head.jaw"), "mandible jaw")
			T.falsy(covers("helmet_ridge6", "head.jaw"), "no mandible")
			T.truthy(covers("helmet_hc4_shield", "head.face"), "shield")
			T.truthy(covers("helmet_halo_visor", "head.face"), "mask visor")
			-- Soft headwear has no armor; bump helmets barely any.
			for _, id in
				{
					"helmet_fieldcap",
					"helmet_beanie",
					"helmet_beret",
					"helmet_beret_rg",
					"helmet_patrolcap",
					"helmet_cap_back",
				}
			do
				local def = Items.getOrError(id)
				T.eq(def.category, "Helmet", id)
				T.eq(def.armor, nil, `{id} has no armor`)
			end
			T.eq((Items.getOrError("helmet_tidewater").armor :: any).class, 1, "bump class")
			T.eq((Items.getOrError("helmet_ventline").armor :: any).class, 1, "black bump class")
			T.eq((Items.getOrError("helmet_pasgt").armor :: any).class, 3, "kevlar class")
			local sphere = Items.getOrError("helmet_sphere")
			T.eq((sphere.armor :: any).class, 4, "steel sphere class")
			T.truthy(sphere.weight > Items.getOrError("helmet_ballistic").weight, "steel is heavy")
		end,
	},
	{
		name = "face covers: one shape per type, other colours are variants",
		run = function()
			local function colourIds(id: string): string
				local ids = {}
				for _, def in Items.colourways(id) do
					table.insert(ids, def.id)
				end
				return table.concat(ids, ",")
			end
			T.eq(
				colourIds("face_balaclava_bk"),
				"face_balaclava_od,face_balaclava_bk,face_balaclava_tn",
				"open-face"
			)
			T.eq(colourIds("face_balaclava_slot"), "face_balaclava_slot", "eye-slot")
			T.eq(colourIds("face_skimask"), "face_skimask", "ski mask")
			T.eq(colourIds("face_gaiter_cy"), "face_gaiter,face_gaiter_cy", "gaiter")
			T.eq(colourIds("face_shemagh_od"), "face_shemagh_sd,face_shemagh_od", "shemagh")
			-- Each type has its own product (its own mesh).
			local products: { [string]: string } = {}
			for _, def in Items.all() do
				if def.category == "FaceCover" and def.variantOf == nil then
					local product = def.product or def.id
					T.eq(products[product], nil, `{def.id} shares a product`)
					products[product] = def.id
					if def.product ~= nil then
						T.eq(def.armor, nil, `{def.id} cloth has no armor`)
					end
				end
			end
			-- Variants show their own colour: a look of their own.
			T.eq(Items.getOrError("face_balaclava_bk").look, "balaclava")
			T.eq(Items.getOrError("face_gaiter_cy").look, "gaiter_coyote")
		end,
	},
	{
		name = "colourway sets: camo prints are flagged and never tinted onto art",
		run = function()
			local n = 0
			for _, v in ItemVariants.LIST do
				n += 1
				local def = Items.getOrError(v.id)
				T.eq(def.camo == true, ItemVariants.CAMO[def.colour :: string] == true, `{v.id} camo flag`)
			end
			T.truthy(n >= 68, `variant count {n}`)
			for _, def in Items.all() do
				if def.colour ~= nil then
					T.eq(
						def.camo == true,
						ItemVariants.CAMO[def.colour :: string] == true,
						`{def.id} camo flag`
					)
				end
			end
			-- Solid on solid: repainted. Camo variant: base art as it is.
			T.eq(
				table.concat(GearArt.artTint("carrier_lpv2_bk", "carrier_lpv2") or {}, ","),
				"24,24,24",
				"black"
			)
			T.eq(GearArt.artTint("carrier_lpv2_vd", "carrier_lpv2"), nil, "Veldt shows the base untinted")
			T.eq(GearArt.artTint("armor_flak9_mg", "armor_flak9"), nil, "Mossgrid shows the base untinted")
			-- Solid on a camo base: the base's print stays.
			T.eq(GearArt.artTint("rig_fieldman_od", "rig_fieldman"), nil, "olive on a woodland base")
			T.eq(GearArt.artTint("carrier_lpv2_vd", "carrier_lpv2_vd"), nil, "own art")
			-- Stand-ins still take the camo's main colour.
			local to = GearArt.tint("carrier_lpv2_vd", "carrier_lpv2")
			T.eq(table.concat(to or {}, ","), "128,118,88", "Veldt stand-in colour")
			-- Shells (not cloth worn kit): camo costs a little more, solid the same.
			for _, v in ItemVariants.LIST do
				local def, base = Items.getOrError(v.id), Items.getOrError(v.variantOf)
				if def.look ~= nil then
					continue
				end
				T.truthy(def.basePrice >= base.basePrice, `{v.id} price`)
				T.truthy(def.basePrice <= base.basePrice * 1.1, `{v.id} price at most +10%`)
				if def.camo ~= true then
					T.eq(def.basePrice, base.basePrice, `{v.id} solid colour costs the same`)
				end
			end
			T.eq(Items.getOrError("carrier_rook_vd").name, "Veldt Rook Plate Carrier")
			T.eq(Items.getOrError("armor_flak9_ag").name, "Ashgrid Flak-9 Vest")
			T.eq(Items.getOrError("hp_cover_multicam").name, "Veldt Helmet Cover")
		end,
	},
	{
		name = "backpacks: five types, a bigger bag holds more",
		run = function()
			local order = { "daypack", "pack_medic", "pack_patrol", "pack_assault", "pack_ruck" }
			local last = 0
			for _, id in order do
				local def = Items.getOrError(id)
				T.eq(def.category, "Backpack", id)
				T.eq(def.variantOf, nil, `{id} is its own type`)
				local cells = (def.gridWidth :: number) * (def.gridHeight :: number)
				T.truthy(cells >= last, `{id} grid`)
				last = cells
				T.truthy(#Items.colourways(id) >= 3, `{id} colourways`)
			end
		end,
	},
}
