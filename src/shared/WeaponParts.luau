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

-- Batch 3 platforms. The Halberg & Ness modular rifles come in a light (5.56)
-- and a heavy receiver (7.62 / 6.5); the Draxen Werk piston rifles carry their
-- barrel, handguard and charging handle on a swappable upper receiver; both
-- Kessmark KX carbines (5.56 and .300) share one receiver and its furniture.
local HN_LIGHT = "hn_light_platform"
local HN_HEAVY = "hn_heavy_platform"
local HN_BOTH = { HN_LIGHT, HN_HEAVY }
local DK556 = "dk556_platform"
local DK762 = "dk762_platform"
local KX = "kx_platform"
local DG55 = "dg55_platform"
local KR55 = "kr55_platform"
local VS9 = "vs9_platform"
-- AR-pattern uppers: they all take the same charging handles.
local AR_UPPERS = { SENTRY, HEAVY, DK556, DK762 }

-- Varnhold furniture: the VK rifles share most parts; the VS-12 shotgun and
-- the VS-9 take the same grips, stocks and dust covers.
local VK = "vk_platform"
local VK_FAMILY = { VK, "vs12_platform", VS9, "vku_platform" }

local function join(...: { string }): { string }
	local out: { string } = {}
	for _, list in { ... } do
		for _, id in list do
			table.insert(out, id)
		end
	end
	return out
end

-- Weapon groups for optics (matched against the weapon, so mounts carry them over).
local PISTOL_DOT = {
	"p9_warden",
	"p9c_ember",
	"k45p_thorn",
	"hn57_wisp",
	"kp18_kestrel",
	"r357_lantern",
	"bg9_gallant",
	"dp45_rampart",
}
local CLOSE_RANGE = {
	"k45_bramble",
	"t9_hornet",
	"pp9_sable",
	"pdw57_gale",
	"m12_harrow",
	"vs12_brute",
	"dk46_wasp",
	"vp9_ferret",
	"km9_viper",
	"vs21_lynx",
	"cs12_drover",
}
local RIFLE_GROUP = {
	"ar556_sentry",
	"sr308_longrun",
	"vk74_stray",
	"vk47_bastion",
	"dg556_falke",
	"dw308_talon",
	"vs9_hush",
	"vd54_steppe",
	"lmg556_anvil",
	"vp54_thresher",
	"hn556_lance",
	"hn762_halberd",
	"hn65_pike",
	"dk556_osprey",
	"dk762_gyr",
	"dg55_harrier",
	"kx556_vigil",
	"kx300_vigil",
	"kr55_tannen",
	"br556_corsair",
	"cb556_bulwark",
	"vk556_marten",
	"vk74k_spur",
	"vku74_cinder",
	"vs9m_murmur",
	"vd54b_bittern",
}
local BOLT_GROUP = { "b338_ridge", "vm91_ploughman", "hn308_vantage" }
local CQB = join(CLOSE_RANGE, RIFLE_GROUP)
local RIFLES = join({ "k45_bramble", "t9_hornet", "pp9_sable", "pdw57_gale", "dk46_wasp" }, RIFLE_GROUP)
local SCOPED = join(RIFLE_GROUP, BOLT_GROUP)
local MARKSMAN = join({
	"sr308_longrun",
	"dw308_talon",
	"vd54_steppe",
	"hn762_halberd",
	"hn65_pike",
	"dk762_gyr",
	"vd54b_bittern",
	"vs9m_murmur",
}, BOLT_GROUP)
-- Weapons and parts a picatinny riser can sit on.
local MOUNT_FITS = join(
	{ SENTRY, HEAVY, "dc_vk_rail", "dc_vk_hinge", "gt_vk_rail", "hg_vk_chassis" },
	CLOSE_RANGE,
	RIFLE_GROUP
)
-- AR-pattern grips and buffer-tube stocks also fit the chassis stocks and the VK tube adapter.
local AR_GRIP_FITS =
	{ SENTRY, HEAVY, "stock_vm91_chassis", "stock_vantage_chassis", HN_LIGHT, HN_HEAVY, DK556, DK762, KX }
local BUFFER_TUBE = { SENTRY, HEAVY, "stock_vk_adapter", DK556, DK762 }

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
local RAIL_BOTTOM: SlotDef = slot("rail_bottom", { "foregrip", "bipod" })
local RAIL_LEFT: SlotDef = slot("rail_left", { "tactical" })
local RAIL_RIGHT: SlotDef = slot("rail_right", { "tactical" })
local EXTENSION: SlotDef = slot("extension", { "rail_ext" })
local BUTTPAD: SlotDef = slot("buttpad", { "buttpad" })
-- slotted handguards take rail segments, which carry the grip or device.
local MLOK_BOTTOM: SlotDef = slot("mlok_bottom", { "rail_seg" })
local MLOK_LEFT: SlotDef = slot("mlok_left", { "rail_seg" })
local MLOK_RIGHT: SlotDef = slot("mlok_right", { "rail_seg" })
-- Behind a 1x sight: a flip magnifier (batch 3).
local MAGNIFIER: SlotDef = slot("magnifier", { "magnifier" })
-- On a light or laser: a remote pressure switch (batch 3).
local SWITCH: SlotDef = slot("switch", { "switch" })

