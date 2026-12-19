--!strict
-- Weighted loot tables. Pure module; the random source is passed in so the
-- server owns all rolls and tests can be deterministic.

export type Entry = { id: string, weight: number, min: number?, max: number? }
export type Table = { rolls: { min: number, max: number }, entries: { Entry } }

local tables: { [string]: Table } = {
	-- Loose items on shelves and floors.
	loose = {
		rolls = { min = 1, max = 1 },
		entries = {
			{ id = "bandage", weight = 10 },
			{ id = "energy_bar", weight = 8 },
			{ id = "water_bottle", weight = 6 },
			{ id = "pliers", weight = 8 },
			{ id = "copper_wire", weight = 6 },
			{ id = "ammo_9mm_fmj", weight = 6, min = 8, max = 20 },
			{ id = "ammo_9mm_hp", weight = 3, min = 6, max = 15 },
			{ id = "ammo_556_fmj", weight = 4, min = 10, max = 30 },
			{ id = "ammo_556_sp", weight = 3, min = 8, max = 20 },
			{ id = "mag_p9_15", weight = 3 },
			{ id = "mag_ar_20", weight = 2 },
			{ id = "ammo_45_fmj", weight = 3, min = 8, max = 20 },
			{ id = "ammo_308_fmj", weight = 1, min = 4, max = 10 },
			{ id = "mag_k45_25", weight = 1 },
			{ id = "tac_light", weight = 1 },
			-- Batch 2 items.
			{ id = "crackers", weight = 6 },
			{ id = "chocolate_bar", weight = 6 },
			{ id = "coffee_can", weight = 4 },
			{ id = "energy_voltra", weight = 3 },
			{ id = "sprats_tin", weight = 4 },
			{ id = "bandage_elastic", weight = 4 },
			{ id = "painkiller_calmex", weight = 3 },
			{ id = "medkit_pocket", weight = 2 },
			{ id = "duct_tape", weight = 5 },
			{ id = "bolts_box", weight = 5 },
			{ id = "cable_ties", weight = 5 },
			{ id = "fuse_ceramic", weight = 5 },
			{ id = "spark_plugs", weight = 4 },
			{ id = "capacitors", weight = 3 },
			{ id = "tobacco_tin", weight = 4 },
			{ id = "brass_lighter", weight = 3 },
			{ id = "silver_coin", weight = 2 },
			-- Gear: bump caps, a light vest and small rigs left lying around (civilian).
			{ id = "helmet_fieldcap", weight = 2 },
			{ id = "helmet_ventline", weight = 1 },
			{ id = "helmet_halo_visor", weight = 1 },
			{ id = "armor_undercover", weight = 1 },
			{ id = "rig_bandolier", weight = 2 },
			{ id = "rig_beltline", weight = 1 },
			{ id = "rig_minnow", weight = 1 },
		},
	},
	-- Generic wooden supply crate.
	crate = {
		rolls = { min = 2, max = 4 },
		entries = {
			{ id = "bandage", weight = 8 },
			{ id = "ration_can", weight = 6 },
			{ id = "water_bottle", weight = 6 },
			{ id = "copper_wire", weight = 6 },
			{ id = "relay_board", weight = 3 },
			{ id = "fuel_canister", weight = 3 },
			{ id = "car_battery", weight = 2 },
			{ id = "ammo_9mm_fmj", weight = 6, min = 15, max = 40 },
			{ id = "ammo_556_fmj", weight = 6, min = 20, max = 60 },
			{ id = "ammo_9mm_hp", weight = 3, min = 10, max = 30 },
			{ id = "ammo_9mm_ap", weight = 1, min = 5, max = 15 },
			{ id = "ammo_556_sp", weight = 3, min = 15, max = 40 },
			{ id = "ammo_556_ap", weight = 1, min = 5, max = 20 },
			{ id = "mag_p9_15", weight = 3 },
			{ id = "mag_p9_21", weight = 1 },
			{ id = "mag_ar_20", weight = 2 },
			{ id = "mag_ar_30", weight = 2 },
			{ id = "p9_warden", weight = 1 },
			{ id = "key_yard_office", weight = 1 },
			{ id = "key_apartment_3b", weight = 1 },
			{ id = "ammo_45_fmj", weight = 4, min = 15, max = 40 },
			{ id = "ammo_45_hp", weight = 3, min = 10, max = 30 },
			{ id = "ammo_45_ap", weight = 1, min = 5, max = 15 },
			{ id = "ammo_308_sp", weight = 2, min = 5, max = 20 },
			{ id = "ammo_308_fmj", weight = 2, min = 5, max = 20 },
			{ id = "mag_k45_25", weight = 2 },
			{ id = "mag_sr308_10", weight = 1 },
			{ id = "k45_bramble", weight = 1 },
			{ id = "optic_rd_pip", weight = 2 },
			{ id = "optic_holo_box", weight = 1 },
			{ id = "comp_556", weight = 1 },
			{ id = "fh_cage", weight = 2 },
			{ id = "grip_vert_post", weight = 2 },
			{ id = "grip_angle_fin", weight = 1 },
			{ id = "stock_light_wire", weight = 1 },
			{ id = "rail_ext_long", weight = 1 },
			{ id = "tac_light", weight = 2 },
			{ id = "tac_laser", weight = 1 },
			-- Weapon parts: factory parts are common, aftermarket ones rarer.
			{ id = "pg_sentry_std", weight = 2 },
			{ id = "ch_sentry_std", weight = 2 },
			{ id = "gas_sentry_low", weight = 2 },
			{ id = "gas_sentry_post", weight = 2 },
			{ id = "stock_sentry_std", weight = 1 },
			{ id = "hg_sentry_std", weight = 1 },
			{ id = "hg_sentry_short", weight = 1 },
			{ id = "barrel_sentry_14", weight = 1 },
			{ id = "barrel_p9_thread", weight = 1 },
			{ id = "barrel_p9_std", weight = 1 },
			{ id = "pad_slim", weight = 1 },
			{ id = "pad_thick_gel", weight = 1 },
			{ id = "pg_sentry_ergo", weight = 1 },
			{ id = "pg_sentry_vert", weight = 1 },
			{ id = "mount_riser_q", weight = 1 },
			{ id = "adapter_wide_556", weight = 1 },
			{ id = "irons_sentry_flip", weight = 1 },
			{ id = "irons_p9", weight = 1 },
			{ id = "irons_m12_bead", weight = 1 },
			-- Batch 2 items.
			{ id = "stew_can", weight = 4 },
			{ id = "ration_frp2", weight = 2 },
			{ id = "juice_carton", weight = 4 },
			{ id = "medkit_car", weight = 2 },
			{ id = "tourniquet_ratchet", weight = 2 },
			{ id = "splint_alu", weight = 1 },
			{ id = "wrench_adjust", weight = 3 },
			{ id = "spark_plugs", weight = 3 },
			{ id = "duct_tape", weight = 3 },
			{ id = "bolts_box", weight = 4 },
			{ id = "multitool", weight = 1 },
			{ id = "electric_motor", weight = 1 },
			{ id = "pressure_gauge", weight = 2 },
			{ id = "circuit_board", weight = 2 },
			{ id = "soldering_iron", weight = 2 },
			{ id = "key_garage_locker", weight = 1 },
			{ id = "key_sawmill_shed", weight = 1 },
			{ id = "key_pharmacy_back", weight = 1 },
			-- Gear: work helmets, soft vests, plain rigs and the odd light carrier (class 1-3).
			{ id = "helmet_fieldcap", weight = 2 },
			{ id = "helmet_ventline", weight = 1 },
			{ id = "helmet_steelpot", weight = 1 },
			{ id = "helmet_picket", weight = 1 },
			{ id = "vest_soft", weight = 1 },
			{ id = "armor_beat2", weight = 1 },
			{ id = "armor_featherline", weight = 1 },
			{ id = "rig_strap", weight = 2 },
			{ id = "rig_fieldman", weight = 1 },
			{ id = "rig_minnow", weight = 1 },
			{ id = "rig_recce", weight = 1 },
			{ id = "rig_tactical", weight = 1 },
			{ id = "rig_split6", weight = 1 },
			{ id = "carrier_patrolman", weight = 1 },
		},
	},
	-- Factory lab benches: rare, valuable.
	lab = {
		rolls = { min = 1, max = 3 },
		entries = {
			{ id = "lab_flask", weight = 5 },
			{ id = "relay_board", weight = 5 },
			{ id = "key_freight_gate", weight = 1 },
			{ id = "ammo_556_ap", weight = 2, min = 10, max = 30 },
			{ id = "mag_ar_30", weight = 1 },
			{ id = "ar556_sentry", weight = 1 },
			{ id = "key_factory_lab", weight = 1 },
			{ id = "ammo_308_ap", weight = 1, min = 5, max = 15 },
			{ id = "ammo_338_fmj", weight = 1, min = 3, max = 10 },
			{ id = "mag_sr308_20", weight = 1 },
			{ id = "mag_b338_5", weight = 1 },
			{ id = "optic_2x_prism", weight = 2 },
			{ id = "optic_4x_tube", weight = 1 },
			{ id = "optic_8x_long", weight = 1 },
			{ id = "supp_9_45", weight = 1 },
			{ id = "supp_556", weight = 1 },
			{ id = "stock_heavy_brace", weight = 1 },
			{ id = "sr308_longrun", weight = 1 },
			{ id = "barrel_sentry_18", weight = 1 },
			{ id = "barrel_sentry_10", weight = 1 },
			{ id = "barrel_heavy_20", weight = 1 },
			{ id = "barrel_heavy_13", weight = 1 },
			{ id = "hg_sentry_long", weight = 1 },
			{ id = "hg_heavy_long", weight = 1 },
			{ id = "gas_tune_adj", weight = 1 },
			{ id = "ch_sentry_ext", weight = 1 },
			{ id = "optic_dot_micro", weight = 1 },
			{ id = "mount_offset_45", weight = 1 },
			-- Batch 2 items.
			{ id = "data_drive", weight = 2 },
			{ id = "gas_analyser", weight = 2 },
			{ id = "circuit_board", weight = 3 },
			{ id = "capacitors", weight = 3 },
			{ id = "painkiller_numbra", weight = 1 },
			{ id = "gauze_clotweave", weight = 1 },
			{ id = "surgery_suture", weight = 1 },
			{ id = "key_dock_cage", weight = 1 },
			-- Gear: mid-tier security kit (class 3-4), rare.
			{ id = "helmet_hc1", weight = 1 },
			{ id = "helmet_tidewater", weight = 1 },
			{ id = "helmet_arc3", weight = 1 },
			{ id = "armor_flak9", weight = 1 },
			{ id = "armor_gatekeeper", weight = 1 },
			{ id = "armor_slab", weight = 1 },
			{ id = "rig_brigand", weight = 1 },
			{ id = "rig_packmule", weight = 1 },
			{ id = "carrier_lpv2", weight = 1 },
			{ id = "carrier_lowline4", weight = 1 },
		},
	},
	-- Extra items an AI carries in its pockets (rolled into its body on death).
	drifter_pockets = {
		rolls = { min = 0, max = 2 },
		entries = {
			{ id = "marks", weight = 8, min = 300, max = 4_000 },
			{ id = "energy_bar", weight = 6 },
			{ id = "bandage", weight = 6 },
			{ id = "pliers", weight = 4 },
			{ id = "copper_wire", weight = 3 },
			{ id = "ammo_9mm_fmj", weight = 4, min = 5, max = 15 },
			{ id = "ammo_12_buck", weight = 3, min = 4, max = 10 },
			{ id = "painkillers", weight = 2 },
			-- Batch 2 items.
			{ id = "silver_coin", weight = 2 },
			{ id = "tobacco_tin", weight = 2 },
			{ id = "brass_lighter", weight = 2 },
			{ id = "crackers", weight = 3 },
			{ id = "chocolate_bar", weight = 3 },
			{ id = "bandage_elastic", weight = 2 },
			{ id = "key_town_archive", weight = 1 },
		},
	},
	-- Better-equipped AI: a bag's worth of salvage.
	drifter_pack = {
		rolls = { min = 1, max = 3 },
		entries = {
			{ id = "marks", weight = 6, min = 1_000, max = 9_000 },
			{ id = "ration_can", weight = 5 },
			{ id = "water_bottle", weight = 5 },
			{ id = "copper_wire", weight = 5 },
			{ id = "relay_board", weight = 2 },
			{ id = "tourniquet", weight = 3 },
			{ id = "splint", weight = 2 },
			{ id = "ammo_556_fmj", weight = 4, min = 15, max = 40 },
			{ id = "ammo_12_slug", weight = 2, min = 4, max = 10 },
			{ id = "mag_ar_30", weight = 2 },
			{ id = "medkit_field", weight = 1 },
			{ id = "ammo_45_fmj", weight = 3, min = 10, max = 30 },
			{ id = "ammo_308_fmj", weight = 2, min = 5, max = 20 },
			{ id = "mag_k45_25", weight = 1 },
			{ id = "mag_sr308_10", weight = 1 },
			{ id = "optic_rd_pip", weight = 1 },
			{ id = "grip_vert_post", weight = 1 },
			{ id = "hg_sentry_std", weight = 1 },
			{ id = "pg_sentry_std", weight = 1 },
			{ id = "stock_k45_fold", weight = 1 },
			{ id = "stock_m12_std", weight = 1 },
			{ id = "barrel_heavy_16", weight = 1 },
			-- Batch 2 items.
			{ id = "stew_can", weight = 3 },
			{ id = "energy_voltra", weight = 3 },
			{ id = "medkit_pocket", weight = 2 },
			{ id = "medkit_car", weight = 1 },
			{ id = "gold_chain", weight = 1 },
			{ id = "old_watch", weight = 1 },
			{ id = "multitool", weight = 1 },
			{ id = "spark_plugs", weight = 2 },
			{ id = "key_dock_cage", weight = 1 },
			{ id = "key_depot_desk", weight = 1 },
			-- Gear: spare kit stuffed in the bag (class 2-3, plain rigs).
			{ id = "helmet_picket", weight = 1 },
			{ id = "helmet_hc1", weight = 1 },
			{ id = "armor_beat2", weight = 1 },
			{ id = "rig_recce", weight = 1 },
			{ id = "rig_haul4", weight = 1 },
			{ id = "carrier_patrolman", weight = 1 },
			{ id = "carrier_drift3", weight = 1 },
		},
	},
	-- The Foreman's own stash: rare and valuable.
	boss_loot = {
		rolls = { min = 2, max = 4 },
		entries = {
			{ id = "marks", weight = 5, min = 8_000, max = 30_000 },
			{ id = "lab_flask", weight = 4 },
			{ id = "relay_board", weight = 4 },
			{ id = "key_freight_gate", weight = 3 },
			{ id = "surgery_kit", weight = 2 },
			{ id = "ammo_556_ap", weight = 3, min = 20, max = 40 },
			{ id = "ammo_12_slug", weight = 3, min = 10, max = 20 },
			{ id = "car_battery", weight = 1 },
			{ id = "ammo_338_ap", weight = 1, min = 5, max = 15 },
			{ id = "ammo_308_ap", weight = 2, min = 10, max = 20 },
			{ id = "mag_sr308_20", weight = 1 },
			{ id = "optic_4x_tube", weight = 2 },
			{ id = "optic_8x_long", weight = 1 },
			{ id = "supp_308", weight = 1 },
			{ id = "b338_ridge", weight = 1 },
			{ id = "barrel_heavy_20", weight = 1 },
			{ id = "stock_longrun_prec", weight = 1 },
			{ id = "hg_heavy_std", weight = 1 },
			{ id = "gas_heavy_low", weight = 1 },
			{ id = "brake_ridge", weight = 1 },
			{ id = "optic_ridge_6x", weight = 1 },
			-- Batch 2 items.
			{ id = "grey_star_medal", weight = 2 },
			{ id = "gold_chain", weight = 2 },
			{ id = "data_drive", weight = 2 },
			{ id = "medkit_ward", weight = 1 },
			{ id = "painkiller_numbra", weight = 2 },
			{ id = "key_town_archive", weight = 1 },
			{ id = "key_depot_desk", weight = 1 },
			-- Gear: the Yard's armoury (class 4-6); the only place top-class kit drops.
			{ id = "helmet_hc4_shield", weight = 1 },
			{ id = "helmet_bulwark", weight = 1 },
			{ id = "helmet_ridge6", weight = 1 },
			{ id = "helmet_ridge6_mandible", weight = 1 },
			{ id = "helmet_anvil", weight = 1 },
			{ id = "armor_pi4", weight = 1 },
			{ id = "armor_kiln", weight = 1 },
			{ id = "armor_pi5s", weight = 1 },
			{ id = "armor_rampart", weight = 1 },
			{ id = "armor_citadel", weight = 1 },
			{ id = "carrier_rook", weight = 1 },
			{ id = "carrier_phalanx", weight = 1 },
			{ id = "carrier_trench5", weight = 1 },
			{ id = "carrier_breacher", weight = 1 },
			{ id = "carrier_hold6", weight = 1 },
		},
	},
	-- Pharmacy back room cabinet: medical supplies.
	med_cabinet = {
		rolls = { min = 1, max = 3 },
		entries = {
			{ id = "bandage", weight = 6 },
			{ id = "bandage_elastic", weight = 6 },
			{ id = "gauze_clotweave", weight = 4 },
			{ id = "tourniquet", weight = 4 },
			{ id = "tourniquet_ratchet", weight = 3 },
			{ id = "splint", weight = 4 },
			{ id = "splint_alu", weight = 2 },
			{ id = "painkillers", weight = 4 },
			{ id = "painkiller_calmex", weight = 4 },
			{ id = "painkiller_numbra", weight = 2 },
			{ id = "medkit_pocket", weight = 4 },
			{ id = "medkit_car", weight = 3 },
			{ id = "medkit_field", weight = 2 },
			{ id = "medkit_ward", weight = 1 },
			{ id = "surgery_suture", weight = 1 },
			{ id = "surgery_kit", weight = 1 },
		},
	},
	-- Tool lockers and sheds: hardware and spare parts.
	tool_cabinet = {
		rolls = { min = 2, max = 4 },
		entries = {
			{ id = "pliers", weight = 5 },
			{ id = "wrench_adjust", weight = 5 },
			{ id = "duct_tape", weight = 6 },
			{ id = "bolts_box", weight = 6 },
			{ id = "cable_ties", weight = 5 },
			{ id = "spark_plugs", weight = 5 },
			{ id = "fuse_ceramic", weight = 4 },
			{ id = "multitool", weight = 2 },
			{ id = "pressure_gauge", weight = 3 },
			{ id = "soldering_iron", weight = 3 },
			{ id = "copper_wire", weight = 4 },
			{ id = "electric_motor", weight = 1 },
			{ id = "gas_analyser", weight = 1 },
			{ id = "fuel_canister", weight = 1 },
			{ id = "car_battery", weight = 1 },
			{ id = "key_garage_locker", weight = 1 },
			{ id = "key_sawmill_shed", weight = 1 },
		},
	},
	-- Desks, archives and safes: cash, valuables and keys.
	office_safe = {
		rolls = { min = 1, max = 3 },
		entries = {
			{ id = "marks", weight = 6, min = 2_000, max = 15_000 },
			{ id = "gold_chain", weight = 3 },
			{ id = "old_watch", weight = 3 },
			{ id = "silver_coin", weight = 4, min = 1, max = 3 },
			{ id = "grey_star_medal", weight = 1 },
			{ id = "data_drive", weight = 2 },
			{ id = "pocket_compass", weight = 2 },
			{ id = "brass_lighter", weight = 3 },
			{ id = "tobacco_tin", weight = 3 },
			{ id = "circuit_board", weight = 2 },
			{ id = "key_pharmacy_back", weight = 1 },
			{ id = "key_town_archive", weight = 1 },
			{ id = "key_dock_cage", weight = 1 },
			{ id = "key_freight_gate", weight = 1 },
		},
	},
}

local LootTables = {}

export type Roll = { id: string, stack: number }

function LootTables.has(name: string): boolean
	return tables[name] ~= nil
end

-- `random` must be a Random-like object with :NextInteger(min, max).
function LootTables.roll(name: string, random: { NextInteger: (any, number, number) -> number }): { Roll }
	local t = tables[name]
	assert(t ~= nil, `unknown loot table {name}`)
	local total = 0
	for _, e in t.entries do
		total += e.weight
	end
	local results: { Roll } = {}
	for _ = 1, random:NextInteger(t.rolls.min, t.rolls.max) do
		local pick = random:NextInteger(1, total)
		for _, e in t.entries do
			pick -= e.weight
			if pick <= 0 then
				local stack = random:NextInteger(e.min or 1, e.max or 1)
				table.insert(results, { id = e.id, stack = stack })
				break
			end
		end
	end
	return results
end

function LootTables.allItemIds(): { string }
	local ids = {}
	for _, t in tables do
		for _, e in t.entries do
			table.insert(ids, e.id)
		end
	end
	return ids
end

return table.freeze(LootTables)
