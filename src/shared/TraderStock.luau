--!strict
-- What each trader sells, by reputation level (1-4, PLAN.md section 9). Pure
-- data module (runs under Lune); the hideout trader screen and server
-- purchase code read it. Prices come from Items.basePrice times the trader's
-- markup, so a price change in Items carries over.
--
-- Gear rule of thumb: class 1-2 and cheap rigs at level 1, class 3 and mid
-- rigs at level 2, class 4 at level 3, class 5 (and the pricey visor) at
-- level 4. Class 6 is never sold: it only comes from the Foreman and his
-- stash.

local Items = require("./Items")
local Types = require("./Types")

export type TraderId = "quartermaster" | "doc_ilse" | "tinker" | "broker"

-- `stock` is how many a restock puts on the shelf (nil = unlimited).
export type Offer = { id: string, level: number, stock: number? }

export type Trader = {
	id: TraderId,
	name: string,
	-- One line under the name on the trader screen.
	blurb: string,
	markup: number, -- price = basePrice * markup
	-- Item categories this trader buys from players (nil = anything).
	buys: { Types.ItemCategory }?,
	-- Share of an item's base value paid when buying from a player.
	sellFactor: number,
	-- Categories bought at `favoredFactor` instead (the Broker's specialty).
	favored: { Types.ItemCategory }?,
	favoredFactor: number?,
	offers: { Offer },
}

local function offer(id: string, level: number, stock: number?): Offer
	return { id = id, level = level, stock = stock }
end

local traders: { [TraderId]: Trader } = {
	quartermaster = {
		id = "quartermaster",
		name = "Quartermaster",
		blurb = "Weapons, ammunition and protective gear.",
		markup = 1.15,
		buys = {
			"Weapon",
			"Ammo",
			"Magazine",
			"Armor",
			"Helmet",
			"Rig",
			"Backpack",
			"Headset",
			"FaceCover",
			"Eyewear",
			"Armband",
			"Melee",
			"GearPart",
		},
		sellFactor = 0.55,
		offers = {
			-- Level 1: sidearm, shotgun, plain rounds and spare mags.
			offer("p9_warden", 1, 3),
			offer("m12_harrow", 1, 2),
			offer("ammo_9mm_fmj", 1, 300),
			offer("ammo_9mm_hp", 1, 300),
			offer("ammo_12_buck", 1, 120),
			offer("ammo_556_fmj", 1, 300),
			offer("ammo_45_fmj", 1, 200),
			offer("mag_p9_15", 1, 6),
			offer("mag_ar_30", 1, 4),
			offer("daypack", 1, 3),
			-- Level 2: the service rifle and SMG, better rounds.
			offer("ar556_sentry", 2, 2),
			offer("k45_bramble", 2, 2),
			offer("ammo_556_sp", 2, 240),
			offer("ammo_45_hp", 2, 200),
			offer("ammo_12_slug", 2, 80),
			offer("ammo_308_sp", 2, 100),
			offer("mag_ar_20", 2, 4),
			offer("mag_k45_25", 2, 4),
			offer("mag_p9_21", 2, 3),
			-- Level 3: marksman rifle and piercing rounds.
			offer("sr308_longrun", 3, 1),
			offer("ammo_9mm_ap", 3, 150),
			offer("ammo_45_ap", 3, 120),
			offer("ammo_556_ap", 3, 120),
			offer("ammo_308_fmj", 3, 80),
			offer("mag_sr308_10", 3, 3),
			offer("mag_sr308_20", 3, 2),
			-- Level 4: the heavy bolt gun.
			offer("b338_ridge", 4, 1),
			offer("ammo_308_ap", 4, 60),
			offer("ammo_338_fmj", 4, 40),
			offer("ammo_338_ap", 4, 20),
			offer("mag_b338_5", 4, 2),
			-- Batch 3 (gunsmith batch): a sidearm early, rifles by level.
			offer("bg9_gallant", 1, 3),
			offer("mag_bg9_15", 1, 6),
			offer("vk556_marten", 2, 2),
			offer("cs12_drover", 2, 2),
			offer("dg55_harrier", 2, 2),
			offer("mag_vk556_30", 2, 4),
			offer("mag_dg55_30", 2, 4),
			offer("ammo_300_sub", 2, 200),
			offer("ammo_46_fmj", 2, 200),
			offer("ammo_9x21_fmj", 2, 200),
			offer("mag_ar300_30", 2, 4),
			offer("kx556_vigil", 3, 1),
			offer("dk556_osprey", 3, 1),
			offer("hn556_lance", 3, 1),
			offer("dk46_wasp", 3, 1),
			offer("mag_dk46_30", 3, 3),
			offer("ammo_65_fmj", 3, 80),
			offer("ammo_46_ap", 3, 120),
			offer("hn762_halberd", 4, 1),
			offer("dk762_gyr", 4, 1),
			offer("mag_hn762_20", 4, 2),
			offer("mag_dk762_10", 4, 2),
			offer("ammo_65_ap", 4, 40),
			-- Level 1: soft hats, bump helmets, soft vests and plain rigs.
			offer("helmet_fieldcap", 1),
			offer("helmet_beanie", 1),
			offer("helmet_cap_back", 1),
			offer("helmet_patrolcap", 1),
			offer("helmet_beret", 1),
			offer("helmet_beret_bk", 1),
			offer("helmet_ventline", 1),
			offer("helmet_tidewater", 1, 4),
			offer("helmet_steelpot", 1, 4),
			offer("helmet_cap", 1, 4),
			offer("helmet_wrenfold_caiman_bump", 1, 4),
			offer("armor_undercover", 1, 4),
			offer("vest_soft", 1, 3),
			offer("armor_beat2", 1, 3),
			offer("rig_bandolier", 1),
			offer("rig_beltline", 1),
			offer("rig_strap", 1),
			offer("rig_minnow", 1, 4),
			offer("rig_fieldman", 1, 4),
			-- Level 1 worn kit: cloth face covers, plain eyewear, muffs, armbands, a knife.
			offer("face_balaclava_bk", 1),
			offer("face_balaclava_od", 1),
			offer("face_shemagh_sd", 1),
			offer("face_skimask", 1),
			-- 2026-12-21 art batch.
			offer("face_hollowmere_kv_open", 1),
			offer("face_hollowmere_bala", 1),
			offer("face_hollowmere_ski", 1),
			offer("face_strake_respirator", 1),
			offer("rig_grimwald_t56", 1, 3),
			offer("hat_ballcap", 1),
			offer("eyes_ostrin_roamer", 1),
			offer("eyes_ostrin_navigator", 1),
			offer("face_gaiter", 1),
			offer("eyes_clearline", 1),
			offer("eyes_rimline", 1),
			offer("eyes_pilot", 1),
			offer("headset_shell", 1, 4),
			offer("headset_tap1", 1, 4),
			offer("armband_red", 1),
			offer("armband_blue", 1),
			offer("armband_yellow", 1),
			offer("armband_white", 1),
			offer("melee_k4", 1, 3),
			-- Level 1 modular gear: helmet cover.
			offer("hp_cover_multicam", 1, 4),
			-- Level 1 colourways and the slim daypack's black.
			offer("helmet_beanie_od", 1),
			offer("helmet_fieldcap_vd", 1),
			offer("armor_undercover_tn", 1, 3),
			offer("rig_strap_bk", 1),
			offer("rig_minnow_cy", 1, 4),
			offer("daypack_bk", 1, 3),
			-- Level 2: class 2-3 helmets and armor, roomier rigs, light carriers.
			offer("helmet_picket", 2, 3),
			offer("helmet_pasgt", 2, 3),
			offer("helmet_halo_visor", 2, 2),
			offer("helmet_varrow_mt", 2, 3),
			offer("helmet_eldmark_lw", 2, 3),
			offer("helmet_kordava_k28", 2, 3),
			offer("helmet_ashby_cs", 2, 2),
			offer("helmet_kordava_k47", 2, 2),
			offer("armor_flak9", 2, 2),
			offer("armor_gatekeeper", 2, 2),
			offer("rig_recce", 2, 3),
			offer("rig_tactical", 2, 3),
			offer("rig_split6", 2, 3),
			offer("carrier_patrolman", 2, 2),
			offer("carrier_lpv2", 2, 2),
			offer("carrier_drift3", 2, 2),
			offer("face_balaclava_tn", 2, 4),
			offer("face_shemagh_od", 2, 4),
			offer("face_halfmask", 2, 3),
			offer("face_balaclava_slot", 2, 4),
			offer("face_gaiter_cy", 2, 4),
			offer("eyes_shade2", 2, 3),
			offer("eyes_gale", 2, 3),
			-- 2026-12-21 art batch.
			offer("eyes_ostrin_diffract", 2, 3),
			offer("eyes_ostrin_jshield", 2, 3),
			offer("eyes_lumivane_crossline", 2, 3),
			offer("eyes_lumivane_gk50", 2, 2),
			offer("eyes_ostrin_lowline", 2, 2),
			offer("headset_quillmere_c3", 2, 2),
			offer("rig_hollowmere_micro", 2, 3),
			offer("rig_strake_ak5", 2, 3),
			offer("carrier_hollowmere_slick", 2, 2),
			offer("armor_grimwald_ot2", 2, 2),
			offer("hp_light_k1", 2, 3),
			offer("hp_light_duo", 2, 3),
			offer("hp_cover_caiman", 2, 2),
			offer("hp_strake_g24", 2, 2),
			offer("face_grimwald_gp5", 2, 3),
			offer("pack_grimwald_trizip", 2, 2),
			offer("headset_hush3", 2, 2),
			offer("melee_cane", 2, 2),
			-- Level 2 colourways and mid-size packs.
			offer("helmet_pasgt_od", 2, 3),
			offer("armor_flak9_wl", 2, 2),
			offer("armor_gatekeeper_bk", 2, 2),
			offer("rig_recce_bk", 2, 3),
			offer("rig_split6_cy", 2, 3),
			offer("carrier_lpv2_bk", 2, 2),
			offer("carrier_drift3_cy", 2, 2),
			offer("pack_patrol", 2, 2),
			offer("pack_medic", 2, 2),
			-- Level 2 modular gear: shrouds, rail lights, goggles, ear pro.
			offer("hp_shroud_bk", 2, 3),
			offer("hp_shroud_tn", 2, 3),
			offer("hp_light_rail_tn", 2, 3),
			offer("hp_goggles_clear", 2, 3),
			offer("hp_earpro_od", 2, 2),
			-- Level 3: class 4, the modern class 3 high-cuts and the big rigs.
			offer("helmet_hc4_shield", 3, 2),
			offer("helmet_visor", 3, 1),
			offer("helmet_ballistic", 3, 2),
			offer("helmet_hc1", 3, 2),
			offer("helmet_arc3", 3, 2),
			offer("helmet_bulwark", 3, 2),
			offer("helmet_sphere", 3, 1),
			offer("helmet_varrow_hc", 3, 2),
			offer("helmet_eldmark_ridgeback", 3, 2),
			offer("helmet_wrenfold_caiman", 3, 2),
			offer("helmet_calder_railback", 3, 2),
			offer("helmet_clearholt_warden", 3, 2),
			offer("helmet_varrow_sf", 3, 1),
			offer("helmet_varrow_hc_carbon", 3, 1),
			offer("armor_featherline", 3, 2),
			offer("armor_slab", 3, 2),
			offer("armor_pi4", 3, 2),
			offer("vest_plate", 3, 2),
			offer("rig_haul4", 3, 2),
			offer("rig_brigand", 3, 2),
			offer("rig_packmule", 3, 2),
			offer("carrier_lowline4", 3, 1),
			offer("carrier_rook", 3, 1),
			offer("carrier_phalanx", 3, 1),
			offer("face_visage", 3, 2),
			offer("eyes_amberline", 3, 2),
			offer("eyes_dustguard", 3, 2),
			offer("headset_relay", 3, 2),
			offer("headset_sentinel", 3, 1),
			-- 2026-12-21 art batch.
			offer("headset_tolvane_bastion", 3, 1),
			offer("headset_strake_g1_mic", 3, 2),
			offer("headset_quillmere_c4", 3, 2),
			offer("headset_quillmere_c5", 3, 1),
			offer("rig_hollowmere_mk3", 3, 2),
			offer("carrier_strake_ranger", 3, 2),
			offer("carrier_strake_lv", 3, 1),
			offer("hp_light_surge", 3, 2),
			offer("hp_nvg_m14", 3, 1),
			offer("hp_mandible", 3, 2),
			offer("hp_faceshield_clear", 3, 1),
			offer("face_strake_m50", 3, 2),
			offer("headset_strake_freeman", 3, 1),
			offer("rig_grimwald_harrier", 3, 2),
			offer("carrier_strake_op6", 3, 1),
			offer("pack_strake_longgun", 3, 1),
			-- Level 3 colourways and the assault pack.
			offer("armor_pi4_bk", 3, 2),
			offer("armor_featherline_bk", 3, 2),
			offer("rig_haul4_bk", 3, 2),
			offer("carrier_rook_cy", 3, 1),
			offer("carrier_phalanx_bk", 3, 1),
			offer("pack_assault", 3, 2),
			offer("pack_assault_bk", 3, 1),
			-- Level 3 modular gear: light, mono NVG, comms ear pro.
			offer("hp_light_search_bk", 3, 2),
			offer("hp_nvg_mono_od", 3, 1),
			offer("hp_earpro_comms_bk", 3, 1),
			-- Level 4: class 5, one per restock.
			offer("helmet_ridge6", 4, 1),
			offer("helmet_ridge6_mandible", 4, 1),
			offer("helmet_kordava_lynx", 4, 1),
			offer("armor_kiln", 4, 1),
			offer("armor_pi5s", 4, 1),
			offer("vest_heavy", 4, 1),
			offer("carrier_trench5", 4, 1),
			offer("carrier_breacher", 4, 1),
			offer("helmet_ridge6_bk", 4, 1),
			offer("carrier_breacher_cy", 4, 1),
			offer("carrier_trench5_rg", 4, 1),
			offer("pack_ruck", 4, 1),
			offer("face_fm3", 4, 1),
			offer("headset_ridgeline", 4, 1),
			-- Level 4 modular gear: dual and quad tubes, one per restock.
			offer("hp_nvg_dual_bk", 4, 1),
			offer("hp_nvg_quad_bk", 4, 1),
			-- 2026-12-21 art batch.
			offer("carrier_grimwald_jump", 4, 1),
			offer("carrier_hollowmere_lasercut", 4, 1),
			offer("carrier_grimwald_assaulter", 4, 1),
			offer("armor_grimwald_iv", 4, 1),
			offer("armor_grimwald_k45", 4, 1),
			offer("hp_nvg_b7", 4, 1),
			offer("hp_nvg_d31", 4, 1),
			offer("hp_quad18_nvg", 4, 1),
			offer("hp_lynx_visor", 4, 1),
			offer("hp_thermal_mono", 4, 1),
			offer("melee_breach2", 4, 1),
		},
	},
	doc_ilse = {
		id = "doc_ilse",
		name = "Doc Ilse",
		blurb = "Medicine, field surgery, food and water.",
		markup = 1.2,
		buys = { "Medical", "Food", "Drink" },
		sellFactor = 0.55,
		offers = {
			-- Level 1: dressings, basic kits and plain food.
			offer("bandage", 1),
			offer("tourniquet", 1),
			offer("splint", 1, 6),
			offer("painkillers", 1, 6),
			offer("medkit_pocket", 1, 5),
			offer("water_bottle", 1),
			offer("crackers", 1),
			offer("ration_can", 1, 8),
			offer("chocolate_bar", 1, 8),
			-- Level 2: better dressings and the car kit.
			offer("pack_medic_bk", 2, 2), -- the black medic bag, hers alone
			offer("bandage_elastic", 2, 8),
			offer("tourniquet_ratchet", 2, 5),
			offer("medkit_car", 2, 4),
			offer("painkiller_calmex", 2, 4),
			offer("energy_bar", 2, 8),
			offer("juice_carton", 2, 6),
			offer("coffee_can", 2, 6),
			-- Level 3: field kits and clotting gauze.
			offer("medkit_field", 3, 3),
			offer("gauze_clotweave", 3, 4),
			offer("splint_alu", 3, 3),
			offer("painkiller_numbra", 3, 3),
			offer("surgery_suture", 3, 2),
			offer("stew_can", 3, 5),
			offer("energy_voltra", 3, 5),
			-- Level 4: full surgery and the big trauma kit.
			offer("surgery_kit", 4, 1),
			offer("medkit_ward", 4, 1),
			offer("ration_frp2", 4, 3),
		},
	},
	tinker = {
		id = "tinker",
		name = "Tinker",
		blurb = "Weapon parts, sights, tools and spares.",
		markup = 1.2,
		buys = { "Mod", "Barter" },
		sellFactor = 0.55,
		offers = {
			-- Level 1: simple parts, irons, utility rigs and hand tools.
			offer("rig_bandolier", 1),
			offer("rig_strap_cy", 1),
			offer("fh_cage", 1, 4),
			offer("grip_vert_post", 1, 4),
			offer("mount_offset_45", 1, 4),
			offer("mount_riser_q", 1, 4),
			offer("irons_sentry_flip", 1, 4),
			offer("pg_sentry_ergo", 1, 3),
			offer("pad_slim", 1, 3),
			offer("optic_rd_pip", 1, 3),
			offer("tac_light", 1, 3),
			offer("duct_tape", 1, 6),
			offer("cable_ties", 1, 6),
			offer("pliers", 1, 4),
			offer("melee_fold9", 1, 3),
			-- Level 2: better optics, grips and furniture.
			offer("rig_beltline", 2),
			offer("optic_holo_box", 2, 3),
			offer("optic_dot_micro", 2, 3),
			offer("grip_angle_fin", 2, 3),
			offer("stock_light_wire", 2, 2),
			offer("comp_556", 2, 2),
			offer("tac_laser", 2, 2),
			offer("rail_ext_long", 2, 2),
			offer("hg_sentry_long", 2, 2),
			offer("ch_sentry_ext", 2, 3),
			offer("barrel_p9_thread", 2, 2),
			offer("wrench_adjust", 2, 3),
			offer("melee_splitter", 2, 2),
			-- Level 3: magnified optics, suppressors and long barrels.
			offer("optic_2x_prism", 3, 2),
			offer("optic_4x_tube", 3, 2),
			offer("supp_9_45", 3, 1),
			offer("supp_556", 3, 1),
			offer("stock_heavy_brace", 3, 2),
			offer("barrel_sentry_18", 3, 1),
			offer("gas_tune_adj", 3, 2),
			offer("multitool", 3, 2),
			offer("soldering_iron", 3, 2),
			-- Level 4: long-range glass and the big suppressor.
			offer("optic_8x_long", 4, 1),
			offer("supp_308", 4, 1),
			offer("barrel_heavy_20", 4, 1),
			-- Batch 3 attachments.
			offer("pg_ar_battle", 1, 3),
			offer("grip_fold", 1, 3),
			offer("sw_pressure", 1, 4),
			offer("fh_556_prong", 1, 3),
			offer("ch_ar_wing", 2, 3),
			offer("pg_ar_low", 2, 3),
			offer("rail_seg_9", 2, 3),
			offer("grip_squad", 2, 3),
			offer("grip_ledge", 2, 3),
			offer("tac_light_long", 2, 2),
			offer("optic_holo_beacon", 3, 2),
			offer("magnifier_3x", 3, 2),
			offer("brake_556_qd", 3, 2),
			offer("tac_ir_pointer", 3, 1),
			offer("hg_vk_chassis", 3, 1),
			offer("ch_kx_ambi", 3, 2),
			offer("optic_prism_quad", 4, 1),
			offer("supp_300", 4, 1),
			offer("supp_46", 4, 1),
			offer("tac_ir_box", 4, 1),
		},
	},
	-- Mostly a buyer: takes anything, pays best for barter goods,
	-- valuables and keys. Sells keys and a few trade goods.
	broker = {
		id = "broker",
		name = "Broker",
		blurb = "Buys anything. Keys, trade goods and valuables.",
		markup = 1.3,
		buys = nil,
		sellFactor = 0.45,
		favored = { "Barter", "Valuable", "Key" },
		favoredFactor = 0.65,
		offers = {
			offer("key_apartment_3b", 1, 1),
			offer("key_sawmill_shed", 1, 1),
			offer("bolts_box", 1, 4),
			offer("spark_plugs", 1, 4),
			-- Surplus camo kit (colourways no one else stocks).
			offer("helmet_beanie_cy", 1, 2),
			offer("daypack_vd", 1, 1),
			offer("rig_fieldman_od", 1, 2),
			offer("key_garage_locker", 2, 1),
			offer("key_yard_office", 2, 1),
			offer("copper_wire", 2, 3),
			offer("fuse_ceramic", 2, 4),
			offer("armor_flak9_mg", 2, 1),
			offer("carrier_lpv2_vd", 2, 1),
			offer("key_pharmacy_back", 3, 1),
			offer("key_town_archive", 3, 1),
			offer("key_dock_cage", 3, 1),
			offer("armor_pi4_mg", 3, 1),
			offer("pack_ruck_od", 3, 1),
			offer("key_depot_desk", 3, 1),
			offer("key_freight_gate", 4, 1),
			offer("key_factory_lab", 4, 1),
		},
	},
}

local TraderStock = {}

TraderStock.IDS = table.freeze({ "quartermaster", "doc_ilse", "tinker", "broker" } :: { TraderId })
TraderStock.MAX_LEVEL = 4

function TraderStock.get(id: TraderId): Trader
	local t = traders[id]
	assert(t ~= nil, `unknown trader {id}`)
	return t
end

-- The offer for `itemId` at trader `id`, or nil.
function TraderStock.find(id: TraderId, itemId: string): Offer?
	for _, o in TraderStock.get(id).offers do
		if o.id == itemId then
			return o
		end
	end
	return nil
end

-- Price in Marks of one `offer` at trader `id` (one unit; ammo is priced per round).
function TraderStock.price(id: TraderId, o: Offer): number
	local def = Items.getOrError(o.id)
	return math.floor(def.basePrice * TraderStock.get(id).markup + 0.5)
end

-- Offers a player with reputation `level` at trader `id` can buy.
function TraderStock.offersAt(id: TraderId, level: number): { Offer }
	local list: { Offer } = {}
	for _, o in TraderStock.get(id).offers do
		if o.level <= level then
			table.insert(list, o)
		end
	end
	return list
end

-- Every item id any trader sells (tests and tools).
function TraderStock.allItemIds(): { string }
	local ids: { string } = {}
	for _, t in traders do
		for _, o in t.offers do
			table.insert(ids, o.id)
		end
	end
	return ids
end

for _, t in traders do
	for _, o in t.offers do
		table.freeze(o)
	end
	table.freeze(t.offers)
	if t.buys then
		table.freeze(t.buys)
	end
	if t.favored then
		table.freeze(t.favored)
	end
	table.freeze(t)
end

return table.freeze(TraderStock)
