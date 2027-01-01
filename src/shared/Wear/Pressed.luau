--!strict
-- Generated from the models by gear-check/pressed.sh in the project tools. Do not edit.
-- What gives way on a head. `masks`: a cap pushes a scarf or a net down and in, by these
-- shares of its width and height, and turns it back down by degrees. `lifts`: goggles and headbands push a hat up, studs.
local Pressed = {}

export type Press = { wide: number, high: number, turn: number, up: number }

Pressed.masks = {
	hat_ballcap = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_bandana = {
		face_hollowmere_veil = { wide = 1.04, high = 1, turn = 18, up = -0.2 },
	},
	hat_beret = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_boonie = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_boonie_tn = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_boonie_wd = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_cordon_hood = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 0.92, high = 0.88, turn = 18, up = 0 },
	},
	hat_cordon_hood_gy = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 0.92, high = 0.88, turn = 18, up = 0 },
	},
	hat_mole_hood = {
		face_hollowmere_shemagh = { wide = 0.96, high = 1, turn = 0, up = 0 },
		face_hollowmere_veil = { wide = 0.92, high = 0.88, turn = 18, up = -0.1 },
	},
	hat_patrol = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_railway = {
		face_hollowmere_veil = { wide = 1.04, high = 1, turn = 12, up = -0.1 },
	},
	hat_shemagh_wrap = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 18, up = -0.2 },
		face_hollowmere_veil = { wide = 0.92, high = 0.88, turn = 24, up = -0.2 },
	},
	hat_ushanka = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	hat_watchcap = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
	hat_widebrim = {
		face_hollowmere_veil = { wide = 1.04, high = 1, turn = 12, up = -0.1 },
	},
	helmet_anvil = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 0, up = 0 },
		face_hollowmere_veil = { wide = 1, high = 1, turn = 18, up = -0.2 },
	},
	helmet_ashby_cs = {
		face_hollowmere_shemagh = { wide = 0.96, high = 0.88, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 0.96, high = 1, turn = 6, up = 0 },
	},
	helmet_bump_tn = {
		face_hollowmere_veil = { wide = 1.04, high = 1, turn = 12, up = -0.1 },
	},
	helmet_calder_cb = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
	helmet_calder_railback = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
	helmet_clearholt_warden = {
		face_hollowmere_veil = { wide = 0.96, high = 1, turn = 6, up = 0 },
	},
	helmet_eldmark_ac = {
		face_hollowmere_veil = { wide = 0.96, high = 1, turn = 6, up = 0 },
	},
	helmet_eldmark_lb = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
	helmet_eldmark_lw = {
		face_hollowmere_shemagh = { wide = 0.96, high = 1, turn = 6, up = -0.1 },
		face_hollowmere_veil = { wide = 0.96, high = 1, turn = 6, up = 0 },
	},
	helmet_eldmark_ridgeback = {
		face_hollowmere_shemagh = { wide = 1.04, high = 0.88, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 0.96, high = 1, turn = 6, up = 0 },
	},
	helmet_foreman = {
		face_hollowmere_veil = { wide = 1.04, high = 1, turn = 12, up = -0.1 },
	},
	helmet_halo_visor = {
		face_hollowmere_shemagh = { wide = 1.04, high = 0.76, turn = 0, up = -0.2 },
		face_hollowmere_veil = { wide = 1, high = 0.76, turn = 6, up = -0.2 },
	},
	helmet_hc4_shield = {
		face_hollowmere_shemagh = { wide = 0.96, high = 1, turn = 12, up = -0.1 },
		face_hollowmere_veil = { wide = 1, high = 1, turn = 18, up = -0.2 },
	},
	helmet_kordava_k28 = {
		face_hollowmere_veil = { wide = 1, high = 1, turn = 6, up = 0 },
	},
	helmet_kordava_k47 = {
		face_hollowmere_shemagh = { wide = 0.96, high = 0.88, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 0.92, high = 1, turn = 6, up = 0 },
	},
	helmet_kordava_k63 = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 12, up = -0.1 },
		face_hollowmere_veil = { wide = 0.92, high = 1, turn = 6, up = 0 },
	},
	helmet_kordava_lynx = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 0.92, high = 1, turn = 6, up = 0 },
	},
	helmet_kordava_tanker = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 12, up = -0.1 },
		face_hollowmere_veil = { wide = 0.92, high = 0.88, turn = 18, up = -0.1 },
	},
	helmet_kordava_z12 = {
		face_hollowmere_shemagh = { wide = 0.92, high = 1, turn = 0, up = 0 },
		face_hollowmere_veil = { wide = 0.92, high = 1, turn = 6, up = 0 },
	},
	helmet_mine4 = {
		face_hollowmere_veil = { wide = 1, high = 1, turn = 12, up = 0 },
	},
	helmet_miner = {
		face_hollowmere_veil = { wide = 1, high = 1, turn = 12, up = 0 },
	},
	helmet_miner_gn = {
		face_hollowmere_veil = { wide = 1, high = 1, turn = 12, up = 0 },
	},
	helmet_miner_or = {
		face_hollowmere_veil = { wide = 1, high = 1, turn = 12, up = 0 },
	},
	helmet_nightshift = {
		face_hollowmere_veil = { wide = 1, high = 1, turn = 12, up = 0 },
	},
	helmet_pasgt = {
		face_hollowmere_shemagh = { wide = 1, high = 0.88, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 18, up = -0.2 },
	},
	helmet_picket = {
		face_hollowmere_shemagh = { wide = 0.96, high = 1, turn = 12, up = -0.1 },
		face_hollowmere_veil = { wide = 1, high = 1, turn = 18, up = -0.2 },
	},
	helmet_sphere = {
		face_hollowmere_shemagh = { wide = 1, high = 1, turn = 12, up = -0.1 },
		face_hollowmere_veil = { wide = 1, high = 1, turn = 18, up = -0.2 },
	},
	helmet_steelpot = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 18, up = -0.2 },
	},
	helmet_varrow_hc = {
		face_hollowmere_veil = { wide = 1.04, high = 0.88, turn = 12, up = 0 },
	},
	helmet_varrow_mt = {
		face_hollowmere_shemagh = { wide = 1.04, high = 0.88, turn = 6, up = 0 },
		face_hollowmere_veil = { wide = 1, high = 1, turn = 6, up = 0 },
	},
	helmet_varrow_sf = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
	helmet_wrenfold_caiman = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
	helmet_wrenfold_caiman_bump = {
		face_hollowmere_veil = { wide = 1, high = 0.88, turn = 12, up = 0 },
	},
} :: { [string]: { [string]: Press } }

