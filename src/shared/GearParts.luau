--!strict
-- Modular gear data: which bolt-on slots each helmet shell has, and what
-- every helmet part does. Pure data; the rules are in GearMods.luau and the
-- item data (names, size, weight, price) in ItemsGearMods.luau. Same split as
-- WeaponParts.luau / Items.luau for guns.
--
-- Only helmets are modular (Eren 2026-12-20: carrier/rig pouches and belts
-- were "too much"; vests and rigs keep their built-in grids). Not every
-- helmet takes every part: the slots follow the shell's real structure
-- (rails, shroud mount, ear cut-outs, visor), see SHELLS below.
--
-- Shells are keyed by base item id: colour variants (ItemVariants.luau) share
-- their base's 3D model and so its slots. Every slot is an Attachment of the
-- same name on the shell's art (docs/art/gear-modular-requests.md).

local Types = require("./Types")

type GearPartDef = Types.GearPartDef

local GearParts = {}

-- Every helmet slot, front to back.
GearParts.HELMET_SLOTS = table.freeze({
	"Shroud",
	"NVG",
	"LightLeft",
	"LightRight",
	"Strobe",
	"Counterweight",
	"EarPro",
	"Goggles",
	"PatchFront",
	"PatchSide",
	"Cover",
	"Visor",
})

-- Slot profiles by helmet structure, most to least. Order follows
-- HELMET_SLOTS (requirements such as Shroud before NVG come first).

-- High-cut shells with side rails and a shroud mount: everything. The ears
-- are open, so rail ear pro fits.
GearParts.RAIL_HIGHCUT = table.freeze({
	"Shroud",
	"NVG",
	"LightLeft",
	"LightRight",
	"Strobe",
	"Counterweight",
	"EarPro",
	"Goggles",
	"PatchFront",
	"PatchSide",
	"Cover",
})
-- Mid-cut and non-rail ballistic shells: a shroud and NVG, goggles on the
-- brim, a cover and patches. No rails (no lights, strobe pad or rail ear
-- pro) and the shell covers the ears.
GearParts.MIDCUT = table.freeze({ "Shroud", "NVG", "Goggles", "PatchFront", "PatchSide", "Cover" })
-- Classic full-cut kevlar (PASGT-style) and steel shells: goggles on the
-- brim and a cloth cover, nothing bolted on.
GearParts.FULLCUT = table.freeze({ "Goggles", "Cover" })
-- Shells with a fixed or flip-up visor / faceplate: the face piece takes the
-- front, so only a side patch and a cover.
GearParts.VISOR = table.freeze({ "PatchSide", "Cover" })
-- The Lynx: full cut with a pivot stub on each temple for its own armoured
-- visor (hp_lynx_visor).
GearParts.LYNX = table.freeze({ "Goggles", "Cover", "Visor" })
-- Riot helmets: a side patch only.
GearParts.RIOT = table.freeze({ "PatchSide" })

-- Base helmet id -> slot names. Helmets not listed have no slots: caps,
-- beanies, berets, boonies and patrol caps (soft headwear).
GearParts.SHELLS = table.freeze({
	helmet_ballistic = GearParts.RAIL_HIGHCUT, -- high-cut with rails
	helmet_tidewater = GearParts.RAIL_HIGHCUT, -- vented bump shell with rails
	helmet_ridge6 = GearParts.MIDCUT,
	helmet_ridge6_mandible = GearParts.MIDCUT,
	helmet_pasgt = GearParts.FULLCUT,
	helmet_steelpot = GearParts.FULLCUT,
	helmet_sphere = GearParts.FULLCUT,
	helmet_hc4_shield = GearParts.VISOR,
	helmet_halo_visor = GearParts.VISOR,
	helmet_anvil = GearParts.VISOR,
	helmet_picket = GearParts.RIOT,
	-- 2026-12-20 helmet batch. Rail high-cuts (and the railed bump shell).
	helmet_varrow_hc = GearParts.RAIL_HIGHCUT,
	helmet_eldmark_ridgeback = GearParts.RAIL_HIGHCUT,
	helmet_varrow_sf = GearParts.RAIL_HIGHCUT,
	helmet_wrenfold_caiman = GearParts.RAIL_HIGHCUT,
	helmet_calder_railback = GearParts.RAIL_HIGHCUT,
	helmet_varrow_mt = GearParts.RAIL_HIGHCUT,
	helmet_eldmark_lb = GearParts.RAIL_HIGHCUT,
	helmet_wrenfold_caiman_bump = GearParts.RAIL_HIGHCUT,
	helmet_varrow_hc_carbon = GearParts.RAIL_HIGHCUT,
	-- Over the ears with an NVG bolt or shroud, no rails.
	helmet_ashby_cs = GearParts.MIDCUT,
	helmet_kordava_k47 = GearParts.MIDCUT,
	helmet_clearholt_warden = GearParts.MIDCUT,
	-- No mount: deep kevlar and steel/titanium full cuts.
	helmet_eldmark_lw = GearParts.FULLCUT,
	helmet_kordava_k28 = GearParts.FULLCUT,
	helmet_kordava_lynx = GearParts.LYNX,
} :: { [string]: { string } })

