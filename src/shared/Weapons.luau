--!strict
-- Weapon handling stats. Pure module. The server uses these to validate fire
-- rate and range and to time reloads; the client uses them for feel only.
-- Damage and penetration come from the chambered round (Ammo.luau); the
-- caliber matches the weapon's entry in Items.luau.
--
-- Phase 4 handling fields (see WeaponMods.aggregate for the modded values):
--   ergonomics         0-100; speeds ADS, malfunction fixes and sway recovery
--   recoilHorizontal   degrees of left/right kick (`recoil` is the vertical kick)
--   adsTime            seconds from hip to fully aimed at base ergonomics
--   adsFov             camera FOV aiming over iron sights
--   fireModes          selectable modes; the first is the default
--   platform           family id parts can fit by (e.g. "sentry_platform")
--   slots              root part slots (Types.SlotDef); parts add their own child slots
--   defaultParts       factory build, path -> part id, installed on every new weapon
--   modSlots           names of the root slots (derived from `slots`)
--   durabilityPerShot  durability points (0-100 scale) lost per shot at normal heat
--   heatPerShot        heat (0-1) added per shot; WeaponCondition cools it

local Types = require("./Types")

-- Legacy fire mode: "auto" if the default mode is full auto, else "semi".
export type FireMode = "semi" | "auto"

export type WeaponStats = {
	itemId: string,
	caliber: string,
	defaultMag: string, -- magazine item id the weapon ships with in loot
	-- Magazine wells it takes: a magazine fits when its `magWell` (Items.luau)
	-- is listed here and the calibers match (Magazine.compatible).
	magWells: { string },
	rpm: number, -- rounds per minute
	fireMode: FireMode,
	range: number, -- studs; hits beyond this are rejected
	spread: number, -- degrees of hip-fire spread
	adsSpread: number,
	recoil: number, -- camera kick per shot, degrees
	reloadTime: number, -- seconds to swap magazines
	chamberTime: number, -- extra seconds to chamber a round when the chamber is empty
	-- Shotguns: degrees of cone the pellets of one shell spread over (on top of `spread`).
	pelletSpread: number?,
	-- Pump and bolt actions: seconds to cycle the action between shots.
	pumpTime: number?,
	-- Fixed internal magazine (tube): it can't be removed, so reloading loads
	-- loose rounds one at a time, `reloadTime` seconds each.
	internalMag: boolean?,
	-- Built-in suppressor: base loudness multiplier before parts (nil = 1).
	loudness: number?,
	ergonomics: number,
	recoilHorizontal: number,
	adsTime: number,
	adsFov: number,
	fireModes: { Types.FireMode },
	platform: string,
	slots: { Types.SlotDef },
	defaultParts: { [string]: string },
	modSlots: { string },
	durabilityPerShot: number,
	heatPerShot: number,
}

-- AR-pattern receivers (AR-556 and SR-308) share their root slots; barrels,
-- handguards and gas blocks are per platform, grips/stocks/handles are shared.
-- Without iron sights (and no optic) aiming is slower: no sight picture to find.
local SENTRY_SLOTS: { Types.SlotDef } = {
	{ name = "optic", types = { "optic", "mount" } },
	{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
	{ name = "barrel", types = { "barrel" }, required = true },
	{ name = "handguard", types = { "handguard" }, required = true },
	{ name = "pistolgrip", types = { "pistolgrip" }, required = true },
	{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.35, adsTime = 0.1 } },
	{ name = "charging", types = { "charging" }, required = true },
}