Pressed.lifts = {
	hat_ballcap = {
		eyes_lumivane_gk50 = 0.03,
		eyes_lumivane_otw = 0.06,
		eyes_ostrin_lowline = 0.03,
		headset_quillmere_c5 = 0.03,
	},
	hat_bandana = { headset_strake_g1_mic = 0.03 },
	hat_boonie = {
		eyes_lumivane_gk50 = 0.03,
		eyes_lumivane_otw = 0.09,
		eyes_ostrin_lowline = 0.03,
		headset_quillmere_c3 = 0.03,
		headset_quillmere_c4 = 0.03,
		headset_quillmere_c5 = 0.03,
		headset_strake_freeman = 0.03,
		headset_strake_g1_mic = 0.03,
		headset_tolvane_bastion = 0.03,
	},
	hat_boonie_tn = {
		eyes_lumivane_gk50 = 0.03,
		eyes_lumivane_otw = 0.09,
		eyes_ostrin_lowline = 0.03,
		headset_quillmere_c4 = 0.03,
		headset_quillmere_c5 = 0.03,
		headset_strake_freeman = 0.03,
		headset_strake_g1_mic = 0.03,
		headset_tolvane_bastion = 0.03,
	},
	hat_boonie_wd = {
		eyes_lumivane_gk50 = 0.03,
		eyes_lumivane_otw = 0.09,
		eyes_ostrin_lowline = 0.03,
		headset_quillmere_c3 = 0.03,
		headset_quillmere_c4 = 0.03,
		headset_quillmere_c5 = 0.03,
		headset_strake_freeman = 0.03,
		headset_strake_g1_mic = 0.03,
		headset_tolvane_bastion = 0.03,
	},
	hat_patrol = {
		eyes_lumivane_gk50 = 0.03,
		eyes_lumivane_otw = 0.09,
		eyes_ostrin_lowline = 0.03,
		headset_tolvane_supra = 0.03,
	},
	hat_railway = {
		eyes_lumivane_dustround = 0.03,
		headset_quillmere_c3 = 0.03,
		headset_quillmere_c4 = 0.03,
		headset_quillmere_c5 = 0.03,
		headset_strake_freeman = 0.03,
		headset_tolvane_bastion = 0.03,
	},
	hat_shemagh_wrap = {
		headset_quillmere_c3 = 0.03,
		headset_quillmere_c4 = 0.03,
		headset_quillmere_c5 = 0.03,
		headset_strake_freeman = 0.06,
		headset_tolvane_bastion = 0.03,
		headset_tolvane_supra = 0.03,
	},
	hat_watchcap = {
		headset_quillmere_c3 = 0.03,
		headset_quillmere_c5 = 0.03,
		headset_strake_freeman = 0.12,
		headset_tolvane_supra = 0.09,
	},
	hat_widebrim = {
		eyes_lumivane_gk50 = 0.03,
		eyes_lumivane_otw = 0.09,
		eyes_ostrin_lowline = 0.03,
		headset_tolvane_supra = 0.09,
	},
} :: { [string]: { [string]: number } }