local function part(
	id: string,
	kind: Types.GearPartKind,
	slots: { string },
	extra: { [string]: any }?
): GearPartDef
	local def: { [string]: any } = { id = id, kind = kind, slots = slots }
	for k, v in extra or {} do
		def[k] = v
	end
	return def :: any
end

local SIDES = { "LightLeft", "LightRight" }

GearParts.LIST = table.freeze({
	-- Helmet parts --------------------------------------------------------
	part("hp_shroud_bk", "shroud", { "Shroud" }),
	part("hp_shroud_tn", "shroud", { "Shroud" }),
	part("hp_nvg_quad_bk", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.9 }),
	part("hp_nvg_dual_bk", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.55 }),
	part("hp_nvg_mono_od", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.35 }),
	part("hp_light_search_bk", "light", SIDES, { toggle = true, frontLoad = 0.12 }),
	part("hp_light_rail_tn", "light", SIDES, { toggle = true, frontLoad = 0.06 }),
	part("hp_strobe_bk", "strobe", { "Strobe" }, { toggle = true }),
	part("hp_counterweight_cy", "counterweight", { "Counterweight" }, { frontLoad = -0.5 }),
	part("hp_battery_bk", "counterweight", { "Counterweight" }, { frontLoad = -0.35 }),
	part("hp_earpro_od", "earpro", { "EarPro" }, { hearing = 1.15 }),
	part("hp_earpro_comms_bk", "earpro", { "EarPro" }, { hearing = 1.3 }),
	part("hp_goggles_clear", "goggles", { "Goggles" }),
	part("hp_patch_flag_tn", "patch", { "PatchFront", "PatchSide" }),
	part("hp_cover_multicam", "cover", { "Cover" }),
	-- 2026-12-21 art batch. The NVGs carry their own flip mount but still
	-- hang on a shroud; the lights are modelled for the left rail.
	part("hp_quad18_nvg", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.9 }),
	part("hp_nvg_d31", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.55 }),
	part("hp_nvg_b7", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.6 }),
	part("hp_nvg_m14", "nvg", { "NVG" }, { requires = { "Shroud" }, toggle = true, frontLoad = 0.35 }),
	part("hp_light_k1", "light", { "LightLeft" }, { toggle = true, frontLoad = 0.08 }),
	part("hp_light_surge", "light", { "LightLeft" }, { toggle = true, frontLoad = 0.1 }),
	part("hp_light_duo", "light", { "LightLeft" }, { toggle = true, frontLoad = 0.06 }),
	part("hp_cover_caiman", "cover", { "Cover" }),
	-- The Lynx's armoured visor: up on the dome, or down over the face.
	part("hp_lynx_visor", "visor", { "Visor" }, { toggle = true, frontLoad = 0.5 }),
} :: { GearPartDef })

-- Parts cut as items (Eren): no longer sold, looted or worn by AI. The NVG
-- battery comes with the NVG; the counterweight pouch, IR strobe and flag
-- patch were dropped. Their definitions stay so saved copies still load.
GearParts.RETIRED = table.freeze({
	hp_battery_bk = true,
	hp_counterweight_cy = true,
	hp_strobe_bk = true,
	hp_patch_flag_tn = true,
} :: { [string]: boolean })

return table.freeze(GearParts)