-- Handguns with a swappable barrel (the barrel carries any muzzle thread).
local HANDGUN_SLOTS: { Types.SlotDef } = {
	{ name = "barrel", types = { "barrel" }, required = true },
	{ name = "optic", types = { "optic" }, tags = { "mini_dot" } },
	{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
	{ name = "tactical", types = { "tactical" } },
}

-- Varnhold VK rifles (5.45 and 7.62x39) share one receiver layout: dust
-- cover, side dovetail, gas tube, lower handguard, grip and stock. Only the
-- muzzle thread differs.
local VK = "vk_platform"
local function vkSlots(thread: string): { Types.SlotDef }
	return {
		{ name = "dustcover", types = { "dustcover" }, required = true },
		{ name = "mount", types = { "mount" }, tags = { "dovetail" } },
		{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
		{ name = "muzzle", types = { "muzzle" }, tags = { thread } },
		{ name = "gastube", types = { "gastube" }, required = true },
		{ name = "handguard", types = { "handguard" }, required = true },
		{ name = "pistolgrip", types = { "pistolgrip" }, required = true },
		{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.35, adsTime = 0.1 } },
	}
end

local list: { WeaponStats } = {
	{
		itemId = "p9_warden",
		caliber = "9x19",
		defaultMag = "mag_p9_15",
		magWells = { "p9" },
		rpm = 450,
		fireMode = "semi",
		range = 400,
		spread = 2.0,
		adsSpread = 0.6,
		recoil = 1.6,
		reloadTime = 1.8,
		chamberTime = 0.4,
		ergonomics = 82,
		recoilHorizontal = 0.55,
		adsTime = 0.18,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "p9_platform",
		slots = {
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "optic", types = { "optic" }, tags = { "mini_dot" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "tactical", types = { "tactical" } },
		},
		defaultParts = { barrel = "barrel_p9_std", irons = "irons_p9" },
		modSlots = {},
		durabilityPerShot = 0.015,
		heatPerShot = 0.012,
	},
	{
		itemId = "ar556_sentry",
		caliber = "556",
		defaultMag = "mag_ar_30",
		magWells = { "stanag" },
		rpm = 750,
		fireMode = "auto",
		range = 1500,
		spread = 2.5,
		adsSpread = 0.25,
		recoil = 1.1,
		reloadTime = 2.4,
		chamberTime = 0.5,
		ergonomics = 55,
		recoilHorizontal = 0.45,
		adsTime = 0.3,
		adsFov = 55,
		fireModes = { "auto", "semi" },
		platform = "sentry_platform",
		slots = SENTRY_SLOTS,
		defaultParts = {
			barrel = "barrel_sentry_14",
			["barrel/gasblock"] = "gas_sentry_low",
			handguard = "hg_sentry_std",
			pistolgrip = "pg_sentry_std",
			stock = "stock_sentry_std",
			charging = "ch_sentry_std",
			irons = "irons_sentry_flip",
		},
		modSlots = {},
		durabilityPerShot = 0.02,
		heatPerShot = 0.014,
	},
	{
		-- Pump shotgun with a fixed 6-shell tube (mag_m12_tube, never removed).
		itemId = "m12_harrow",
		caliber = "12ga",
		defaultMag = "mag_m12_tube",
		magWells = { "m12_tube" },
		rpm = 70,
		fireMode = "semi",
		range = 260,
		spread = 2.6,
		adsSpread = 0.7,
		recoil = 4.2,
		reloadTime = 0.45,
		chamberTime = 0.6,
		pelletSpread = 3.2,
		pumpTime = 0.6,
		internalMag = true,
		ergonomics = 48,
		recoilHorizontal = 1.2,
		adsTime = 0.34,
		adsFov = 60,
		fireModes = { "pump" },
		platform = "m12_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.3, adsTime = 0.08 } },
			{ name = "extension", types = { "rail_ext" } },
			{ name = "tactical", types = { "tactical" } },
		},
		defaultParts = { stock = "stock_m12_std", irons = "irons_m12_bead" },
		modSlots = {},
		durabilityPerShot = 0.05,
		heatPerShot = 0.04,
	},
	{
		-- .45 SMG: fast, soft-shooting, short range, low penetration.
		itemId = "k45_bramble",
		caliber = "45acp",
		defaultMag = "mag_k45_25",
		magWells = { "k45" },
		rpm = 650,
		fireMode = "auto",
		range = 600,
		spread = 2.2,
		adsSpread = 0.45,
		recoil = 0.7,
		reloadTime = 2.1,
		chamberTime = 0.45,
		ergonomics = 72,
		recoilHorizontal = 0.3,
		adsTime = 0.24,
		adsFov = 58,
		fireModes = { "auto", "semi" },
		platform = "k45_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_45" } },
			{ name = "foregrip", types = { "foregrip" } },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.25, adsTime = 0.06 } },
			{ name = "tactical", types = { "tactical" } },
		},
		defaultParts = { stock = "stock_k45_fold", irons = "irons_sentry_flip" },
		modSlots = {},
		durabilityPerShot = 0.018,
		heatPerShot = 0.011,
	},
	{
		-- 7.62 DMR: accurate semi-auto with a hard kick.
		itemId = "sr308_longrun",
		caliber = "308",
		defaultMag = "mag_sr308_10",
		magWells = { "sr308" },
		rpm = 360,
		fireMode = "semi",
		range = 2500,
		spread = 3.0,
		adsSpread = 0.1,
		recoil = 2.4,
		reloadTime = 2.7,
		chamberTime = 0.6,
		ergonomics = 40,
		recoilHorizontal = 0.6,
		adsTime = 0.38,
		adsFov = 55,
		fireModes = { "semi" },
		platform = "sentry_heavy_platform",
		slots = SENTRY_SLOTS,
		defaultParts = {
			barrel = "barrel_heavy_16",
			["barrel/gasblock"] = "gas_heavy_low",
			handguard = "hg_heavy_std",
			pistolgrip = "pg_sentry_std",
			stock = "stock_longrun_prec",
			charging = "ch_sentry_std",
			irons = "irons_sentry_flip",
		},
		modSlots = {},
		durabilityPerShot = 0.035,
		heatPerShot = 0.03,
	},
	{
		-- .338 bolt-action sniper: slow, heavy, pinpoint when aimed.
		itemId = "b338_ridge",
		caliber = "338",
		defaultMag = "mag_b338_5",
		magWells = { "b338" },
		rpm = 50,
		fireMode = "semi",
		range = 3500,
		spread = 4.0,
		adsSpread = 0.03,
		recoil = 4.6,
		reloadTime = 3.2,
		chamberTime = 1.1,
		pumpTime = 1.1,
		ergonomics = 30,
		recoilHorizontal = 0.8,
		adsTime = 0.46,
		adsFov = 55,
		fireModes = { "bolt" },
		platform = "ridge_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_338" } },
			{ name = "stock", types = { "stock" } },
			{ name = "tactical", types = { "tactical" } },
		},
		-- No iron sights on this rifle: it ships with a scope.
		defaultParts = { muzzle = "brake_ridge", optic = "optic_ridge_6x" },
		modSlots = {},
		durabilityPerShot = 0.06,
		heatPerShot = 0.05,
	},
	---------------------------------------------------------------- batch 2: handguns
	{
		-- Compact P9: shorter slide, takes every P9 magazine.
		itemId = "p9c_ember",
		caliber = "9x19",
		defaultMag = "mag_p9_12",
		magWells = { "p9" },
		rpm = 480,
		fireMode = "semi",
		range = 350,
		spread = 2.2,
		adsSpread = 0.7,
		recoil = 1.8,
		reloadTime = 1.7,
		chamberTime = 0.4,
		ergonomics = 88,
		recoilHorizontal = 0.6,
		adsTime = 0.16,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "p9c_platform",
		slots = HANDGUN_SLOTS,
		defaultParts = { barrel = "barrel_p9c_std", irons = "irons_p9" },
		modSlots = {},
		durabilityPerShot = 0.016,
		heatPerShot = 0.013,
	},
	{
		-- Full-size .45 service pistol: hits harder, kicks harder.
		itemId = "k45p_thorn",
		caliber = "45acp",
		defaultMag = "mag_k45p_8",
		magWells = { "k45p" },
		rpm = 400,
		fireMode = "semi",
		range = 380,
		spread = 2.2,
		adsSpread = 0.65,
		recoil = 2.2,
		reloadTime = 1.9,
		chamberTime = 0.45,
		ergonomics = 76,
		recoilHorizontal = 0.7,
		adsTime = 0.19,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "k45p_platform",
		slots = HANDGUN_SLOTS,
		defaultParts = { barrel = "barrel_k45p_std", irons = "irons_k45p" },
		modSlots = {},
		durabilityPerShot = 0.017,
		heatPerShot = 0.014,
	},
	{
		-- Six-shot .357 revolver: rounds go into the cylinder one at a time.
		itemId = "r357_lantern",
		caliber = "357",
		defaultMag = "mag_r357_cyl",
		magWells = { "r357_cyl" },
		rpm = 220,
		fireMode = "semi",
		range = 420,
		spread = 2.0,
		adsSpread = 0.5,
		recoil = 3.0,
		reloadTime = 0.5,
		chamberTime = 0.2,
		internalMag = true,
		ergonomics = 70,
		recoilHorizontal = 0.8,
		adsTime = 0.2,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "r357_platform",
		slots = {
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "pistolgrip", types = { "pistolgrip" }, required = true },
		},
		defaultParts = { barrel = "barrel_r357_4", irons = "irons_r357", pistolgrip = "pg_r357_wood" },
		modSlots = {},
		durabilityPerShot = 0.02,
		heatPerShot = 0.02,
	},
	{
		-- 9mm machine pistol: holster-sized, very fast, wild without its stock.
		itemId = "kp18_kestrel",
		caliber = "9x19",
		defaultMag = "mag_kp18_20",
		magWells = { "kp18" },
		rpm = 1000,
		fireMode = "auto",
		range = 320,
		spread = 2.6,
		adsSpread = 0.9,
		recoil = 1.3,
		reloadTime = 1.9,
		chamberTime = 0.4,
		ergonomics = 80,
		recoilHorizontal = 0.7,
		adsTime = 0.18,
		adsFov = 60,
		fireModes = { "auto", "semi" },
		platform = "kp18_platform",
		slots = {
			{ name = "optic", types = { "optic" }, tags = { "mini_dot" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_9" } },
			{ name = "stock", types = { "stock" } },
			{ name = "tactical", types = { "tactical" } },
		},
		defaultParts = { irons = "irons_kp18" },
		modSlots = {},
		durabilityPerShot = 0.016,
		heatPerShot = 0.012,
	},
	{
		-- 5.7 pistol: light round, flat shooting, good against soft armor.
		itemId = "hn57_wisp",
		caliber = "57",
		defaultMag = "mag_hn57_20",
		magWells = { "hn57" },
		rpm = 500,
		fireMode = "semi",
		range = 500,
		spread = 1.9,
		adsSpread = 0.55,
		recoil = 1.3,
		reloadTime = 1.8,
		chamberTime = 0.4,
		ergonomics = 84,
		recoilHorizontal = 0.4,
		adsTime = 0.17,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "hn57_platform",
		slots = HANDGUN_SLOTS,
		defaultParts = { barrel = "barrel_hn57_std", irons = "irons_hn57" },
		modSlots = {},
		durabilityPerShot = 0.014,
		heatPerShot = 0.011,
	},
	---------------------------------------------------------------- batch 2: submachine guns
	{
		-- Roller-locked 9mm SMG: smooth and accurate. Optics need the claw mount.
		itemId = "t9_hornet",
		caliber = "9x19",
		defaultMag = "mag_t9_30",
		magWells = { "t9" },
		rpm = 800,
		fireMode = "auto",
		range = 650,
		spread = 2.1,
		adsSpread = 0.35,
		recoil = 0.6,
		reloadTime = 2.2,
		chamberTime = 0.5,
		ergonomics = 70,
		recoilHorizontal = 0.25,
		adsTime = 0.24,
		adsFov = 58,
		fireModes = { "auto", "semi" },
		platform = "hornet_platform",
		slots = {
			{ name = "mount", types = { "mount" }, tags = { "hornet_claw" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_9" } },
			{ name = "handguard", types = { "handguard" }, required = true },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.3, adsTime = 0.06 } },
		},
		defaultParts = {
			irons = "irons_hornet_drum",
			handguard = "hg_hornet_slim",
			stock = "stock_hornet_fixed",
		},
		modSlots = {},
		durabilityPerShot = 0.017,
		heatPerShot = 0.011,
	},
	{
		-- Eastern 9mm SMG with a dovetail rail and a folding stock.
		itemId = "pp9_sable",
		caliber = "9x19",
		defaultMag = "mag_pp9_30",
		magWells = { "pp9" },
		rpm = 760,
		fireMode = "auto",
		range = 600,
		spread = 2.3,
		adsSpread = 0.45,
		recoil = 0.72,
		reloadTime = 2.2,
		chamberTime = 0.45,
		ergonomics = 74,
		recoilHorizontal = 0.32,
		adsTime = 0.23,
		adsFov = 58,
		fireModes = { "auto", "semi" },
		platform = "pp9_platform",
		slots = {
			{ name = "mount", types = { "mount" }, tags = { "dovetail" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_9" } },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.25, adsTime = 0.06 } },
			{ name = "tactical", types = { "tactical" } },
		},
		defaultParts = { irons = "irons_vk_tangent", stock = "stock_pp9_fold" },
		modSlots = {},
		durabilityPerShot = 0.018,
		heatPerShot = 0.012,
	},
	{
		-- 5.7 bullpup PDW: 50-round top magazine and a built-in ring sight.
		itemId = "pdw57_gale",
		caliber = "57",
		defaultMag = "mag_pdw57_50",
		magWells = { "pdw57" },
		rpm = 900,
		fireMode = "auto",
		range = 800,
		spread = 2.0,
		adsSpread = 0.3,
		recoil = 0.55,
		reloadTime = 2.8,
		chamberTime = 0.5,
		ergonomics = 68,
		recoilHorizontal = 0.22,
		adsTime = 0.25,
		adsFov = 58,
		fireModes = { "auto", "semi" },
		platform = "pdw57_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_57" } },
			{ name = "rail_left", types = { "tactical" } },
			{ name = "rail_right", types = { "tactical" } },
		},
		-- No iron sights: it ships with its ring sight.
		defaultParts = { optic = "optic_gale_ring" },
		modSlots = {},
		durabilityPerShot = 0.015,
		heatPerShot = 0.01,
	},
	---------------------------------------------------------------- batch 2: assault and battle rifles
	{
		-- 5.45 Varnhold rifle: soft, flat recoil, cheap and everywhere.
		itemId = "vk74_stray",
		caliber = "545",
		defaultMag = "mag_vk74_30",
		magWells = { "vk74" },
		rpm = 650,
		fireMode = "auto",
		range = 1300,
		spread = 2.6,
		adsSpread = 0.3,
		recoil = 1.0,
		reloadTime = 2.5,
		chamberTime = 0.5,
		ergonomics = 50,
		recoilHorizontal = 0.5,
		adsTime = 0.31,
		adsFov = 55,
		fireModes = { "auto", "semi" },
		platform = VK,
		slots = vkSlots("thread_545"),
		defaultParts = {
			dustcover = "dc_vk_std",
			irons = "irons_vk_tangent",
			muzzle = "brake_vk74",
			gastube = "gt_vk_std",
			handguard = "hg_vk_poly",
			pistolgrip = "pg_vk_std",
			stock = "stock_vk_poly",
		},
		modSlots = {},
		durabilityPerShot = 0.018,
		heatPerShot = 0.013,
	},
	{
		-- 7.62x39 Varnhold rifle: hits hard, climbs hard.
		itemId = "vk47_bastion",
		caliber = "762x39",
		defaultMag = "mag_vk47_30",
		magWells = { "vk47" },
		rpm = 600,
		fireMode = "auto",
		range = 1200,
		spread = 2.8,
		adsSpread = 0.35,
		recoil = 1.45,
		reloadTime = 2.5,
		chamberTime = 0.5,
		ergonomics = 46,
		recoilHorizontal = 0.65,
		adsTime = 0.32,
		adsFov = 55,
		fireModes = { "auto", "semi" },
		platform = VK,
		slots = vkSlots("thread_762x39"),
		defaultParts = {
			dustcover = "dc_vk_std",
			irons = "irons_vk_tangent",
			muzzle = "fh_vk47_slant",
			gastube = "gt_vk_std",
			handguard = "hg_vk_wood",
			pistolgrip = "pg_vk_std",
			stock = "stock_vk_wood",
		},
		modSlots = {},
		durabilityPerShot = 0.02,
		heatPerShot = 0.015,
	},
	{
		-- 5.56 bullpup: long barrel in a short gun; takes Sentry magazines.
		itemId = "dg556_falke",
		caliber = "556",
		defaultMag = "mag_ar_30",
		magWells = { "stanag" },
		rpm = 720,
		fireMode = "auto",
		range = 1500,
		spread = 2.4,
		adsSpread = 0.22,
		recoil = 1.05,
		reloadTime = 2.9,
		chamberTime = 0.55,
		ergonomics = 52,
		recoilHorizontal = 0.4,
		adsTime = 0.3,
		adsFov = 55,
		fireModes = { "auto", "semi" },
		platform = "falke_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "rail_bottom", types = { "foregrip", "bipod" } },
			{ name = "rail_right", types = { "tactical" } },
		},
		defaultParts = {
			barrel = "barrel_falke_16",
			irons = "irons_falke_flip",
		},
		modSlots = {},
		durabilityPerShot = 0.02,
		heatPerShot = 0.014,
	},
	{
		-- 7.62 battle rifle: full auto .308 with a drum-sight and a hard shove.
		itemId = "dw308_talon",
		caliber = "308",
		defaultMag = "mag_dw308_20",
		magWells = { "dw308" },
		rpm = 600,
		fireMode = "semi",
		range = 2200,
		spread = 2.9,
		adsSpread = 0.18,
		recoil = 2.0,
		reloadTime = 2.7,
		chamberTime = 0.6,
		ergonomics = 38,
		recoilHorizontal = 0.75,
		adsTime = 0.36,
		adsFov = 55,
		fireModes = { "semi", "auto" },
		platform = "talon_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_308" } },
			{ name = "handguard", types = { "handguard" }, required = true },
			{ name = "pistolgrip", types = { "pistolgrip" }, required = true },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.4, adsTime = 0.1 } },
		},
		defaultParts = {
			irons = "irons_talon_drum",
			muzzle = "fh_talon",
			handguard = "hg_talon_std",
			pistolgrip = "pg_talon_std",
			stock = "stock_talon_fixed",
		},
		modSlots = {},
		durabilityPerShot = 0.03,
		heatPerShot = 0.025,
	},
	{
		-- Integrally suppressed 9x39: quiet and deadly up close, rainbow past 300 m.
		itemId = "vs9_hush",
		caliber = "9x39",
		defaultMag = "mag_vs9_20",
		magWells = { "vs9" },
		rpm = 700,
		fireMode = "auto",
		range = 900,
		spread = 2.4,
		adsSpread = 0.3,
		recoil = 1.2,
		reloadTime = 2.4,
		chamberTime = 0.5,
		loudness = 0.32,
		ergonomics = 58,
		recoilHorizontal = 0.5,
		adsTime = 0.28,
		adsFov = 55,
		fireModes = { "auto", "semi" },
		platform = "vs9_platform",
		slots = {
			{ name = "mount", types = { "mount" }, tags = { "dovetail" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "handguard", types = { "handguard" }, required = true },
			{ name = "pistolgrip", types = { "pistolgrip" }, required = true },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.3, adsTime = 0.08 } },
		},
		defaultParts = {
			irons = "irons_vk_tangent",
			handguard = "hg_vs9_std",
			pistolgrip = "pg_vk_std",
			stock = "stock_vs9_skel",
		},
		modSlots = {},
		durabilityPerShot = 0.022,
		heatPerShot = 0.018,
	},
	---------------------------------------------------------------- batch 2: shotguns
	{
		-- Box-fed semi-auto 12 gauge on Varnhold furniture.
		itemId = "vs12_brute",
		caliber = "12ga",
		defaultMag = "mag_vs12_5",
		magWells = { "vs12" },
		rpm = 240,
		fireMode = "semi",
		range = 260,
		spread = 2.8,
		adsSpread = 0.8,
		recoil = 3.6,
		reloadTime = 2.6,
		chamberTime = 0.6,
		pelletSpread = 3.6,
		ergonomics = 42,
		recoilHorizontal = 1.1,
		adsTime = 0.34,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "vs12_platform",
		slots = {
			{ name = "dustcover", types = { "dustcover" }, required = true },
			{ name = "mount", types = { "mount" }, tags = { "dovetail" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_12" } },
			{ name = "handguard", types = { "handguard" }, required = true },
			{ name = "pistolgrip", types = { "pistolgrip" }, required = true },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.35, adsTime = 0.08 } },
		},
		defaultParts = {
			dustcover = "dc_vk_std",
			irons = "irons_vk_tangent",
			handguard = "hg_vs12_std",
			pistolgrip = "pg_vk_std",
			stock = "stock_vk_poly",
		},
		modSlots = {},
		durabilityPerShot = 0.045,
		heatPerShot = 0.035,
	},
	{
		-- Side-by-side double barrel: two shells, both fast, then a slow reload.
		itemId = "b20_coach",
		caliber = "12ga",
		defaultMag = "mag_b20_breech",
		magWells = { "b20_breech" },
		rpm = 300,
		fireMode = "semi",
		range = 240,
		spread = 2.4,
		adsSpread = 0.8,
		recoil = 4.6,
		reloadTime = 0.75,
		chamberTime = 0.3,
		pelletSpread = 3.0,
		internalMag = true,
		ergonomics = 56,
		recoilHorizontal = 1.3,
		adsTime = 0.3,
		adsFov = 60,
		fireModes = { "semi" },
		platform = "b20_platform",
		slots = {
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "stock", types = { "stock" }, required = true },
		},
		defaultParts = { barrel = "barrel_b20_28", stock = "stock_b20_wood" },
		modSlots = {},
		durabilityPerShot = 0.05,
		heatPerShot = 0.05,
	},
	---------------------------------------------------------------- batch 2: marksman and sniper rifles
	{
		-- 7.62x54R semi-auto marksman rifle with a dovetail scope rail.
		itemId = "vd54_steppe",
		caliber = "762x54",
		defaultMag = "mag_vd54_10",
		magWells = { "vd54" },
		rpm = 340,
		fireMode = "semi",
		range = 2600,
		spread = 3.2,
		adsSpread = 0.09,
		recoil = 2.6,
		reloadTime = 2.8,
		chamberTime = 0.6,
		ergonomics = 36,
		recoilHorizontal = 0.65,
		adsTime = 0.4,
		adsFov = 55,
		fireModes = { "semi" },
		platform = "vd54_platform",
		slots = {
			{ name = "mount", types = { "mount" }, tags = { "dovetail" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_54" } },
			{ name = "handguard", types = { "handguard" }, required = true },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.4, adsTime = 0.1 } },
		},
		defaultParts = {
			irons = "irons_vk_tangent",
			muzzle = "fh_vd54",
			handguard = "hg_vd54_wood",
			stock = "stock_vd54_thumb",
		},
		modSlots = {},
		durabilityPerShot = 0.035,
		heatPerShot = 0.03,
	},
	{
		-- Old 7.62x54R bolt gun: five rounds loaded one by one, cheap and brutal.
		itemId = "vm91_ploughman",
		caliber = "762x54",
		defaultMag = "mag_vm91_internal",
		magWells = { "vm91_internal" },
		rpm = 45,
		fireMode = "semi",
		range = 3000,
		spread = 3.8,
		adsSpread = 0.05,
		recoil = 4.0,
		reloadTime = 0.6,
		chamberTime = 1.0,
		pumpTime = 1.2,
		internalMag = true,
		ergonomics = 32,
		recoilHorizontal = 0.8,
		adsTime = 0.44,
		adsFov = 55,
		fireModes = { "bolt" },
		platform = "vm91_platform",
		slots = {
			{ name = "stock", types = { "stock" }, required = true },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "mount", types = { "mount" }, tags = { "vm91_scope" } },
			{ name = "muzzle", types = { "muzzle" }, tags = { "thread_54" } },
		},
		defaultParts = { stock = "stock_vm91_wood", irons = "irons_vm91" },
		modSlots = {},
		durabilityPerShot = 0.05,
		heatPerShot = 0.05,
	},
	{
		-- Modern .308 bolt rifle: sub-MOA, swappable barrels, chassis upgrade.
		itemId = "hn308_vantage",
		caliber = "308",
		defaultMag = "mag_hn308_5",
		magWells = { "hn308" },
		rpm = 55,
		fireMode = "semi",
		range = 3000,
		spread = 3.6,
		adsSpread = 0.04,
		recoil = 3.2,
		reloadTime = 2.8,
		chamberTime = 0.9,
		pumpTime = 0.95,
		ergonomics = 40,
		recoilHorizontal = 0.6,
		adsTime = 0.4,
		adsFov = 55,
		fireModes = { "bolt" },
		platform = "vantage_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "stock", types = { "stock" }, required = true },
			{ name = "tactical", types = { "tactical" } },
		},
		-- No iron sights: optics rail only.
		defaultParts = { barrel = "barrel_vantage_22", stock = "stock_vantage_hunt" },
		modSlots = {},
		durabilityPerShot = 0.045,
		heatPerShot = 0.045,
	},
	---------------------------------------------------------------- batch 2: machine guns
	{
		-- 5.56 light machine gun: belt box or Sentry magazines in a pinch.
		itemId = "lmg556_anvil",
		caliber = "556",
		defaultMag = "mag_anvil_100",
		magWells = { "anvil_box", "stanag" },
		rpm = 800,
		fireMode = "auto",
		range = 1500,
		spread = 3.2,
		adsSpread = 0.35,
		recoil = 0.95,
		reloadTime = 5.2,
		chamberTime = 0.7,
		ergonomics = 22,
		recoilHorizontal = 0.55,
		adsTime = 0.45,
		adsFov = 55,
		fireModes = { "auto" },
		platform = "anvil_platform",
		slots = {
			{ name = "optic", types = { "optic", "mount" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "handguard", types = { "handguard" }, required = true },
			{ name = "stock", types = { "stock" }, whenEmpty = { recoil = 0.35, adsTime = 0.08 } },
			{ name = "bipod", types = { "bipod" } },
		},
		defaultParts = {
			irons = "irons_anvil",
			barrel = "barrel_anvil_std",
			handguard = "hg_anvil_std",
			stock = "stock_anvil_fixed",
			bipod = "bipod_anvil",
		},
		modSlots = {},
		durabilityPerShot = 0.012,
		heatPerShot = 0.009,
	},
	{
		-- 7.62x54R general-purpose machine gun: heavy, loud, unstoppable.
		itemId = "vp54_thresher",
		caliber = "762x54",
		defaultMag = "mag_vp54_100",
		magWells = { "vp54_box" },
		rpm = 680,
		fireMode = "auto",
		range = 2200,
		spread = 3.4,
		adsSpread = 0.3,
		recoil = 1.6,
		reloadTime = 5.8,
		chamberTime = 0.8,
		ergonomics = 16,
		recoilHorizontal = 0.7,
		adsTime = 0.5,
		adsFov = 55,
		fireModes = { "auto" },
		platform = "vp54_platform",
		slots = {
			{ name = "mount", types = { "mount" }, tags = { "dovetail" } },
			{ name = "irons", types = { "irons" }, whenEmpty = { adsTime = 0.05 } },
			{ name = "barrel", types = { "barrel" }, required = true },
			{ name = "stock", types = { "stock" }, required = true },
			{ name = "bipod", types = { "bipod" } },
		},
		defaultParts = {
			irons = "irons_vp54",
			barrel = "barrel_vp54_std",
			["barrel/muzzle"] = "fh_vp54",
			stock = "stock_vp54_skel",
			bipod = "bipod_vp54",
		},
		modSlots = {},
		durabilityPerShot = 0.013,
		heatPerShot = 0.01,
	},
}

