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
	"Mount",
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
	"Mandible",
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

-- Parts shaped for particular helmets: part id -> base helmet id -> how the
-- part sits on it. A part listed here goes on those helmets only, and each of
-- them offers the part's slot; parts not listed go on any helmet with the
-- slot. Numbers are studs in head space on the standard R15 head, measured
-- against each helmet's own 3D model (the part's rig.json,
-- helmetOffsetsStuds).
export type Fit = {
	back: number?, -- towards the back of the head
	up: number?,
	width: number?, -- sideways scale (default 1)
	-- How far forward a night vision device slides on the mount's arm when it
	-- is down, so it clears this helmet's brim.
	slide: number?,
}

GearParts.FITS = table.freeze({
	hp_strake_g24 = table.freeze({
		helmet_calder_railback = { back = -0.061, up = 0.013 },
		helmet_clearholt_warden = { back = -0.0424, up = 0.03 },
		helmet_eldmark_lb = { back = -0.026, up = 0.028, slide = 0.04 },
		helmet_eldmark_ridgeback = { back = -0.0369, up = 0.059, slide = 0.04 },
		helmet_kordava_k47 = { back = -0.0298, up = 0.009 },
		helmet_varrow_hc = { back = 0.0014 },
		helmet_varrow_hc_carbon = { back = -0.0074, up = -0.002 },
		helmet_varrow_mt = { back = -0.0445, up = 0.017 },
		helmet_varrow_sf = { back = -0.0462, up = 0.036, slide = 0.02 },
		helmet_wrenfold_caiman = { back = -0.0566, up = 0.072, slide = 0.04 },
		helmet_wrenfold_caiman_bump = { back = -0.0555, up = 0.079, slide = 0.04 },
	} :: { [string]: Fit }),
	hp_thermal_mono = table.freeze({
		helmet_calder_railback = { back = -0.061, up = 0.013 },
		helmet_clearholt_warden = { back = -0.0424, up = 0.03 },
		helmet_eldmark_lb = { back = -0.026, up = 0.028, slide = 0.04 },
		helmet_eldmark_ridgeback = { back = -0.0369, up = 0.059, slide = 0.04 },
		helmet_kordava_k47 = { back = -0.0298, up = 0.009 },
		helmet_varrow_hc = { back = 0.0014 },
		helmet_varrow_hc_carbon = { back = -0.0074, up = -0.002 },
		helmet_varrow_mt = { back = -0.0445, up = 0.017 },
		helmet_varrow_sf = { back = -0.0462, up = 0.036, slide = 0.02 },
		helmet_wrenfold_caiman = { back = -0.0566, up = 0.072, slide = 0.04 },
		helmet_wrenfold_caiman_bump = { back = -0.0555, up = 0.079, slide = 0.06 },
	} :: { [string]: Fit }),
	hp_mandible = table.freeze({
		helmet_tidewater = { up = 0.008 },
		helmet_calder_railback = { up = -0.096 },
		helmet_clearholt_warden = { up = -0.081 },
		helmet_eldmark_lb = { up = -0.026 },
		helmet_eldmark_ridgeback = { up = -0.046 },
		helmet_varrow_hc = { up = 0.001 },
		helmet_varrow_hc_carbon = { up = -0.003 },
		helmet_varrow_mt = { up = -0.006 },
		helmet_varrow_sf = { up = -0.028 },
		helmet_wrenfold_caiman = { up = -0.021 },
		helmet_wrenfold_caiman_bump = { up = -0.021 },
	} :: { [string]: Fit }),
	hp_faceshield_clear = table.freeze({
		helmet_tidewater = { up = -0.002, width = 1.015 },
		helmet_calder_railback = { up = -0.118, width = 1.072 },
		helmet_eldmark_lb = { up = -0.017, width = 1.035 },
		helmet_eldmark_ridgeback = { up = -0.008 },
		helmet_varrow_hc = {},
		helmet_varrow_mt = { up = -0.018, width = 1.067 },
		helmet_varrow_sf = { up = -0.018, width = 1.062 },
		helmet_wrenfold_caiman = { up = -0.034, width = 1.016 },
		helmet_wrenfold_caiman_bump = { up = -0.034, width = 1.016 },
	} :: { [string]: Fit }),
	hp_lynx_visor = table.freeze({ helmet_kordava_lynx = {} } :: { [string]: Fit }),
} :: { [string]: { [string]: Fit } })

-- Base helmet id -> slot names, before the slots that FITS adds. Helmets not listed have no slots: caps,
-- beanies, berets, boonies and patrol caps (soft headwear).
local SHELLS: { [string]: { string } } = {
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
}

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
	part(
		"hp_nvg_quad_bk",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.9 }
	),
	part(
		"hp_nvg_dual_bk",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.55 }
	),
	part(
		"hp_nvg_mono_od",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.35 }
	),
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
	-- Night vision like the real thing: helmet shroud, then the flip mount,
	-- then the device clipped on the mount's arm. The branded helmets have the
	-- shroud built in, so the mount needs no shroud part.
	part("hp_strake_g24", "mount", { "Mount" }, { conflicts = { "NVG", "Visor" }, frontLoad = 0.1 }),
	part("hp_thermal_mono", "nvg", { "NVG" }, { requires = { "Mount" }, toggle = true, frontLoad = 0.35 }),
	-- Jaw armour and a clear face shield, clamped to the side rails.
	part("hp_mandible", "mandible", { "Mandible" }, { conflicts = { "Visor" }, frontLoad = 0.4 }),
	part(
		"hp_faceshield_clear",
		"visor",
		{ "Visor" },
		{ conflicts = { "Mount", "NVG", "Mandible" }, toggle = true, frontLoad = 0.5 }
	),
	-- 2026-12-21 art batch. The NVGs carry their own flip mount but still
	-- hang on a shroud; the lights are modelled for the left rail.
	part(
		"hp_quad18_nvg",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.9 }
	),
	part(
		"hp_nvg_d31",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.55 }
	),
	part(
		"hp_nvg_b7",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.6 }
	),
	part(
		"hp_nvg_m14",
		"nvg",
		{ "NVG" },
		{ requires = { "Shroud" }, conflicts = { "Mount" }, toggle = true, frontLoad = 0.35 }
	),
	part("hp_light_k1", "light", { "LightLeft" }, { toggle = true, frontLoad = 0.08 }),
	part("hp_light_surge", "light", { "LightLeft" }, { toggle = true, frontLoad = 0.1 }),
	part("hp_light_duo", "light", { "LightLeft" }, { toggle = true, frontLoad = 0.06 }),
	part("hp_cover_caiman", "cover", { "Cover" }),
	-- The Lynx's armoured visor: up on the dome, or down over the face.
	part("hp_lynx_visor", "visor", { "Visor" }, { toggle = true, frontLoad = 0.5 }),
} :: { GearPartDef })

-- Base helmet id -> every slot it offers, in HELMET_SLOTS order.
local shells: { [string]: { string } } = {}
for id, base in SHELLS do
	local has: { [string]: boolean } = {}
	for _, slot in base do
		has[slot] = true
	end
	for _, def in GearParts.LIST do
		local fits = GearParts.FITS[def.id]
		if fits ~= nil and fits[id] ~= nil then
			for _, slot in def.slots do
				has[slot] = true
			end
		end
	end
	local slots: { string } = {}
	for _, slot in GearParts.HELMET_SLOTS do
		if has[slot] then
			table.insert(slots, slot)
		end
	end
	shells[id] = table.freeze(slots)
end
GearParts.SHELLS = table.freeze(shells)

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
