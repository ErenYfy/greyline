--!strict
-- Gear for AI: Drifters by tier (rookie, regular, veteran), The Foreman and
-- his Yard Crew. Pure module: it only picks item specs; the server turns a
-- spec into item instances. Randomness is injected (`rng() -> [0, 1)`).
--
-- Magazine `fill` is a fraction of capacity (0-1) loaded with `ammo`.
-- `spares` extra magazines of the same kind go into the rig (else pockets).
-- Weapons with a fixed internal magazine (the M12 tube) get no spares: carry
-- loose shells in `pockets` instead.
-- `mods` are parts to install by slot path on top of the weapon's factory
-- build ("handguard/rail_bottom" = "grip_vert_post"); a path that holds a
-- factory part replaces it. Each must pass WeaponMods.canAttach in path order
-- (shallow first) and the result must stay complete (tests check both).
-- `helmetParts` fit modular helmet parts by shell slot ("NVG" =
-- "hp_nvg_quad_bk"); each must pass GearMods.canInstall in the shell's slot
-- order, so only slots that helmet's structure has (tests check). An NPC whose helmet has ear pro wears no
-- headset (same rule as players).

export type Range = { min: number, max: number }

export type WeaponSpec = {
	weapon: string,
	mag: string,
	ammo: string,
	fill: Range,
	spares: number?,
	mods: { [string]: string }?,
}

export type PocketSpec = { id: string, min: number, max: number, chance: number? }

export type Spec = {
	primary: WeaponSpec?,
	holster: WeaponSpec?,
	helmet: string?,
	-- Leave `armor` empty when `rig` is an armored rig / plate carrier: it fills
	-- the body armor slot too (ArmorSlots; NpcGear skips it anyway, tests check).
	armor: string?,
	rig: string?,
	backpack: string?,
	helmetParts: { [string]: string }?,
	pockets: { PocketSpec },
	extraLootTable: string?,
}

export type Kind = "drifter" | "foreman" | "guard"

-- Worn kit item ids an NPC puts on (any may be nil).
export type Wear = { faceCover: string?, eyewear: string?, headset: string? }

type Variant = { weight: number, spec: Spec }

local function rifle(
	ammo: string,
	mag: string,
	lo: number,
	hi: number,
	spares: number?,
	mods: { [string]: string }?
): WeaponSpec
	return {
		weapon = "ar556_sentry",
		mag = mag,
		ammo = ammo,
		fill = { min = lo, max = hi },
		spares = spares,
		mods = mods,
	}
end

local function pistol(ammo: string, lo: number, hi: number, spares: number?): WeaponSpec
	return {
		weapon = "p9_warden",
		mag = "mag_p9_15",
		ammo = ammo,
		fill = { min = lo, max = hi },
		spares = spares,
	}
end

local function harrow(ammo: string, lo: number, hi: number): WeaponSpec
	return { weapon = "m12_harrow", mag = "mag_m12_tube", ammo = ammo, fill = { min = lo, max = hi } }
end

local function bramble(
	ammo: string,
	lo: number,
	hi: number,
	spares: number?,
	mods: { [string]: string }?
): WeaponSpec
	return {
		weapon = "k45_bramble",
		mag = "mag_k45_25",
		ammo = ammo,
		fill = { min = lo, max = hi },
		spares = spares,
		mods = mods,
	}
end

local function longrun(
	ammo: string,
	mag: string,
	lo: number,
	hi: number,
	spares: number?,
	mods: { [string]: string }?
): WeaponSpec
	return {
		weapon = "sr308_longrun",
		mag = mag,
		ammo = ammo,
		fill = { min = lo, max = hi },
		spares = spares,
		mods = mods,
	}
end

local function ridge(ammo: string, spares: number?, mods: { [string]: string }?): WeaponSpec
	return {
		weapon = "b338_ridge",
		mag = "mag_b338_5",
		ammo = ammo,
		fill = { min = 0.8, max = 1 },
		spares = spares,
		mods = mods,
	}
end