-- How far goggles and masks stick out of the face at the eyes, studs.
Pressed.deep = {
	eyes_lumivane_crossline = 0.12,
	eyes_lumivane_dustround = 0.138,
	eyes_lumivane_gk50 = 0.163,
	eyes_lumivane_otw = 0.148,
	eyes_mine_goggles = 0.142,
	eyes_ostrin_canister = 0.141,
	eyes_ostrin_diffract = 0.117,
	eyes_ostrin_jshield = 0.12,
	eyes_ostrin_lowline = 0.17,
	eyes_ostrin_navigator = 0.097,
	eyes_ostrin_roamer = 0.097,
	face_grimwald_gp5 = 0.279,
	face_grimwald_gp5_smoke = 0.277,
	face_hollowmere_bala = 0.03,
	face_hollowmere_kv_open = 0.034,
	face_hollowmere_neoprene = 0.13,
	face_hollowmere_shemagh = 0.113,
	face_hollowmere_ski = 0.033,
	face_hollowmere_veil = 0.109,
	face_miner_rag = 0.11,
	face_mole_wrap = 0.183,
	face_strake_m50 = 0.28,
	face_strake_mesh = 0.17,
	face_strake_respirator = 0.217,
} :: { [string]: number }

-- The end of a night vision device that is nearest to the eye: its mesh, and the
-- place in the mesh as shares of its size from its middle.
export type End = { mesh: string, at: Vector3 }
Pressed.ends = {
	hp_nvg_b7 = { mesh = "Head_Eyecup", at = Vector3.new(0.15, -0.28, -0.04) },
	hp_nvg_d31 = { mesh = "Head_Eyecup", at = Vector3.new(0.17, -0.28, -0.03) },
	hp_nvg_m14 = { mesh = "Head_Eyecup", at = Vector3.new(0.44, -0.29, -0.1) },
	hp_quad18_nvg = { mesh = "Head_Glass", at = Vector3.new(0.01, -0.44, -0.35) },
	hp_thermal_mono = { mesh = "Head_Eyecup", at = Vector3.new(-0.43, -0.43, -0.26) },
} :: { [string]: End }

return Pressed