local byItem: { [string]: WeaponStats } = {}
local function freezeSlots(slots: { Types.SlotDef })
	if table.isfrozen(slots) then
		return -- shared list, already done
	end
	for _, slot in slots do
		table.freeze(slot.types)
		if slot.tags ~= nil then
			table.freeze(slot.tags)
		end
		if slot.whenEmpty ~= nil then
			table.freeze(slot.whenEmpty)
		end
		table.freeze(slot)
	end
	table.freeze(slots)
end

for _, stats in list do
	byItem[stats.itemId] = stats
	for _, slot in stats.slots do
		table.insert(stats.modSlots, slot.name)
	end
	freezeSlots(stats.slots)
	table.freeze(stats.fireModes)
	table.freeze(stats.magWells)
	table.freeze(stats.modSlots)
	table.freeze(stats.defaultParts)
	table.freeze(stats)
end

local Weapons = {}

-- Damage multipliers by hitbox name for humanoids without body-part health (NPCs).
Weapons.PartMultiplier = table.freeze({
	Head = 3.0,
	UpperTorso = 1.0,
	LowerTorso = 0.9,
	Torso = 1.0,
	LeftUpperArm = 0.6,
	LeftLowerArm = 0.6,
	LeftHand = 0.5,
	RightUpperArm = 0.6,
	RightLowerArm = 0.6,
	RightHand = 0.5,
	LeftUpperLeg = 0.7,
	LeftLowerLeg = 0.6,
	LeftFoot = 0.5,
	RightUpperLeg = 0.7,
	RightLowerLeg = 0.6,
	RightFoot = 0.5,
} :: { [string]: number })

function Weapons.get(itemId: string): WeaponStats?
	return byItem[itemId]
end

function Weapons.all(): { WeaponStats }
	return table.clone(list)
end

function Weapons.secondsPerShot(stats: WeaponStats): number
	return math.max(60 / stats.rpm, stats.pumpTime or 0)
end

-- Legacy `fireMode` for a selectable mode: only full auto is "auto".
function Weapons.legacyMode(mode: Types.FireMode): FireMode
	if mode == "auto" then
		return "auto"
	end
	return "semi"
end

-- True when the weapon has a root slot with this name.
function Weapons.hasSlot(stats: WeaponStats, slot: string): boolean
	return table.find(stats.modSlots, slot) ~= nil
end

return table.freeze(Weapons)