-- Any weapon by id (batch 2 guns use this).
local function gun(
	weapon: string,
	mag: string,
	ammo: string,
	lo: number,
	hi: number,
	spares: number?,
	mods: { [string]: string }?
): WeaponSpec
	return {
		weapon = weapon,
		mag = mag,
		ammo = ammo,
		fill = { min = lo, max = hi },
		spares = spares,
		mods = mods,
	}
end

local variants: { [string]: { Variant } } = {
	["drifter/rookie"] = {
		{
			weight = 5,
			spec = {
				holster = pistol("ammo_9mm_hp", 0.4, 1, 1),
				pockets = {
					{ id = "bandage", min = 1, max = 1, chance = 0.5 },
					{ id = "energy_bar", min = 1, max = 1, chance = 0.3 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 3,
			spec = {
				primary = harrow("ammo_12_buck", 0.5, 1),
				helmet = "helmet_fieldcap",
				rig = "rig_bandolier",
				pockets = {
					{ id = "ammo_12_buck", min = 4, max = 10 },
					{ id = "bandage", min = 1, max = 1, chance = 0.4 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			-- Scavenged civilian colours: tan boonie, tan undercover vest, black daypack.
			weight = 1,
			spec = {
				holster = pistol("ammo_9mm_fmj", 0.4, 1),
				helmet = "helmet_fieldcap_tn",
				armor = "armor_undercover_tn",
				rig = "rig_minnow_cy",
				backpack = "daypack_bk",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 2,
			spec = {
				primary = rifle("ammo_556_sp", "mag_ar_20", 0.3, 0.8, 1),
				helmet = "helmet_beanie",
				armor = "armor_undercover",
				rig = "rig_minnow",
				pockets = { { id = "water_bottle", min = 1, max = 1, chance = 0.4 } },
				extraLootTable = "drifter_pockets",
			},
		},
	},
	["drifter/regular"] = {
		{
			weight = 2,
			spec = {
				primary = gun("vk74_stray", "mag_vk74_30", "ammo_545_fmj", 0.5, 1, 2),
				holster = gun("p9c_ember", "mag_p9_12", "ammo_9mm_fmj", 0.6, 1),
				helmet = "helmet_cap",
				armor = "vest_soft",
				rig = "rig_strap",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 2,
			spec = {
				primary = gun("pp9_sable", "mag_pp9_30", "ammo_9mm_hp", 0.5, 1, 1),
				helmet = "helmet_cap_back",
				rig = "rig_strap",
				pockets = { { id = "ammo_9mm_fmj", min = 10, max = 20, chance = 0.5 } },
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 1,
			spec = {
				primary = gun("vm91_ploughman", "mag_vm91_internal", "ammo_762x54_sp", 0.6, 1),
				pockets = {
					{ id = "ammo_762x54_sp", min = 5, max = 15 },
					{ id = "bandage", min = 1, max = 1, chance = 0.5 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 4,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.5, 1, 2),
				holster = pistol("ammo_9mm_fmj", 0.6, 1),
				helmet = "helmet_cap",
				armor = "vest_soft",
				rig = "rig_strap",
				pockets = {
					{ id = "bandage", min = 1, max = 1 },
					{ id = "ration_can", min = 1, max = 1, chance = 0.3 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 3,
			spec = {
				primary = harrow("ammo_12_buck", 0.7, 1),
				holster = pistol("ammo_9mm_hp", 0.6, 1),
				helmet = "helmet_steelpot",
				armor = "armor_beat2",
				rig = "rig_beltline",
				pockets = {
					{ id = "ammo_12_buck", min = 8, max = 14 },
					{ id = "ammo_12_slug", min = 2, max = 6, chance = 0.5 },
					{ id = "bandage", min = 1, max = 1 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			weight = 2,
			spec = {
				primary = rifle("ammo_556_sp", "mag_ar_20", 0.6, 1, 2),
				helmet = "helmet_picket",
				rig = "rig_recce",
				backpack = "daypack",
				pockets = { { id = "tourniquet", min = 1, max = 1, chance = 0.5 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 2,
			spec = {
				primary = bramble("ammo_45_fmj", 0.5, 1, 1),
				holster = pistol("ammo_9mm_hp", 0.5, 1),
				helmet = "helmet_ventline",
				armor = "vest_soft",
				rig = "rig_fieldman",
				pockets = {
					{ id = "bandage", min = 1, max = 1 },
					{ id = "ammo_45_hp", min = 5, max = 15, chance = 0.4 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			-- A tougher regular in a light plate carrier (fills the armor slot too).
			weight = 1,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.6, 1, 2),
				holster = pistol("ammo_9mm_fmj", 0.6, 1),
				helmet = "helmet_pasgt",
				rig = "carrier_patrolman",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pockets",
			},
		},
		{
			-- Matching woodland set: K-85, woodland flak vest and rig, woodland ruck.
			weight = 1,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.5, 1, 1),
				helmet = "helmet_pasgt",
				armor = "armor_flak9_wl",
				rig = "rig_fieldman",
				backpack = "pack_ruck_wl",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Matching green pixel set: olive beanie, Mossgrid flak vest, olive rig, patrol pack.
			weight = 1,
			spec = {
				primary = bramble("ammo_45_fmj", 0.5, 1, 1),
				helmet = "helmet_beanie_od",
				armor = "armor_flak9_mg",
				rig = "rig_fieldman_od",
				backpack = "pack_patrol_rg",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pockets",
			},
		},
		{
			-- Grey pixel set: Ashgrid wrap vest, black recce rig, black beanie.
			weight = 1,
			spec = {
				primary = harrow("ammo_12_buck", 0.6, 1),
				helmet = "helmet_beanie",
				armor = "armor_gatekeeper_ag",
				rig = "rig_recce_bk",
				pockets = {
					{ id = "ammo_12_buck", min = 6, max = 12 },
					{ id = "bandage", min = 1, max = 1 },
				},
				extraLootTable = "drifter_pockets",
			},
		},
		{
			-- Batch 3: a VK in 5.56 with the service pistol.
			weight = 1,
			spec = {
				primary = gun("vk556_marten", "mag_vk556_30", "ammo_556_fmj", 0.5, 1, 2),
				holster = gun("bg9_gallant", "mag_bg9_15", "ammo_9mm_fmj", 0.6, 1),
				helmet = "helmet_cap",
				armor = "vest_soft",
				rig = "rig_strap",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pockets",
			},
		},
		{
			-- Batch 3: a stockless PDW, cheap and close.
			weight = 1,
			spec = {
				primary = gun("vp9_ferret", "mag_vp9_20", "ammo_9mm_hp", 0.5, 1, 1),
				helmet = "helmet_cap",
				rig = "rig_strap",
				pockets = { { id = "ammo_9mm_fmj", min = 10, max = 20, chance = 0.5 } },
				extraLootTable = "drifter_pockets",
			},
		},
	},
	["drifter/veteran"] = {
		{
			weight = 2,
			spec = {
				primary = gun("vk47_bastion", "mag_vk47_30", "ammo_762x39_fmj", 0.8, 1, 2, {
					dustcover = "dc_vk_rail",
					["dustcover/rail_top"] = "optic_reflex_rook",
					muzzle = "comp_vk_vane",
					handguard = "hg_vk_quad",
					["handguard/rail_bottom"] = "grip_vert_post",
				}),
				holster = gun("k45p_thorn", "mag_k45p_8", "ammo_45_fmj", 0.8, 1),
				helmet = "helmet_ballistic",
				helmetParts = { Shroud = "hp_shroud_bk", NVG = "hp_nvg_mono_od" },
				armor = "vest_plate",
				rig = "rig_tactical",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 2,
			spec = {
				primary = gun("t9_hornet", "mag_t9_30", "ammo_9mm_ap", 0.8, 1, 2, {
					mount = "mount_claw_hornet",
					["mount/optic"] = "optic_dot_tube",
					muzzle = "supp_9_45",
				}),
				helmet = "helmet_ballistic",
				armor = "vest_plate",
				rig = "rig_tactical",
				pockets = { { id = "tourniquet", min = 1, max = 1, chance = 0.6 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 1,
			spec = {
				primary = gun("vs12_brute", "mag_vs12_8", "ammo_12_buck", 0.8, 1, 1),
				helmet = "helmet_cap",
				armor = "vest_plate",
				rig = "rig_strap",
				pockets = { { id = "ammo_12_buck", min = 6, max = 12 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 1,
			spec = {
				primary = gun("vd54_steppe", "mag_vd54_10", "ammo_762x54_fmj", 0.7, 1, 1, {
					mount = "mount_dovetail_low",
					["mount/optic"] = "optic_4x_sentinel",
				}),
				helmet = "helmet_cap",
				armor = "vest_plate",
				rig = "rig_tactical",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 4,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.8, 1, 3),
				holster = pistol("ammo_9mm_ap", 0.8, 1),
				helmet = "helmet_ballistic",
				armor = "vest_plate",
				rig = "rig_tactical",
				backpack = "daypack",
				pockets = {
					{ id = "bandage", min = 1, max = 1 },
					{ id = "tourniquet", min = 1, max = 1, chance = 0.6 },
				},
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 2,
			spec = {
				primary = rifle("ammo_556_ap", "mag_ar_30", 0.7, 1, 2),
				helmet = "helmet_hc1",
				rig = "carrier_lpv2",
				pockets = {
					{ id = "medkit_field", min = 1, max = 1, chance = 0.5 },
					{ id = "splint", min = 1, max = 1, chance = 0.4 },
				},
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 2,
			spec = {
				primary = harrow("ammo_12_slug", 0.8, 1),
				holster = pistol("ammo_9mm_fmj", 0.8, 1, 1),
				helmet = "helmet_tidewater",
				armor = "armor_featherline",
				rig = "rig_split6",
				pockets = {
					{ id = "ammo_12_slug", min = 6, max = 12 },
					{ id = "ammo_12_buck", min = 4, max = 8 },
				},
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 2,
			spec = {
				primary = bramble("ammo_45_ap", 0.8, 1, 2, { optic = "optic_rd_pip", muzzle = "supp_9_45" }),
				helmet = "helmet_arc3",
				rig = "carrier_drift3",
				pockets = { { id = "tourniquet", min = 1, max = 1, chance = 0.6 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 1,
			spec = {
				primary = longrun("ammo_308_fmj", "mag_sr308_10", 0.7, 1, 2, { optic = "optic_2x_prism" }),
				holster = pistol("ammo_9mm_fmj", 0.8, 1),
				helmet = "helmet_sphere",
				armor = "armor_flak9",
				rig = "rig_haul4",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- The best-kitted drifters: a mid-tier carrier.
			weight = 1,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.8, 1, 3),
				holster = pistol("ammo_9mm_fmj", 0.8, 1),
				helmet = "helmet_bulwark",
				rig = "carrier_rook",
				backpack = "daypack",
				pockets = { { id = "tourniquet", min = 1, max = 1, chance = 0.6 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Matching Veldt camo set: boonie, light carrier and assault pack.
			weight = 2,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.8, 1, 2),
				holster = pistol("ammo_9mm_fmj", 0.8, 1),
				helmet = "helmet_fieldcap_vd",
				rig = "carrier_lpv2_vd",
				backpack = "pack_assault_vd",
				pockets = { { id = "tourniquet", min = 1, max = 1, chance = 0.6 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- All black: black carrier, black patrol pack.
			weight = 1,
			spec = {
				primary = bramble("ammo_45_fmj", 0.8, 1, 2),
				helmet = "helmet_tidewater",
				rig = "carrier_drift3_bk",
				backpack = "pack_patrol",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- A medic in coyote: coyote carrier and the medic bag.
			weight = 1,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 0.7, 1, 1),
				helmet = "helmet_bulwark",
				rig = "carrier_drift3_cy",
				backpack = "pack_medic",
				pockets = {
					{ id = "medkit_field", min = 1, max = 1 },
					{ id = "splint", min = 1, max = 1, chance = 0.5 },
				},
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Batch 3: piston carbine with a magnified holo and a squad grip.
			weight = 1,
			spec = {
				primary = gun("dk556_osprey", "mag_ar_30", "ammo_556_fmj", 0.8, 1, 2, {
					optic = "optic_holo_beacon",
					["optic/magnifier"] = "magnifier_3x",
					["upper/handguard/rail_bottom"] = "grip_squad",
					["upper/handguard/rail_right"] = "tac_light_long",
				}),
				holster = gun("dp45_rampart", "mag_dp45_12", "ammo_45_fmj", 0.8, 1),
				helmet = "helmet_ballistic",
				armor = "vest_plate",
				rig = "rig_tactical",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Batch 3: quiet .300 carbine with subsonic rounds.
			weight = 1,
			spec = {
				primary = gun("kx300_vigil", "mag_ar300_30", "ammo_300_sub", 0.8, 1, 2, {
					["barrel/muzzle"] = "supp_300",
					optic = "optic_dot_tube",
				}),
				helmet = "helmet_ballistic",
				armor = "vest_plate",
				rig = "rig_tactical",
				pockets = { { id = "tourniquet", min = 1, max = 1, chance = 0.6 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Batch 3: suppressed 4.6 PDW.
			weight = 1,
			spec = {
				primary = gun("dk46_wasp", "mag_dk46_30", "ammo_46_fmj", 0.8, 1, 2, {
					muzzle = "supp_46",
					optic = "optic_holo_mini",
				}),
				helmet = "helmet_cap",
				armor = "vest_plate",
				rig = "rig_tactical",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
	},
	["foreman/boss"] = {
		{
			weight = 1,
			spec = {
				primary = harrow("ammo_12_buck", 1, 1),
				holster = pistol("ammo_9mm_ap", 1, 1, 1),
				helmet = "helmet_ridge6_mandible",
				-- Mid-cut: no rails, so no lights or counterweight.
				helmetParts = {
					Shroud = "hp_shroud_bk",
					NVG = "hp_nvg_quad_bk",
					PatchSide = "hp_patch_flag_tn",
				},
				armor = "vest_heavy",
				rig = "rig_brigand",
				pockets = {
					{ id = "ammo_12_buck", min = 18, max = 30 },
					{ id = "ammo_12_slug", min = 6, max = 12 },
					{ id = "medkit_field", min = 1, max = 1 },
				},
				extraLootTable = "boss_loot",
			},
		},
		{
			-- Heavy plate carrier (fills the armor slot), class 6 torso.
			weight = 1,
			spec = {
				primary = harrow("ammo_12_buck", 1, 1),
				holster = pistol("ammo_9mm_ap", 1, 1, 1),
				helmet = "helmet_ridge6",
				helmetParts = {
					Shroud = "hp_shroud_tn",
					NVG = "hp_nvg_dual_bk",
					Goggles = "hp_goggles_clear",
				},
				rig = "carrier_hold6",
				pockets = {
					{ id = "ammo_12_buck", min = 18, max = 30 },
					{ id = "ammo_12_slug", min = 6, max = 12 },
					{ id = "medkit_field", min = 1, max = 1 },
				},
				extraLootTable = "boss_loot",
			},
		},
		{
			-- The Foreman in his Veldt camo set: helmet, carrier and assault pack.
			weight = 1,
			spec = {
				primary = harrow("ammo_12_buck", 1, 1),
				holster = pistol("ammo_9mm_ap", 1, 1, 1),
				helmet = "helmet_ridge6_vd",
				helmetParts = { Shroud = "hp_shroud_tn", Cover = "hp_cover_multicam" },
				rig = "carrier_trench5_vd",
				backpack = "pack_assault_vd",
				pockets = {
					{ id = "ammo_12_buck", min = 18, max = 30 },
					{ id = "medkit_field", min = 1, max = 1 },
				},
				extraLootTable = "boss_loot",
			},
		},
	},
	["guard/veteran"] = {
		{
			weight = 3,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 1, 1, 3),
				holster = pistol("ammo_9mm_fmj", 1, 1),
				helmet = "helmet_bulwark",
				helmetParts = {
					EarPro = "hp_earpro_comms_bk",
					LightLeft = "hp_light_rail_tn",
					Cover = "hp_cover_multicam",
				},
				armor = "armor_pi4",
				rig = "rig_packmule",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 1,
			spec = {
				primary = rifle("ammo_556_ap", "mag_ar_30", 1, 1, 2, {
					optic = "mount_riser_q",
					["optic/optic"] = "optic_holo_box",
					handguard = "hg_sentry_long",
					["handguard/rail_bottom"] = "grip_angle_fin",
					["handguard/rail_right"] = "tac_light",
					["barrel/muzzle"] = "comp_556",
					stock = "stock_light_wire",
				}),
				helmet = "helmet_visor",
				rig = "carrier_breacher",
				pockets = { { id = "medkit_field", min = 1, max = 1, chance = 0.5 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			weight = 1,
			spec = {
				primary = longrun("ammo_308_ap", "mag_sr308_20", 0.8, 1, 2, {
					optic = "optic_4x_tube",
					barrel = "barrel_heavy_20",
					["barrel/gasblock"] = "gas_heavy_low",
					["handguard/rail_bottom"] = "grip_vert_post",
				}),
				holster = pistol("ammo_9mm_fmj", 1, 1),
				helmet = "helmet_ballistic",
				armor = "armor_kiln",
				rig = "rig_tactical",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Rare overwatch marksman.
			weight = 1,
			spec = {
				primary = ridge("ammo_338_fmj", 2, { optic = "optic_8x_long" }),
				holster = pistol("ammo_9mm_fmj", 1, 1, 1),
				helmet = "helmet_hc4_shield",
				rig = "carrier_lowline4",
				pockets = { { id = "ammo_338_fmj", min = 5, max = 10 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Yard Crew in matching Veldt: Veldt rook carrier, coyote helmet, Veldt pack.
			weight = 2,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 1, 1, 3),
				holster = pistol("ammo_9mm_fmj", 1, 1),
				helmet = "helmet_bulwark",
				helmetParts = { Cover = "hp_cover_multicam" },
				rig = "carrier_rook_vd",
				backpack = "pack_assault_vd",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Yard Crew in black: black helmet visor, black rook carrier, black patrol pack.
			weight = 1,
			spec = {
				primary = rifle("ammo_556_ap", "mag_ar_30", 1, 1, 2),
				helmet = "helmet_visor",
				rig = "carrier_rook",
				backpack = "pack_patrol",
				pockets = { { id = "medkit_field", min = 1, max = 1, chance = 0.5 } },
				extraLootTable = "drifter_pack",
			},
		},
		{
			-- Yard Crew in ranger green: ranger rook carrier, ranger green assault pack.
			weight = 1,
			spec = {
				primary = rifle("ammo_556_fmj", "mag_ar_30", 1, 1, 3),
				helmet = "helmet_arc3",
				rig = "carrier_rook_rg",
				backpack = "pack_assault_rg",
				pockets = { { id = "bandage", min = 1, max = 1 } },
				extraLootTable = "drifter_pack",
			},
		},
	},
}

-- Default tier for each kind, and the drifter tiers in order of strength.
local DEFAULT_TIER: { [Kind]: string } = { drifter = "regular", foreman = "boss", guard = "veteran" }

local AILoadouts = {}

AILoadouts.DRIFTER_TIERS = table.freeze({ "rookie", "regular", "veteran" })

local function key(kind: Kind, tier: string?): string
	return `{kind}/{tier or DEFAULT_TIER[kind]}`
end

function AILoadouts.defaultTier(kind: Kind): string
	return DEFAULT_TIER[kind]
end

function AILoadouts.has(kind: Kind, tier: string?): boolean
	return variants[key(kind, tier)] ~= nil
end

-- Every spec of a kind and tier (tests and tools).
function AILoadouts.variants(kind: Kind, tier: string?): { Spec }
	local list = variants[key(kind, tier)]
	assert(list ~= nil, `no AI loadout for {key(kind, tier)}`)
	local out = {}
	for _, v in list do
		table.insert(out, v.spec)
	end
	return out
end

-- All specs of every kind and tier.
function AILoadouts.all(): { [string]: { Spec } }
	local out: { [string]: { Spec } } = {}
	for k, list in variants do
		local specs = {}
		for _, v in list do
			table.insert(specs, v.spec)
		end
		out[k] = specs
	end
	return out
end

-- Weighted random spec for a kind and tier. Specs are shared: don't mutate them.
function AILoadouts.pick(kind: Kind, tier: string?, rng: () -> number): Spec
	local list = variants[key(kind, tier)]
	assert(list ~= nil, `no AI loadout for {key(kind, tier)}`)
	local total = 0
	for _, v in list do
		total += v.weight
	end
	local roll = rng() * total
	for _, v in list do
		roll -= v.weight
		if roll < 0 then
			return v.spec
		end
	end
	return list[#list].spec
end

-- Rounds to load into a magazine of `capacity` for a fill range (at least 1).
function AILoadouts.rollRounds(fill: Range, capacity: number, rng: () -> number): number
	local f = fill.min + (fill.max - fill.min) * rng()
	return math.clamp(math.floor(capacity * f + 0.5), 1, capacity)
end

-- Stack size for a pocket entry, or 0 when its chance roll fails.
function AILoadouts.rollPocket(entry: PocketSpec, rng: () -> number): number
	if entry.chance ~= nil and rng() >= entry.chance then
		return 0
	end
	return entry.min + math.floor(rng() * (entry.max - entry.min + 1))
end

-- Drifter tier for a spawn zone. `danger` 0 (quiet outskirts) .. 1 (factory
-- surroundings) shifts the mix toward veterans.
function AILoadouts.drifterTier(danger: number, rng: () -> number): string
	local d = math.clamp(danger, 0, 1)
	local rookie = 0.5 - 0.35 * d
	local veteran = 0.1 + 0.35 * d
	local r = rng()
	if r < rookie then
		return "rookie"
	elseif r < 1 - veteran then
		return "regular"
	end
	return "veteran"
end

-- Drifters hide their faces often and wear whatever eye and ear kit they
-- scavenged. "" = nothing. Cheap items only: the good stuff is found or bought.
local DRIFTER_FACE = {
	"face_shemagh_sd",
	"face_balaclava_bk",
	"",
	"face_shemagh_od",
	"",
	"face_halfmask",
	"face_balaclava_od",
	"face_skimask",
	"face_gaiter",
	"face_balaclava_slot",
	"",
}
local DRIFTER_EYES = { "", "eyes_clearline", "", "eyes_gale", "", "eyes_pilot" }
local DRIFTER_EARS = { "", "", "", "headset_shell", "", "headset_tap1" }
AILoadouts.DRIFTER_WEAR_POOL = table.freeze({
	faceCover = table.freeze(DRIFTER_FACE),
	eyewear = table.freeze(DRIFTER_EYES),
	headset = table.freeze(DRIFTER_EARS),
})

-- Rolls a Drifter's face cover, eyewear and headset.
function AILoadouts.drifterWear(rng: () -> number): Wear
	local function pick(list: { string }): string?
		local id = list[math.clamp(math.floor(rng() * #list) + 1, 1, #list)]
		return if id == "" then nil else id
	end
	return {
		faceCover = pick(DRIFTER_FACE),
		eyewear = pick(DRIFTER_EYES),
		headset = pick(DRIFTER_EARS),
	}
end

local function freezeMods(w: WeaponSpec?)
	local mods = if w ~= nil then w.mods else nil
	if mods ~= nil then
		table.freeze(mods)
	end
end

for _, list in variants do
	for _, v in list do
		freezeMods(v.spec.primary)
		freezeMods(v.spec.holster)
		if v.spec.helmetParts ~= nil then
			table.freeze(v.spec.helmetParts)
		end
		table.freeze(v.spec.pockets)
		table.freeze(v.spec)
	end
end

return table.freeze(AILoadouts)
