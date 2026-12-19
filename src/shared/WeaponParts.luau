--!strict
-- Weapon part data (the "mods"). Pure data module; the rules live in
-- WeaponMods.luau. Every part also has an Items.luau entry under the same id
-- (category "Mod", modSlot = its `slot`). See docs/phase4/contracts.md "Mod tree".
--
-- Adding a part = one entry here + one in Items.luau (+ a loot table line).
--   slot       the slot type it occupies ("barrel", "optic", ...)
--   fits       weapon ids, platform ids or part ids it mounts on (matched
--              against the parent part and the weapon); nil = any slot whose
--              types and tags accept it
--   tags       what it is / what it screws onto ("thread_556", "mini_dot")
--   slots      child slots it adds (name, types, tags?, required?, secondary?)
--   conflicts  part ids or tags that can't be on the weapon at the same time
--   stats      recoil / adsTime / velocity / spread are fractions, ergonomics
--              points, loudness a multiplier; weight comes from Items.luau
--
-- Factory parts (a weapon's `defaultParts`) are neutral: the weapon's own
-- stats in Weapons.luau already describe the factory build.

local Types = require("./Types")

type ModDef = Types.ModDef
type SlotDef = Types.SlotDef

-- Platforms (families of receivers). The AR-556 and the SR-308 share grips,
-- stocks and charging handles; barrels, gas blocks and handguards are per platform.
local SENTRY = "sentry_platform"
local HEAVY = "sentry_heavy_platform"
local SENTRY_BOTH = { SENTRY, HEAVY }

local RIFLES = { "k45_bramble", "ar556_sentry", "sr308_longrun" }
local SCOPED = { "ar556_sentry", "sr308_longrun", "b338_ridge" }
local MARKSMAN = { "sr308_longrun", "b338_ridge" }

-- Child slot builders.
local function slot(name: string, types: { string }, tags: { string }?): SlotDef
	return { name = name, types = types, tags = tags }
end

local function required(name: string, types: { string }, tags: { string }?): SlotDef
	return { name = name, types = types, tags = tags, required = true }
end

-- A backup-sight slot that only takes small dots.
local function piggyback(name: string): SlotDef
	return { name = name, types = { "optic" }, tags = { "mini_dot" }, secondary = true }
end

local RAIL_TOP: SlotDef = slot("rail_top", { "mount", "tactical" })
local RAIL_BOTTOM: SlotDef = slot("rail_bottom", { "foregrip" })
local RAIL_LEFT: SlotDef = slot("rail_left", { "tactical" })
local RAIL_RIGHT: SlotDef = slot("rail_right", { "tactical" })
local EXTENSION: SlotDef = slot("extension", { "rail_ext" })
local BUTTPAD: SlotDef = slot("buttpad", { "buttpad" })

local list: { ModDef } = {
	---------------------------------------------------------------- optics
	-- FOV follows 2 * atan(tan(35 deg) / magnification) from a 70 deg view.
	{
		id = "optic_rd_pip",
		slot = "optic",
		tags = { "mini_dot" },
		fits = { "p9_warden", "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun" },
		ergonomics = -1,
		magnification = 1,
		reticle = "dot",
		adsFov = 58,
	},
	{
		id = "optic_holo_box",
		slot = "optic",
		fits = { "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun" },
		ergonomics = -2,
		adsTime = 0.02,
		magnification = 1,
		reticle = "holo",
		adsFov = 55,
	},
	{
		id = "optic_2x_prism",
		slot = "optic",
		fits = RIFLES,
		ergonomics = -3,
		adsTime = 0.05,
		magnification = 2,
		reticle = "chevron",
		adsFov = 38,
	},
	{
		id = "optic_4x_tube",
		slot = "optic",
		fits = SCOPED,
		slots = { piggyback("piggyback") },
		ergonomics = -5,
		adsTime = 0.09,
		magnification = 4,
		reticle = "mil",
		adsFov = 20,
	},
	{
		id = "optic_8x_long",
		slot = "optic",
		fits = MARKSMAN,
		slots = { piggyback("piggyback") },
		ergonomics = -8,
		adsTime = 0.14,
		magnification = 8,
		reticle = "mil",
		adsFov = 10,
	},
	{
		-- B-338 factory scope: the rifle has no iron sights. Neutral, like every
		-- factory part; the 8x Farwatch is the upgrade.
		id = "optic_ridge_6x",
		slot = "optic",
		fits = { "b338_ridge" },
		magnification = 6,
		reticle = "mil",
		adsFov = 13,
	},
	{
		-- Tiny dot for pistols, piggyback slots and offset mounts.
		id = "optic_dot_micro",
		slot = "optic",
		tags = { "mini_dot" },
		ergonomics = 0,
		magnification = 1,
		reticle = "dot",
		adsFov = 60,
	},
	---------------------------------------------------------------- iron sights
	-- Front and rear sight as one part. Take them off to save weight; flip-ups
	-- ("folding") lie flat while an optic is fitted. Factory parts, neutral.
	{
		id = "irons_sentry_flip",
		slot = "irons",
		tags = { "folding" },
		fits = { SENTRY, HEAVY, "k45_bramble" },
	},
	{
		id = "irons_p9",
		slot = "irons",
		fits = { "p9_warden" },
	},
	{
		id = "irons_m12_bead",
		slot = "irons",
		fits = { "m12_harrow" },
	},
	---------------------------------------------------------------- mounts
	{
		-- Raises the sight for a heads-up cheek weld.
		id = "mount_riser_q",
		slot = "mount",
		fits = { SENTRY, HEAVY, "k45_bramble", "m12_harrow" },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
		adsTime = -0.02,
	},
	{
		-- 45-degree offset for a backup dot beside the main sight.
		id = "mount_offset_45",
		slot = "mount",
		slots = { piggyback("optic") },
		ergonomics = -1,
	},
	---------------------------------------------------------------- muzzle devices
	{
		id = "supp_9_45",
		slot = "muzzle",
		tags = { "thread_9", "thread_45" },
		recoil = -0.06,
		ergonomics = -4,
		adsTime = 0.02,
		loudness = 0.3,
		velocity = -0.02,
		flashHider = true,
	},
	{
		id = "supp_556",
		slot = "muzzle",
		tags = { "thread_556" },
		recoil = -0.08,
		ergonomics = -6,
		adsTime = 0.03,
		loudness = 0.32,
		velocity = 0.01,
		flashHider = true,
	},
	{
		id = "supp_308",
		slot = "muzzle",
		tags = { "thread_308", "thread_338" },
		recoil = -0.1,
		ergonomics = -8,
		adsTime = 0.04,
		loudness = 0.35,
		velocity = 0.01,
		flashHider = true,
	},
	{
		id = "comp_556",
		slot = "muzzle",
		tags = { "thread_556" },
		recoil = -0.14,
		ergonomics = -2,
		loudness = 1.1,
	},
	{
		id = "fh_cage",
		slot = "muzzle",
		tags = { "thread_556", "thread_308" },
		recoil = -0.04,
		ergonomics = -1,
		flashHider = true,
	},
	{
		-- B-338 factory brake.
		id = "brake_ridge",
		slot = "muzzle",
		tags = { "thread_338" },
		fits = { "b338_ridge" },
	},
	{
		-- The 18" Sentry barrel has a wide thread: 5.56 devices need this step adapter.
		id = "adapter_wide_556",
		slot = "muzzle",
		tags = { "thread_wide" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		ergonomics = -1,
	},
	---------------------------------------------------------------- barrels
	{
		id = "barrel_p9_std",
		slot = "barrel",
		fits = { "p9_warden" },
		length = 0.75,
	},
	{
		id = "barrel_p9_thread",
		slot = "barrel",
		fits = { "p9_warden" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_9" }) },
		ergonomics = -1,
		velocity = 0.02,
		length = 0.85,
	},
	{
		id = "barrel_sentry_14",
		slot = "barrel",
		fits = { SENTRY },
		platform = SENTRY,
		slots = {
			slot("muzzle", { "muzzle" }, { "thread_556" }),
			required("gasblock", { "gasblock" }),
		},
		length = 1.55,
	},
	{
		id = "barrel_sentry_10",
		slot = "barrel",
		fits = { SENTRY },
		platform = SENTRY,
		tags = { "barrel_short" },
		slots = {
			slot("muzzle", { "muzzle" }, { "thread_556" }),
			required("gasblock", { "gasblock" }),
		},
		recoil = 0.05,
		ergonomics = 4,
		adsTime = -0.02,
		loudness = 1.15,
		velocity = -0.07,
		spread = 0.06,
		length = 1.1,
	},
	{
		id = "barrel_sentry_18",
		slot = "barrel",
		fits = { SENTRY },
		platform = SENTRY,
		slots = {
			slot("muzzle", { "muzzle" }, { "thread_wide" }),
			required("gasblock", { "gasblock" }),
		},
		recoil = -0.03,
		ergonomics = -4,
		adsTime = 0.02,
		loudness = 0.95,
		velocity = 0.05,
		spread = -0.1,
		length = 1.95,
	},
	{
		id = "barrel_heavy_16",
		slot = "barrel",
		fits = { HEAVY },
		platform = HEAVY,
		slots = {
			slot("muzzle", { "muzzle" }, { "thread_308" }),
			required("gasblock", { "gasblock" }),
		},
		length = 1.85,
	},
	{
		id = "barrel_heavy_13",
		slot = "barrel",
		fits = { HEAVY },
		platform = HEAVY,
		tags = { "barrel_short" },
		slots = {
			slot("muzzle", { "muzzle" }, { "thread_308" }),
			required("gasblock", { "gasblock" }),
		},
		recoil = 0.06,
		ergonomics = 4,
		adsTime = -0.02,
		loudness = 1.15,
		velocity = -0.08,
		spread = 0.08,
		length = 1.45,
	},
	{
		id = "barrel_heavy_20",
		slot = "barrel",
		fits = { HEAVY },
		platform = HEAVY,
		slots = {
			slot("muzzle", { "muzzle" }, { "thread_308" }),
			required("gasblock", { "gasblock" }),
		},
		recoil = -0.04,
		ergonomics = -5,
		adsTime = 0.03,
		loudness = 0.95,
		velocity = 0.06,
		spread = -0.12,
		length = 2.25,
	},
	---------------------------------------------------------------- gas blocks
	{
		id = "gas_sentry_low",
		slot = "gasblock",
		fits = { SENTRY },
	},
	{
		-- Fixed front-sight post: cheap, but nothing long slides over it.
		id = "gas_sentry_post",
		slot = "gasblock",
		fits = { SENTRY },
		tags = { "gas_tall" },
		ergonomics = -1,
	},
	{
		id = "gas_heavy_low",
		slot = "gasblock",
		fits = { HEAVY },
	},
	{
		-- Tuned gas: softer cycling on either platform.
		id = "gas_tune_adj",
		slot = "gasblock",
		fits = SENTRY_BOTH,
		recoil = -0.04,
	},
	---------------------------------------------------------------- handguards
	{
		id = "hg_sentry_short",
		slot = "handguard",
		fits = { SENTRY },
		slots = { RAIL_BOTTOM, EXTENSION },
		recoil = 0.02,
		ergonomics = 4,
		length = 0.75,
	},
	{
		id = "hg_sentry_std",
		slot = "handguard",
		fits = { SENTRY },
		slots = { RAIL_BOTTOM, RAIL_RIGHT, EXTENSION },
		length = 1.0,
	},
	{
		-- Full-length free float: more rail, but it can't pass a tall gas block
		-- and overhangs a short barrel.
		id = "hg_sentry_long",
		slot = "handguard",
		fits = { SENTRY },
		slots = { RAIL_TOP, RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		conflicts = { "gas_tall", "barrel_short", "rail_ext" },
		recoil = -0.04,
		ergonomics = -2,
		length = 1.4,
	},
	{
		id = "hg_heavy_std",
		slot = "handguard",
		fits = { HEAVY },
		slots = { RAIL_BOTTOM, RAIL_RIGHT, EXTENSION },
		length = 1.12,
	},
	{
		id = "hg_heavy_long",
		slot = "handguard",
		fits = { HEAVY },
		slots = { RAIL_TOP, RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		conflicts = { "barrel_short", "rail_ext" },
		recoil = -0.04,
		ergonomics = -2,
		length = 1.55,
	},
	{
		-- Bolt-on rail section (handguard extension slot, or the M12's forend).
		id = "rail_ext_long",
		slot = "rail_ext",
		tags = { "rail_ext" },
		slots = { slot("rail_bottom", { "foregrip" }), RAIL_LEFT },
		conflicts = { "barrel_short" },
		recoil = -0.04,
		ergonomics = 3,
		length = 0.45,
	},
	---------------------------------------------------------------- foregrips (one per weapon)
	{
		id = "grip_vert_post",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.07,
		ergonomics = 3,
	},
	{
		id = "grip_angle_fin",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.02,
		ergonomics = 6,
		adsTime = -0.08,
	},
	---------------------------------------------------------------- pistol grips
	{
		id = "pg_sentry_std",
		slot = "pistolgrip",
		fits = SENTRY_BOTH,
	},
	{
		id = "pg_sentry_ergo",
		slot = "pistolgrip",
		fits = SENTRY_BOTH,
		ergonomics = 5,
	},
	{
		id = "pg_sentry_vert",
		slot = "pistolgrip",
		fits = SENTRY_BOTH,
		recoil = -0.01,
		ergonomics = 2,
		adsTime = -0.03,
	},
	---------------------------------------------------------------- stocks and pads
	{
		id = "stock_sentry_std",
		slot = "stock",
		fits = SENTRY_BOTH,
		slots = { BUTTPAD },
	},
	{
		id = "stock_longrun_prec",
		slot = "stock",
		fits = SENTRY_BOTH,
		slots = { BUTTPAD },
	},
	{
		id = "stock_k45_fold",
		slot = "stock",
		fits = { "k45_bramble" },
	},
	{
		id = "stock_m12_std",
		slot = "stock",
		fits = { "m12_harrow" },
		slots = { BUTTPAD },
	},
	{
		id = "stock_light_wire",
		slot = "stock",
		fits = { "k45_bramble", SENTRY, "m12_harrow" },
		recoil = -0.07,
		ergonomics = 7,
		adsTime = -0.05,
	},
	{
		id = "stock_heavy_brace",
		slot = "stock",
		fits = { SENTRY, HEAVY, "m12_harrow", "b338_ridge" },
		slots = { BUTTPAD },
		recoil = -0.18,
		ergonomics = -6,
		adsTime = 0.04,
	},
	{
		id = "pad_thick_gel",
		slot = "buttpad",
		recoil = -0.04,
		ergonomics = -1,
	},
	{
		id = "pad_slim",
		slot = "buttpad",
		recoil = -0.01,
		ergonomics = 1,
	},
	---------------------------------------------------------------- charging handles
	{
		id = "ch_sentry_std",
		slot = "charging",
		fits = SENTRY_BOTH,
	},
	{
		-- Big latch: quicker hands on the gun (ergonomics also speeds malfunction fixes).
		id = "ch_sentry_ext",
		slot = "charging",
		fits = SENTRY_BOTH,
		ergonomics = 3,
	},
	---------------------------------------------------------------- tactical devices
	{
		id = "tac_light",
		slot = "tactical",
		ergonomics = -1,
		light = true,
	},
	{
		id = "tac_laser",
		slot = "tactical",
		ergonomics = -1,
		adsTime = -0.02,
		laser = true,
	},
}

-- Freeze everything once; arrays may be shared between entries.
local function freeze(t: any)
	if type(t) == "table" and not table.isfrozen(t) then
		for _, v in t do
			freeze(v)
		end
		table.freeze(t)
	end
end
freeze(list)

return list