local list: { ModDef } = {
	---------------------------------------------------------------- optics
	-- FOV follows 2 * atan(tan(35 deg) / magnification) from a 70 deg view.
	{
		id = "optic_rd_pip",
		slot = "optic",
		tags = { "mini_dot" },
		fits = join(PISTOL_DOT, CQB),
		ergonomics = -1,
		magnification = 1,
		reticle = "dot",
		adsFov = 58,
	},
	{
		id = "optic_holo_box",
		slot = "optic",
		fits = CQB,
		slots = { MAGNIFIER },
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
		fits = { SENTRY, HEAVY, "k45_bramble", DK556, DK762 },
	},
	{
		id = "irons_p9",
		slot = "irons",
		fits = { "p9_warden", "p9c_ember" },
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
		fits = MOUNT_FITS,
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
		fits = AR_GRIP_FITS,
	},
	{
		id = "pg_sentry_ergo",
		slot = "pistolgrip",
		fits = AR_GRIP_FITS,
		ergonomics = 5,
	},
	{
		id = "pg_sentry_vert",
		slot = "pistolgrip",
		fits = AR_GRIP_FITS,
		recoil = -0.01,
		ergonomics = 2,
		adsTime = -0.03,
	},
	---------------------------------------------------------------- stocks and pads
	{
		id = "stock_sentry_std",
		slot = "stock",
		fits = BUFFER_TUBE,
		tags = { "buffer_tube" },
		slots = { BUTTPAD },
	},
	{
		id = "stock_longrun_prec",
		slot = "stock",
		fits = BUFFER_TUBE,
		tags = { "buffer_tube" },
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
		fits = { "k45_bramble", SENTRY, "m12_harrow", "stock_vk_adapter" },
		tags = { "buffer_tube" },
		recoil = -0.07,
		ergonomics = 7,
		adsTime = -0.05,
	},
	{
		id = "stock_heavy_brace",
		slot = "stock",
		fits = { SENTRY, HEAVY, "m12_harrow", "b338_ridge", "stock_vk_adapter" },
		tags = { "buffer_tube" },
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
		fits = AR_UPPERS,
	},
	{
		-- Big latch: quicker hands on the gun (ergonomics also speeds malfunction fixes).
		id = "ch_sentry_ext",
		slot = "charging",
		fits = AR_UPPERS,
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
	---------------------------------------------------------------- batch 2 starts here
	---------------------------------------------------------------- optics
	{
		-- Gale PDW factory ring sight: a 1x ring with a dot. Neutral.
		id = "optic_gale_ring",
		slot = "optic",
		fits = { "pdw57_gale" },
		magnification = 1,
		reticle = "dot",
		adsFov = 58,
	},
	{
		id = "optic_dot_tube",
		slot = "optic",
		fits = CQB,
		slots = { MAGNIFIER },
		ergonomics = -2,
		adsTime = 0.01,
		magnification = 1,
		reticle = "dot",
		adsFov = 57,
	},
	{
		-- Enclosed micro dot: fits handguns and piggyback slots, a little heavier.
		id = "optic_dot_closed",
		slot = "optic",
		tags = { "mini_dot" },
		ergonomics = -1,
		magnification = 1,
		reticle = "dot",
		adsFov = 60,
	},
	{
		id = "optic_holo_mini",
		slot = "optic",
		fits = CQB,
		slots = { MAGNIFIER },
		ergonomics = -1,
		adsTime = 0.01,
		magnification = 1,
		reticle = "holo",
		adsFov = 56,
	},
	{
		-- Eastern reflex sight with a chevron.
		id = "optic_reflex_rook",
		slot = "optic",
		fits = CQB,
		ergonomics = -2,
		adsTime = 0.01,
		magnification = 1,
		reticle = "chevron",
		adsFov = 56,
	},
	{
		id = "optic_3x_prism",
		slot = "optic",
		fits = RIFLES,
		ergonomics = -4,
		adsTime = 0.07,
		magnification = 3,
		reticle = "chevron",
		adsFov = 26,
	},
	{
		-- Eastern 4x combat scope with a rangefinder reticle.
		id = "optic_4x_sentinel",
		slot = "optic",
		fits = SCOPED,
		ergonomics = -6,
		adsTime = 0.1,
		magnification = 4,
		reticle = "chevron",
		adsFov = 20,
	},
	{
		id = "optic_6x_ranger",
		slot = "optic",
		fits = SCOPED,
		slots = { piggyback("piggyback") },
		ergonomics = -7,
		adsTime = 0.12,
		magnification = 6,
		reticle = "mil",
		adsFov = 13,
	},
	{
		id = "optic_10x_longwatch",
		slot = "optic",
		fits = MARKSMAN,
		slots = { piggyback("piggyback") },
		ergonomics = -10,
		adsTime = 0.17,
		magnification = 10,
		reticle = "mil",
		adsFov = 8,
	},
	---------------------------------------------------------------- iron sights (factory, neutral)
	{ id = "irons_k45p", slot = "irons", fits = { "k45p_thorn" } },
	{ id = "irons_r357", slot = "irons", fits = { "r357_lantern" } },
	{ id = "irons_kp18", slot = "irons", fits = { "kp18_kestrel" } },
	{ id = "irons_hn57", slot = "irons", fits = { "hn57_wisp" } },
	{ id = "irons_hornet_drum", slot = "irons", fits = { "t9_hornet" } },
	{
		-- Tangent rear sight and hooded post: every Varnhold gun.
		id = "irons_vk_tangent",
		slot = "irons",
		fits = { VK, "vs12_brute", "vs9_hush", "pp9_sable", "vd54_steppe", "vs9m_murmur" },
	},
	{ id = "irons_falke_flip", slot = "irons", tags = { "folding" }, fits = { "dg556_falke" } },
	{ id = "irons_talon_drum", slot = "irons", fits = { "dw308_talon" } },
	{ id = "irons_vm91", slot = "irons", fits = { "vm91_ploughman" } },
	{ id = "irons_anvil", slot = "irons", fits = { "lmg556_anvil" } },
	{ id = "irons_vp54", slot = "irons", fits = { "vp54_thresher" } },
	---------------------------------------------------------------- mounts
	{
		-- Side dovetail mount with a short top rail.
		id = "mount_dovetail_low",
		slot = "mount",
		tags = { "dovetail" },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
	},
	{
		-- Quick-detach dovetail with a long rail: optic plus a backup dot.
		id = "mount_dovetail_rail",
		slot = "mount",
		tags = { "dovetail" },
		slots = { slot("optic", { "optic" }), piggyback("piggyback") },
		ergonomics = -2,
		adsTime = 0.01,
	},
	{
		-- Tall cantilever: pushes the sight forward and up for a heads-up stance.
		id = "mount_cantilever",
		slot = "mount",
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
		adsTime = -0.02,
	},
	{
		id = "mount_riser_tall",
		slot = "mount",
		fits = MOUNT_FITS,
		slots = { slot("optic", { "optic" }) },
		ergonomics = -2,
		adsTime = -0.03,
	},
	{
		-- The Hornet has no rail: optics go on this claw mount.
		id = "mount_claw_hornet",
		slot = "mount",
		tags = { "hornet_claw" },
		fits = { "t9_hornet" },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
	},
	{
		id = "mount_vm91_side",
		slot = "mount",
		tags = { "vm91_scope" },
		fits = { "vm91_ploughman" },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -2,
	},
	{
		-- Scout rail over the barrel: long eye relief, faster on target.
		id = "mount_vm91_scout",
		slot = "mount",
		tags = { "vm91_scope" },
		fits = { "vm91_ploughman" },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
		adsTime = -0.04,
	},
	---------------------------------------------------------------- dust covers and gas tubes (Varnhold)
	{ id = "dc_vk_std", slot = "dustcover", fits = VK_FAMILY },
	{
		id = "dc_vk_rail",
		slot = "dustcover",
		fits = VK_FAMILY,
		slots = { slot("rail_top", { "optic", "mount" }) },
		ergonomics = -1,
	},
	{
		-- Hinged rail cover: holds zero better, costs a little more weight.
		id = "dc_vk_hinge",
		slot = "dustcover",
		fits = VK_FAMILY,
		slots = { slot("rail_top", { "optic", "mount" }) },
		ergonomics = -2,
		spread = -0.03,
	},
	{ id = "gt_vk_std", slot = "gastube", fits = { VK } },
	{
		id = "gt_vk_rail",
		slot = "gastube",
		fits = { VK },
		slots = { slot("rail_top", { "optic", "mount", "tactical" }) },
		ergonomics = -1,
	},
	---------------------------------------------------------------- muzzle devices
	{ id = "brake_vk74", slot = "muzzle", tags = { "thread_545" }, fits = { "vk74_stray" } },
	{ id = "fh_vk47_slant", slot = "muzzle", tags = { "thread_762x39" }, fits = { "vk47_bastion" } },
	{ id = "fh_talon", slot = "muzzle", tags = { "thread_308" }, fits = { "dw308_talon" } },
	{ id = "fh_vd54", slot = "muzzle", tags = { "thread_54" }, fits = { "vd54_steppe" } },
	{
		id = "fh_vp54",
		slot = "muzzle",
		tags = { "thread_54" },
		fits = { "barrel_vp54_std", "barrel_vp54_short" },
	},
	{
		id = "brake_545_shield",
		slot = "muzzle",
		tags = { "thread_545" },
		recoil = -0.15,
		ergonomics = -2,
		loudness = 1.15,
	},
	{
		id = "comp_vk_vane",
		slot = "muzzle",
		tags = { "thread_545", "thread_762x39" },
		recoil = -0.11,
		ergonomics = -1,
		loudness = 1.1,
	},
	{
		id = "brake_308_tri",
		slot = "muzzle",
		tags = { "thread_308" },
		recoil = -0.16,
		ergonomics = -3,
		loudness = 1.2,
	},
	{
		id = "comp_54_ridge",
		slot = "muzzle",
		tags = { "thread_54" },
		recoil = -0.12,
		ergonomics = -2,
		loudness = 1.1,
	},
	{
		id = "fh_57_cone",
		slot = "muzzle",
		tags = { "thread_57" },
		recoil = -0.03,
		ergonomics = -1,
		flashHider = true,
	},
	{
		id = "supp_545",
		slot = "muzzle",
		tags = { "thread_545" },
		recoil = -0.08,
		ergonomics = -6,
		adsTime = 0.03,
		loudness = 0.33,
		velocity = 0.01,
		flashHider = true,
	},
	{
		id = "supp_762x39",
		slot = "muzzle",
		tags = { "thread_762x39" },
		recoil = -0.09,
		ergonomics = -7,
		adsTime = 0.03,
		loudness = 0.34,
		velocity = 0.01,
		flashHider = true,
	},
	{
		id = "supp_54",
		slot = "muzzle",
		tags = { "thread_54" },
		recoil = -0.1,
		ergonomics = -9,
		adsTime = 0.05,
		loudness = 0.36,
		velocity = 0.01,
		flashHider = true,
	},
	{
		id = "supp_57",
		slot = "muzzle",
		tags = { "thread_57" },
		recoil = -0.05,
		ergonomics = -3,
		adsTime = 0.02,
		loudness = 0.28,
		flashHider = true,
	},
	{
		id = "supp_12",
		slot = "muzzle",
		tags = { "thread_12" },
		recoil = -0.08,
		ergonomics = -9,
		adsTime = 0.05,
		loudness = 0.45,
		flashHider = true,
	},
	{
		-- Tight choke: pellets stay together further out.
		id = "choke_12_full",
		slot = "muzzle",
		tags = { "thread_12" },
		ergonomics = -1,
		spread = -0.2,
	},
	{
		id = "brake_12_port",
		slot = "muzzle",
		tags = { "thread_12" },
		recoil = -0.12,
		ergonomics = -2,
		loudness = 1.1,
	},
	{
		-- Quick-detach hub: thread it on, then a QD can locks on in a second.
		id = "adapter_qd_hub",
		slot = "muzzle",
		tags = { "thread_556", "thread_545", "thread_762x39", "thread_308" },
		slots = { slot("muzzle", { "muzzle" }, { "qd_hub" }) },
		ergonomics = -1,
		recoil = -0.02,
	},
	{
		id = "supp_qd_hub",
		slot = "muzzle",
		tags = { "qd_hub" },
		recoil = -0.09,
		ergonomics = -6,
		adsTime = 0.03,
		loudness = 0.3,
		velocity = 0.01,
		flashHider = true,
	},
	---------------------------------------------------------------- barrels
	{ id = "barrel_p9c_std", slot = "barrel", fits = { "p9c_ember" }, length = 0.62 },
	{
		id = "barrel_p9c_thread",
		slot = "barrel",
		fits = { "p9c_ember" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_9" }) },
		ergonomics = -1,
		velocity = 0.02,
		length = 0.72,
	},
	{ id = "barrel_k45p_std", slot = "barrel", fits = { "k45p_thorn" }, length = 0.8 },
	{
		id = "barrel_k45p_thread",
		slot = "barrel",
		fits = { "k45p_thorn" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_45" }) },
		ergonomics = -1,
		velocity = 0.02,
		length = 0.9,
	},
	{ id = "barrel_hn57_std", slot = "barrel", fits = { "hn57_wisp" }, length = 0.75 },
	{
		id = "barrel_hn57_thread",
		slot = "barrel",
		fits = { "hn57_wisp" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_57" }) },
		ergonomics = -1,
		velocity = 0.02,
		length = 0.85,
	},
	{ id = "barrel_r357_4", slot = "barrel", fits = { "r357_lantern" }, length = 0.7 },
	{
		id = "barrel_r357_25",
		slot = "barrel",
		fits = { "r357_lantern" },
		tags = { "barrel_short" },
		recoil = 0.1,
		ergonomics = 6,
		adsTime = -0.05,
		velocity = -0.08,
		spread = 0.1,
		length = 0.45,
	},
	{
		-- Long barrel with a top rail for a small dot.
		id = "barrel_r357_6",
		slot = "barrel",
		fits = { "r357_lantern" },
		slots = { slot("optic", { "optic" }, { "mini_dot" }) },
		recoil = -0.08,
		ergonomics = -4,
		adsTime = 0.03,
		velocity = 0.05,
		spread = -0.1,
		length = 1.05,
	},
	{
		id = "barrel_falke_16",
		slot = "barrel",
		fits = { "dg556_falke" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 1.4,
	},
	{
		id = "barrel_falke_12",
		slot = "barrel",
		fits = { "dg556_falke" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.05,
		ergonomics = 5,
		adsTime = -0.03,
		loudness = 1.15,
		velocity = -0.07,
		spread = 0.07,
		length = 1.05,
	},
	{
		id = "barrel_falke_20",
		slot = "barrel",
		fits = { "dg556_falke" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = -0.04,
		ergonomics = -5,
		adsTime = 0.03,
		loudness = 0.95,
		velocity = 0.06,
		spread = -0.12,
		length = 1.8,
	},
	{
		id = "barrel_vantage_22",
		slot = "barrel",
		fits = { "hn308_vantage" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		length = 2.2,
	},
	{
		id = "barrel_vantage_16",
		slot = "barrel",
		fits = { "hn308_vantage" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = 0.06,
		ergonomics = 6,
		adsTime = -0.04,
		loudness = 1.1,
		velocity = -0.08,
		spread = 0.1,
		length = 1.6,
	},
	{
		id = "barrel_vantage_26",
		slot = "barrel",
		fits = { "hn308_vantage" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = -0.04,
		ergonomics = -5,
		adsTime = 0.04,
		velocity = 0.06,
		spread = -0.15,
		length = 2.6,
	},
	{
		id = "barrel_anvil_std",
		slot = "barrel",
		fits = { "lmg556_anvil" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 1.75,
	},
	{
		-- Para barrel: shorter and handier, louder and less accurate.
		id = "barrel_anvil_para",
		slot = "barrel",
		fits = { "lmg556_anvil" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.05,
		ergonomics = 7,
		adsTime = -0.06,
		loudness = 1.15,
		velocity = -0.07,
		spread = 0.08,
		length = 1.25,
	},
	{
		id = "barrel_vp54_std",
		slot = "barrel",
		fits = { "vp54_thresher" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_54" }) },
		length = 2.1,
	},
	{
		id = "barrel_vp54_short",
		slot = "barrel",
		fits = { "vp54_thresher" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_54" }) },
		recoil = 0.06,
		ergonomics = 6,
		adsTime = -0.05,
		loudness = 1.15,
		velocity = -0.08,
		spread = 0.1,
		length = 1.55,
	},
	{ id = "barrel_b20_28", slot = "barrel", fits = { "b20_coach" }, length = 2.4 },
	{
		-- Sawn-off: a handful of buckshot at arm's length.
		id = "barrel_b20_sawn",
		slot = "barrel",
		fits = { "b20_coach" },
		tags = { "barrel_short" },
		recoil = 0.12,
		ergonomics = 10,
		adsTime = -0.1,
		velocity = -0.1,
		spread = 0.3,
		length = 1.1,
	},
	---------------------------------------------------------------- handguards
	{
		-- slotted free float: three rail-segment slots and a top rail.
		id = "hg_sentry_mlok",
		slot = "handguard",
		fits = { SENTRY },
		slots = { RAIL_TOP, MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		conflicts = { "gas_tall", "barrel_short", "rail_ext" },
		recoil = -0.03,
		ergonomics = 1,
		length = 1.35,
	},
	{
		id = "hg_heavy_mlok",
		slot = "handguard",
		fits = { HEAVY },
		slots = { RAIL_TOP, MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		conflicts = { "barrel_short", "rail_ext" },
		recoil = -0.03,
		ergonomics = 1,
		length = 1.5,
	},
	{ id = "hg_hornet_slim", slot = "handguard", fits = { "t9_hornet" }, length = 0.55 },
	{
		id = "hg_hornet_rail",
		slot = "handguard",
		fits = { "t9_hornet" },
		slots = { RAIL_BOTTOM, RAIL_RIGHT },
		ergonomics = -1,
		length = 0.6,
	},
	{
		-- Wide forend with a built-in light switch pad.
		id = "hg_hornet_wide",
		slot = "handguard",
		fits = { "t9_hornet" },
		slots = { RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.03,
		ergonomics = 2,
		length = 0.6,
	},
	{ id = "hg_vk_poly", slot = "handguard", fits = { VK }, length = 0.6 },
	{ id = "hg_vk_wood", slot = "handguard", fits = { VK }, length = 0.6 },
	{
		id = "hg_vk_quad",
		slot = "handguard",
		fits = { VK },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.02,
		ergonomics = -2,
		length = 0.62,
	},
	{
		id = "hg_vk_mlok",
		slot = "handguard",
		fits = { VK },
		slots = { MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		recoil = -0.03,
		ergonomics = 2,
		length = 0.7,
	},
	{ id = "hg_vs12_std", slot = "handguard", fits = { "vs12_brute" }, length = 0.62 },
	{
		id = "hg_vs12_rail",
		slot = "handguard",
		fits = { "vs12_brute" },
		slots = { RAIL_BOTTOM, RAIL_RIGHT },
		recoil = -0.03,
		ergonomics = -1,
		length = 0.68,
	},
	{ id = "hg_vs9_std", slot = "handguard", fits = { VS9 }, length = 0.55 },
	{
		id = "hg_vs9_rail",
		slot = "handguard",
		fits = { VS9 },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.03,
		ergonomics = 1,
		length = 0.6,
	},
	{ id = "hg_talon_std", slot = "handguard", fits = { "dw308_talon" }, length = 0.85 },
	{
		id = "hg_talon_rail",
		slot = "handguard",
		fits = { "dw308_talon" },
		slots = { RAIL_TOP, RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.04,
		ergonomics = -2,
		length = 1.0,
	},
	{ id = "hg_vd54_wood", slot = "handguard", fits = { "vd54_steppe" }, length = 0.75 },
	{
		id = "hg_vd54_rail",
		slot = "handguard",
		fits = { "vd54_steppe" },
		slots = { RAIL_BOTTOM, RAIL_RIGHT },
		recoil = -0.03,
		ergonomics = -1,
		length = 0.8,
	},
	{ id = "hg_anvil_std", slot = "handguard", fits = { "lmg556_anvil" }, length = 0.7 },
	{
		id = "hg_anvil_rail",
		slot = "handguard",
		fits = { "lmg556_anvil" },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.03,
		ergonomics = 2,
		length = 0.75,
	},
	---------------------------------------------------------------- rail segments (slotted)
	{
		id = "rail_seg_short",
		slot = "rail_seg",
		slots = { slot("rail", { "foregrip", "tactical" }) },
		ergonomics = -1,
		length = 0.25,
	},
	{
		id = "rail_seg_long",
		slot = "rail_seg",
		slots = { slot("rail", { "foregrip", "tactical", "bipod" }) },
		ergonomics = -1,
		recoil = -0.01,
		length = 0.45,
	},
	{
		-- Angled 45-degree segment: a light or laser without blocking the grip hand.
		id = "rail_seg_angled",
		slot = "rail_seg",
		slots = { slot("rail", { "tactical" }) },
		ergonomics = 0,
		length = 0.2,
	},
	---------------------------------------------------------------- foregrips and bipods
	{
		id = "grip_stubby",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.04,
		ergonomics = 5,
		adsTime = -0.03,
	},
	{
		id = "grip_vert_long",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.09,
		ergonomics = 1,
		adsTime = 0.02,
	},
	{
		id = "grip_handstop",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.02,
		ergonomics = 5,
		adsTime = -0.05,
	},
	{
		id = "grip_angle_short",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.03,
		ergonomics = 4,
		adsTime = -0.06,
	},
	{
		-- Grip with fold-out legs: a foregrip and a little bipod in one.
		id = "grip_pod",
		slot = "foregrip",
		tags = { "foregrip", "bipod" },
		conflicts = { "foregrip", "bipod" },
		recoil = -0.06,
		ergonomics = -1,
	},
	{
		id = "bipod_anvil",
		slot = "bipod",
		tags = { "bipod" },
		conflicts = { "bipod" },
		fits = { "lmg556_anvil" },
	},
	{
		id = "bipod_vp54",
		slot = "bipod",
		tags = { "bipod" },
		conflicts = { "bipod" },
		fits = { "vp54_thresher" },
	},
	{
		id = "bipod_strider",
		slot = "bipod",
		tags = { "bipod" },
		conflicts = { "bipod" },
		recoil = -0.05,
		ergonomics = -3,
		adsTime = 0.03,
	},
	---------------------------------------------------------------- pistol grips
	{
		id = "pg_sentry_skel",
		slot = "pistolgrip",
		fits = AR_GRIP_FITS,
		ergonomics = 7,
		recoil = 0.01,
	},
	{ id = "pg_vk_std", slot = "pistolgrip", fits = VK_FAMILY },
	{
		id = "pg_vk_ergo",
		slot = "pistolgrip",
		fits = VK_FAMILY,
		ergonomics = 5,
	},
	{
		id = "pg_vk_rubber",
		slot = "pistolgrip",
		fits = VK_FAMILY,
		recoil = -0.02,
		ergonomics = 3,
	},
	{ id = "pg_talon_std", slot = "pistolgrip", fits = { "dw308_talon" } },
	{
		id = "pg_talon_ergo",
		slot = "pistolgrip",
		fits = { "dw308_talon" },
		ergonomics = 5,
	},
	{ id = "pg_r357_wood", slot = "pistolgrip", fits = { "r357_lantern" } },
	{
		id = "pg_r357_rubber",
		slot = "pistolgrip",
		fits = { "r357_lantern" },
		recoil = -0.07,
		ergonomics = 2,
	},
	{
		id = "pg_r357_target",
		slot = "pistolgrip",
		fits = { "r357_lantern" },
		recoil = -0.03,
		ergonomics = 5,
		adsTime = -0.03,
	},
	---------------------------------------------------------------- stocks
	{
		id = "stock_sentry_mod",
		slot = "stock",
		fits = BUFFER_TUBE,
		tags = { "buffer_tube" },
		slots = { BUTTPAD },
		recoil = -0.1,
		ergonomics = 2,
	},
	{
		-- Collapsed PDW stock: very short, very handy, kicks more.
		id = "stock_sentry_pdw",
		slot = "stock",
		fits = BUFFER_TUBE,
		tags = { "buffer_tube" },
		recoil = -0.03,
		ergonomics = 8,
		adsTime = -0.06,
	},
	{
		-- Tube adapter: lets a Varnhold gun take any buffer-tube stock.
		id = "stock_vk_adapter",
		slot = "stock",
		fits = VK_FAMILY,
		slots = { slot("stock", { "stock" }, { "buffer_tube" }) },
		ergonomics = -1,
	},
	{ id = "stock_vk_poly", slot = "stock", fits = VK_FAMILY, slots = { BUTTPAD } },
	{ id = "stock_vk_wood", slot = "stock", fits = { VK }, slots = { BUTTPAD } },
	{
		id = "stock_vk_fold",
		slot = "stock",
		fits = VK_FAMILY,
		recoil = -0.03,
		ergonomics = 5,
		adsTime = -0.03,
	},
	{
		id = "stock_vk_crest",
		slot = "stock",
		fits = VK_FAMILY,
		slots = { BUTTPAD },
		recoil = -0.12,
		ergonomics = 1,
	},
	{ id = "stock_hornet_fixed", slot = "stock", fits = { "t9_hornet" } },
	{
		id = "stock_hornet_retract",
		slot = "stock",
		fits = { "t9_hornet" },
		recoil = 0.05,
		ergonomics = 7,
		adsTime = -0.04,
	},
	{ id = "stock_pp9_fold", slot = "stock", fits = { "pp9_sable" } },
	{
		id = "stock_kp18_wire",
		slot = "stock",
		fits = { "kp18_kestrel" },
		recoil = -0.25,
		ergonomics = -6,
		adsTime = 0.04,
	},
	{ id = "stock_vs9_skel", slot = "stock", fits = { "vs9_hush" } },
	{ id = "stock_talon_fixed", slot = "stock", fits = { "dw308_talon" }, slots = { BUTTPAD } },
	{
		id = "stock_talon_retract",
		slot = "stock",
		fits = { "dw308_talon" },
		recoil = 0.04,
		ergonomics = 6,
		adsTime = -0.04,
	},
	{
		id = "stock_talon_prec",
		slot = "stock",
		fits = { "dw308_talon" },
		slots = { BUTTPAD },
		recoil = -0.1,
		ergonomics = -3,
		spread = -0.05,
	},
	{ id = "stock_vd54_thumb", slot = "stock", fits = { "vd54_steppe" }, slots = { BUTTPAD } },
	{
		id = "stock_vd54_fold",
		slot = "stock",
		fits = { "vd54_steppe" },
		recoil = 0.03,
		ergonomics = 6,
		adsTime = -0.04,
	},
	{ id = "stock_vm91_wood", slot = "stock", fits = { "vm91_ploughman" } },
	{
		-- Chassis: rails, an AR grip, a pad and a bipod point on the old action.
		id = "stock_vm91_chassis",
		slot = "stock",
		fits = { "vm91_ploughman" },
		slots = {
			required("pistolgrip", { "pistolgrip" }),
			BUTTPAD,
			slot("rail_bottom", { "foregrip", "bipod" }),
		},
		recoil = -0.12,
		ergonomics = 6,
		spread = -0.05,
	},
	{ id = "stock_vantage_hunt", slot = "stock", fits = { "hn308_vantage" }, slots = { BUTTPAD } },
	{
		id = "stock_vantage_chassis",
		slot = "stock",
		fits = { "hn308_vantage" },
		slots = {
			required("pistolgrip", { "pistolgrip" }),
			BUTTPAD,
			slot("rail_bottom", { "foregrip", "bipod" }),
			slot("rail_left", { "tactical" }),
		},
		recoil = -0.1,
		ergonomics = 5,
		spread = -0.06,
	},
	{ id = "stock_anvil_fixed", slot = "stock", fits = { "lmg556_anvil" } },
	{
		id = "stock_anvil_collapse",
		slot = "stock",
		fits = { "lmg556_anvil" },
		recoil = 0.04,
		ergonomics = 6,
		adsTime = -0.05,
	},
	{ id = "stock_vp54_skel", slot = "stock", fits = { "vp54_thresher" } },
	{ id = "stock_b20_wood", slot = "stock", fits = { "b20_coach" } },
	{
		-- Cut-down pistol grip: tiny, nasty kick.
		id = "stock_b20_pistol",
		slot = "stock",
		fits = { "b20_coach" },
		recoil = 0.3,
		ergonomics = 10,
		adsTime = -0.1,
	},
	{
		id = "pad_recoil_pro",
		slot = "buttpad",
		recoil = -0.06,
		ergonomics = -2,
	},
	---------------------------------------------------------------- charging handles
	{
		id = "ch_sentry_ambi",
		slot = "charging",
		fits = AR_UPPERS,
		ergonomics = 5,
	},
	---------------------------------------------------------------- tactical devices
	{
		id = "tac_combo",
		slot = "tactical",
		ergonomics = -2,
		adsTime = -0.02,
		light = true,
		laser = true,
	},
	{
		id = "tac_light_compact",
		slot = "tactical",
		ergonomics = 0,
		light = true,
	},
	---------------------------------------------------------------- batch 3 starts here
	-- Factory parts (a weapon's defaultParts) are neutral, as above.
	---------------------------------------------------------------- upper receivers
	-- Draxen Werk DK uppers: swapping the upper takes its barrel, handguard and
	-- charging handle with it (a subtree must fit its new home).
	{
		id = "upper_dk556_std",
		slot = "upper",
		fits = { DK556 },
		platform = DK556,
		slots = {
			required("barrel", { "barrel" }),
			required("handguard", { "handguard" }),
			required("charging", { "charging" }),
		},
	},
	{
		-- Later upper: ambidextrous bolt release and a lighter forging.
		id = "upper_dk556_ambi",
		slot = "upper",
		fits = { DK556 },
		platform = DK556,
		slots = {
			required("barrel", { "barrel" }),
			required("handguard", { "handguard" }),
			required("charging", { "charging" }),
		},
		ergonomics = 3,
	},
	{
		id = "upper_dk762_std",
		slot = "upper",
		fits = { DK762 },
		platform = DK762,
		slots = {
			required("barrel", { "barrel" }),
			required("handguard", { "handguard" }),
			required("charging", { "charging" }),
		},
	},
	---------------------------------------------------------------- barrels
	{
		id = "barrel_hn556_14",
		slot = "barrel",
		fits = { "hn556_lance" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 1.45,
	},
	{
		id = "barrel_hn556_10",
		slot = "barrel",
		fits = { "hn556_lance" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.05,
		ergonomics = 5,
		adsTime = -0.03,
		loudness = 1.15,
		velocity = -0.07,
		spread = 0.06,
		length = 1.05,
	},
	{
		id = "barrel_hn762_16",
		slot = "barrel",
		fits = { "hn762_halberd" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		length = 1.7,
	},
	{
		id = "barrel_hn762_13",
		slot = "barrel",
		fits = { "hn762_halberd" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = 0.06,
		ergonomics = 4,
		adsTime = -0.02,
		loudness = 1.15,
		velocity = -0.08,
		spread = 0.08,
		length = 1.4,
	},
	{
		id = "barrel_hn762_20",
		slot = "barrel",
		fits = { "hn762_halberd" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = -0.04,
		ergonomics = -5,
		adsTime = 0.03,
		loudness = 0.95,
		velocity = 0.06,
		spread = -0.12,
		length = 2.1,
	},
	{
		id = "barrel_hn65_20",
		slot = "barrel",
		fits = { "hn65_pike" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		length = 2.1,
	},
	{
		id = "barrel_hn65_16",
		slot = "barrel",
		fits = { "hn65_pike" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = 0.05,
		ergonomics = 4,
		adsTime = -0.03,
		loudness = 1.1,
		velocity = -0.06,
		spread = 0.08,
		length = 1.7,
	},
	{
		id = "barrel_dk556_11",
		slot = "barrel",
		fits = { DK556 },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 1.2,
	},
	{
		id = "barrel_dk556_14",
		slot = "barrel",
		fits = { DK556 },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = -0.02,
		ergonomics = -3,
		adsTime = 0.02,
		loudness = 0.95,
		velocity = 0.05,
		spread = -0.06,
		length = 1.5,
	},
	{
		id = "barrel_dk556_10",
		slot = "barrel",
		fits = { DK556 },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.03,
		ergonomics = 3,
		adsTime = -0.01,
		loudness = 1.08,
		velocity = -0.03,
		spread = 0.03,
		length = 1.05,
	},
	{
		id = "barrel_dk762_16",
		slot = "barrel",
		fits = { DK762 },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		length = 1.75,
	},
	{
		id = "barrel_dk762_20",
		slot = "barrel",
		fits = { DK762 },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = -0.03,
		ergonomics = -4,
		adsTime = 0.03,
		loudness = 0.95,
		velocity = 0.05,
		spread = -0.1,
		length = 2.1,
	},
	{
		id = "barrel_dg55_18",
		slot = "barrel",
		fits = { DG55 },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 1.75,
	},
	{
		-- The short "K" barrel.
		id = "barrel_dg55_12",
		slot = "barrel",
		fits = { DG55 },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.05,
		ergonomics = 5,
		adsTime = -0.03,
		loudness = 1.15,
		velocity = -0.07,
		spread = 0.06,
		length = 1.2,
	},
	{
		id = "barrel_kx556_11",
		slot = "barrel",
		fits = { "kx556_vigil" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 1.2,
	},
	{
		-- Tiny barrel: a pocket rifle that is loud and loses a lot of speed.
		id = "barrel_kx556_55",
		slot = "barrel",
		fits = { "kx556_vigil" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.08,
		ergonomics = 7,
		adsTime = -0.05,
		loudness = 1.3,
		velocity = -0.18,
		spread = 0.12,
		length = 0.65,
	},
	{
		-- .300 barrels take .308-pitch muzzle devices and cans.
		id = "barrel_kx300_9",
		slot = "barrel",
		fits = { "kx300_vigil" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		length = 1.0,
	},
	{
		-- The .300 burns its powder early: a short barrel costs it little.
		id = "barrel_kx300_55",
		slot = "barrel",
		fits = { "kx300_vigil" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_308" }) },
		recoil = 0.05,
		ergonomics = 6,
		adsTime = -0.04,
		loudness = 1.1,
		velocity = -0.06,
		spread = 0.06,
		length = 0.65,
	},
	{
		id = "barrel_kr55_20",
		slot = "barrel",
		fits = { "kr55_tannen" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		length = 2.0,
	},
	{
		id = "barrel_kr55_9",
		slot = "barrel",
		fits = { "kr55_tannen" },
		tags = { "barrel_short" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_556" }) },
		recoil = 0.07,
		ergonomics = 7,
		adsTime = -0.05,
		loudness = 1.25,
		velocity = -0.14,
		spread = 0.1,
		length = 0.95,
	},
	{ id = "barrel_bg9_std", slot = "barrel", fits = { "bg9_gallant" }, length = 0.7 },
	{
		id = "barrel_bg9_thread",
		slot = "barrel",
		fits = { "bg9_gallant" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_9" }) },
		ergonomics = -1,
		velocity = 0.02,
		length = 0.8,
	},
	{ id = "barrel_dp45_std", slot = "barrel", fits = { "dp45_rampart" }, length = 0.75 },
	{
		id = "barrel_dp45_thread",
		slot = "barrel",
		fits = { "dp45_rampart" },
		slots = { slot("muzzle", { "muzzle" }, { "thread_45" }) },
		ergonomics = -1,
		velocity = 0.02,
		length = 0.85,
	},
	---------------------------------------------------------------- factory muzzle devices
	-- Each sits only on its own gun's barrels (or the gun itself).
	{
		id = "fh_hn556",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "barrel_hn556_14", "barrel_hn556_10" },
		flashHider = true,
	},
	{
		id = "fh_hn762",
		slot = "muzzle",
		tags = { "thread_308" },
		fits = { "barrel_hn762_16", "barrel_hn762_13", "barrel_hn762_20", "barrel_hn65_20", "barrel_hn65_16" },
		flashHider = true,
	},
	{
		id = "fh_dk556",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "barrel_dk556_11", "barrel_dk556_14", "barrel_dk556_10" },
		flashHider = true,
	},
	{
		id = "fh_dk762",
		slot = "muzzle",
		tags = { "thread_308" },
		fits = { "barrel_dk762_16", "barrel_dk762_20" },
		flashHider = true,
	},
	{
		id = "fh_dg55",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "barrel_dg55_18", "barrel_dg55_12" },
		flashHider = true,
	},
	{
		id = "fh_kx556",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "barrel_kx556_11", "barrel_kx556_55" },
		flashHider = true,
	},
	{
		id = "fh_kx300",
		slot = "muzzle",
		tags = { "thread_308" },
		fits = { "barrel_kx300_9", "barrel_kx300_55" },
		flashHider = true,
	},
	{
		id = "fh_kr55",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "barrel_kr55_20", "barrel_kr55_9" },
		flashHider = true,
	},
	{
		id = "fh_br556",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "br556_corsair" },
		flashHider = true,
	},
	{
		id = "fh_cb556",
		slot = "muzzle",
		tags = { "thread_556" },
		fits = { "cb556_bulwark" },
		flashHider = true,
	},
	{ id = "brake_vk556", slot = "muzzle", tags = { "thread_556" }, fits = { "vk556_marten" } },
	{ id = "brake_vk74k", slot = "muzzle", tags = { "thread_545" }, fits = { "vk74k_spur" } },
	{ id = "brake_vku", slot = "muzzle", tags = { "thread_545" }, fits = { "vku74_cinder" } },
	{ id = "brake_vd54b", slot = "muzzle", tags = { "thread_54" }, fits = { "vd54b_bittern" } },
	---------------------------------------------------------------- muzzle devices
	{
		id = "fh_556_prong",
		slot = "muzzle",
		tags = { "thread_556" },
		recoil = -0.01,
		flashHider = true,
	},
	{
		-- QD brake: kicks less, carries a quick-detach can.
		id = "brake_556_qd",
		slot = "muzzle",
		tags = { "thread_556" },
		slots = { slot("muzzle", { "muzzle" }, { "qd_hub" }) },
		recoil = -0.07,
		ergonomics = -1,
		loudness = 1.1,
	},
	{
		id = "supp_46",
		slot = "muzzle",
		tags = { "thread_46" },
		recoil = -0.05,
		ergonomics = -3,
		adsTime = 0.02,
		loudness = 0.3,
		velocity = -0.01,
		flashHider = true,
	},
	{
		-- Built for heavy subsonic .300; any .308-pitch muzzle takes it.
		id = "supp_300",
		slot = "muzzle",
		tags = { "thread_308" },
		recoil = -0.07,
		ergonomics = -5,
		adsTime = 0.03,
		loudness = 0.26,
		velocity = 0.01,
		flashHider = true,
	},
	---------------------------------------------------------------- handguards
	{
		id = "hg_dk556_quad",
		slot = "handguard",
		fits = { DK556 },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		length = 1.0,
	},
	{
		-- Long slotted rail with a top rail of its own; overhangs a short barrel.
		id = "hg_dk556_lock",
		slot = "handguard",
		fits = { DK556 },
		slots = { RAIL_TOP, MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		conflicts = { "barrel_short" },
		recoil = -0.03,
		ergonomics = 3,
		length = 1.3,
	},
	{
		id = "hg_dk762_lock",
		slot = "handguard",
		fits = { DK762 },
		slots = { RAIL_TOP, MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		length = 1.45,
	},
	{
		id = "hg_dg55_std",
		slot = "handguard",
		fits = { DG55 },
		slots = { slot("bipod", { "bipod" }) },
		length = 1.0,
	},
	{
		id = "hg_dg55_k",
		slot = "handguard",
		fits = { DG55 },
		recoil = 0.02,
		ergonomics = 4,
		length = 0.7,
	},
	{
		id = "hg_dg55_rail",
		slot = "handguard",
		fits = { DG55 },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.02,
		ergonomics = -1,
		length = 1.0,
	},
	{
		id = "hg_kx_std",
		slot = "handguard",
		fits = { KX },
		slots = { MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		conflicts = { "barrel_short" },
		length = 1.15,
	},
	{
		id = "hg_kx_slim",
		slot = "handguard",
		fits = { KX },
		slots = { MLOK_BOTTOM },
		recoil = 0.02,
		ergonomics = 4,
		length = 0.65,
	},
	{
		id = "hg_kr55_std",
		slot = "handguard",
		fits = { KR55 },
		conflicts = { "barrel_short" },
		length = 1.0,
	},
	{
		id = "hg_kr55_rail",
		slot = "handguard",
		fits = { KR55 },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.02,
		ergonomics = 2,
		length = 0.8,
	},
	{
		id = "hg_cb556_rail",
		slot = "handguard",
		fits = { "cb556_bulwark" },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		length = 0.8,
	},
	{
		id = "hg_cb556_lock",
		slot = "handguard",
		fits = { "cb556_bulwark" },
		slots = { MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		recoil = -0.02,
		ergonomics = 3,
		length = 0.85,
	},
	{
		-- Chassis kit for the VK rifles: a top rail over the gas tube for a
		-- forward optic, slots all round.
		id = "hg_vk_chassis",
		slot = "handguard",
		fits = { VK },
		slots = { RAIL_TOP, MLOK_BOTTOM, MLOK_LEFT, MLOK_RIGHT },
		recoil = -0.04,
		ergonomics = 1,
		length = 0.75,
	},
	{ id = "hg_vku_wood", slot = "handguard", fits = { "vku74_cinder" }, length = 0.4 },
	{
		id = "hg_vku_rail",
		slot = "handguard",
		fits = { "vku74_cinder" },
		slots = { RAIL_BOTTOM, RAIL_LEFT, RAIL_RIGHT },
		recoil = -0.02,
		ergonomics = -1,
		length = 0.45,
	},
	{ id = "hg_vs9m_wood", slot = "handguard", fits = { VS9 }, length = 0.55 },
	---------------------------------------------------------------- rail sections
	{
		-- Long segment with room for a grip and a device side by side.
		id = "rail_seg_9",
		slot = "rail_seg",
		slots = { slot("rail", { "foregrip", "bipod" }), slot("rail_aux", { "tactical" }) },
		ergonomics = -2,
		length = 0.45,
	},
	---------------------------------------------------------------- iron sights
	{ id = "irons_hn_flip", slot = "irons", tags = { "folding" }, fits = HN_BOTH },
	{ id = "irons_kx_flip", slot = "irons", tags = { "folding" }, fits = { KX } },
	{ id = "irons_kr55_drum", slot = "irons", fits = { KR55 } },
	{ id = "irons_br556_handle", slot = "irons", fits = { "br556_corsair" } },
	{ id = "irons_cb556_flip", slot = "irons", tags = { "folding" }, fits = { "cb556_bulwark" } },
	{ id = "irons_vku_flip", slot = "irons", fits = { "vku74_cinder" } },
	{ id = "irons_vd54b", slot = "irons", fits = { "vd54b_bittern" } },
	{ id = "irons_dk46_flip", slot = "irons", tags = { "folding" }, fits = { "dk46_wasp" } },
	{ id = "irons_vp9", slot = "irons", fits = { "vp9_ferret" } },
	{ id = "irons_km9_flip", slot = "irons", tags = { "folding" }, fits = { "km9_viper" } },
	{ id = "irons_vs21", slot = "irons", fits = { "vs21_lynx" } },
	{ id = "irons_cs12_ghost", slot = "irons", fits = { "cs12_drover" } },
	{ id = "irons_bg9", slot = "irons", fits = { "bg9_gallant" } },
	{ id = "irons_dp45", slot = "irons", fits = { "dp45_rampart" } },
	---------------------------------------------------------------- optics and mounts
	{
		-- DG-55 factory carry handle with a built-in 3x sight and a dot on top.
		id = "optic_dg55_handle",
		slot = "optic",
		fits = { DG55 },
		slots = { piggyback("piggyback") },
		magnification = 3,
		reticle = "chevron",
		adsFov = 26,
	},
	{
		-- Railed carry handle: any optic on top, sitting high.
		id = "mount_dg55_rail",
		slot = "mount",
		fits = { DG55 },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
	},
	{
		-- Rail on the Corsair's carry handle.
		id = "mount_br556_rail",
		slot = "mount",
		fits = { "br556_corsair" },
		slots = { slot("optic", { "optic" }) },
		ergonomics = -1,
	},
	{
		-- Long holographic sight that takes a flip magnifier behind it.
		id = "optic_holo_beacon",
		slot = "optic",
		fits = CQB,
		slots = { MAGNIFIER },
		ergonomics = -2,
		adsTime = 0.01,
		magnification = 1,
		reticle = "holo",
		adsFov = 56,
	},
	{
		-- 4x prism with a mini dot on top for close work.
		id = "optic_prism_quad",
		slot = "optic",
		fits = RIFLES,
		slots = { piggyback("piggyback") },
		ergonomics = -4,
		adsTime = 0.07,
		magnification = 4,
		reticle = "chevron",
		adsFov = 20,
	},
	{
		-- Flip magnifier: behind a 1x sight it sets a 3x view (WeaponMods.aggregate).
		id = "magnifier_3x",
		slot = "magnifier",
		ergonomics = -2,
		adsTime = 0.04,
		magnification = 3,
		adsFov = 26,
	},
	---------------------------------------------------------------- charging handles
	{ id = "ch_kx_std", slot = "charging", fits = { KX } },
	{
		id = "ch_kx_ambi",
		slot = "charging",
		fits = { KX },
		ergonomics = 5,
	},
	{
		-- Wide extended latch for any AR-pattern upper.
		id = "ch_ar_wing",
		slot = "charging",
		fits = AR_UPPERS,
		ergonomics = 4,
	},
	---------------------------------------------------------------- pistol (fire control) grips
	{ id = "pg_hn_std", slot = "pistolgrip", fits = HN_BOTH },
	{ id = "pg_kx_std", slot = "pistolgrip", fits = AR_GRIP_FITS },
	{
		id = "pg_ar_battle",
		slot = "pistolgrip",
		fits = AR_GRIP_FITS,
		recoil = -0.02,
		ergonomics = 4,
	},
	{
		-- Reduced-angle grip: wrist straight behind a short-stocked carbine.
		id = "pg_ar_low",
		slot = "pistolgrip",
		fits = AR_GRIP_FITS,
		ergonomics = 6,
		adsTime = -0.02,
	},
	---------------------------------------------------------------- stocks
	{ id = "stock_hn_fold", slot = "stock", fits = HN_BOTH, slots = { BUTTPAD } },
	{ id = "stock_hn_ssr", slot = "stock", fits = HN_BOTH, slots = { BUTTPAD } },
	{
		id = "stock_dk_slim",
		slot = "stock",
		fits = BUFFER_TUBE,
		tags = { "buffer_tube" },
		slots = { BUTTPAD },
	},
	{
		id = "stock_dk_adjust",
		slot = "stock",
		fits = BUFFER_TUBE,
		tags = { "buffer_tube" },
		slots = { BUTTPAD },
	},
	{ id = "stock_dg55_fold", slot = "stock", fits = { DG55 } },
	{ id = "stock_kx_fold", slot = "stock", fits = { KX }, slots = { BUTTPAD } },
	{
		id = "stock_kx_mini",
		slot = "stock",
		fits = { KX },
		recoil = 0.05,
		ergonomics = 6,
		adsTime = -0.04,
	},
	{ id = "stock_kr55_fold", slot = "stock", fits = { KR55 }, slots = { BUTTPAD } },
	{ id = "stock_vku_fold", slot = "stock", fits = { "vku74_cinder" } },
	{ id = "stock_vs9m_thumb", slot = "stock", fits = { "vs9m_murmur" }, slots = { BUTTPAD } },
	{ id = "stock_dk46_retract", slot = "stock", fits = { "dk46_wasp" } },
	{
		-- The Ferret ships without a stock; this clip-on one steadies it a lot.
		id = "stock_vp9_detach",
		slot = "stock",
		fits = { "vp9_ferret" },
		recoil = -0.2,
		ergonomics = -4,
		adsTime = 0.03,
	},
	{ id = "stock_km9_fold", slot = "stock", fits = { "km9_viper" } },
	{ id = "stock_vs21_fold", slot = "stock", fits = { "vs21_lynx" } },
	{ id = "stock_cs12_collapse", slot = "stock", fits = { "cs12_drover" }, slots = { BUTTPAD } },
	{
		id = "stock_cs12_fixed",
		slot = "stock",
		fits = { "cs12_drover" },
		slots = { BUTTPAD },
		recoil = -0.08,
		ergonomics = -3,
	},
	---------------------------------------------------------------- foregrips
	-- Factory folding grips of the compact guns.
	{
		id = "grip_dk46_fold",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		fits = { "dk46_wasp" },
	},
	{
		id = "grip_km9_fold",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		fits = { "km9_viper" },
	},
	{
		id = "grip_vs21_fold",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		fits = { "vs21_lynx" },
	},
	{
		id = "grip_fold",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.05,
		ergonomics = 2,
	},
	{
		id = "grip_squad",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		recoil = -0.08,
		ergonomics = 1,
	},
	{
		id = "grip_ledge",
		slot = "foregrip",
		tags = { "foregrip" },
		conflicts = { "foregrip" },
		ergonomics = 3,
		adsTime = -0.03,
	},
	---------------------------------------------------------------- lasers, IR and lights
	{
		-- Visible and infrared aiming laser with an IR illuminator.
		id = "tac_ir_box",
		slot = "tactical",
		slots = { SWITCH },
		ergonomics = -3,
		adsTime = -0.02,
		laser = true,
		ir = true,
	},
	{
		-- Infrared-only pointer: invisible without night vision.
		id = "tac_ir_pointer",
		slot = "tactical",
		slots = { SWITCH },
		ergonomics = -1,
		ir = true,
	},
	{
		id = "tac_light_long",
		slot = "tactical",
		slots = { SWITCH },
		ergonomics = -2,
		light = true,
	},
	{
		-- Remote pressure switch: work the device without shifting the grip.
		id = "sw_pressure",
		slot = "switch",
		ergonomics = 2,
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
