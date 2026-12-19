--!strict
-- Weapon mods and the handling they produce. Pure module. Item data (size,
-- weight, price) for every mod lives in Items.luau under the same id with
-- category "Mod" and `modSlot` set.
--
-- Fractions add up before they are applied: two mods with recoil = -0.1 give
-- 20% less recoil. Loudness multiplies. Ergonomics points add and clamp to
-- 0-100. The optic sets magnification, reticle and ADS FOV.

local Items = require("./Items")
local Types = require("./Types")
local Weapons = require("./Weapons")

type ModDef = Types.ModDef
type Handling = Types.Handling

-- Weapon groups for `fits`.
local ALL = { "p9_warden", "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun", "b338_ridge" }
local LONG_GUNS = { "k45_bramble", "ar556_sentry", "m12_harrow", "sr308_longrun", "b338_ridge" }
local RIFLES = { "k45_bramble", "ar556_sentry", "sr308_longrun" }
local SCOPED = { "ar556_sentry", "sr308_longrun", "b338_ridge" }
local MARKSMAN = { "sr308_longrun", "b338_ridge" }

local list: { ModDef } = {
	-- Optics. FOV follows 2 * atan(tan(35 deg) / magnification) from a 70 deg view.
	{
		id = "optic_rd_pip",
		slot = "optic",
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
		ergonomics = -8,
		adsTime = 0.14,
		magnification = 8,
		reticle = "mil",
		adsFov = 10,
	},
	-- Muzzle devices
	{
		id = "supp_9_45",
		slot = "muzzle",
		fits = { "p9_warden", "k45_bramble" },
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
		fits = { "ar556_sentry" },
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
		fits = MARKSMAN,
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
		fits = { "ar556_sentry" },
		recoil = -0.14,
		ergonomics = -2,
		loudness = 1.1,
	},
	{
		id = "fh_cage",
		slot = "muzzle",
		fits = { "ar556_sentry", "sr308_longrun" },
		recoil = -0.04,
		ergonomics = -1,
		flashHider = true,
	},
	-- Grips
	{
		id = "grip_vert_post",
		slot = "grip",
		fits = RIFLES,
		recoil = -0.07,
		ergonomics = 3,
	},
	{
		id = "grip_angle_fin",
		slot = "grip",
		fits = RIFLES,
		recoil = -0.02,
		ergonomics = 6,
		adsTime = -0.08,
	},
	-- Stocks
	{
		id = "stock_light_wire",
		slot = "stock",
		fits = { "k45_bramble", "ar556_sentry", "m12_harrow" },
		recoil = -0.07,
		ergonomics = 7,
		adsTime = -0.05,
	},
	{
		id = "stock_heavy_brace",
		slot = "stock",
		fits = { "ar556_sentry", "m12_harrow", "sr308_longrun", "b338_ridge" },
		recoil = -0.18,
		ergonomics = -6,
		adsTime = 0.04,
	},
	-- Handguard
	{
		id = "rail_ext_long",
		slot = "handguard",
		fits = { "ar556_sentry", "m12_harrow", "sr308_longrun" },
		recoil = -0.04,
		ergonomics = 3,
	},
	-- Tactical devices
	{
		id = "tac_light",
		slot = "tactical",
		fits = ALL,
		ergonomics = -1,
		light = true,
	},
	{
		id = "tac_laser",
		slot = "tactical",
		fits = LONG_GUNS,
		ergonomics = -1,
		adsTime = -0.02,
		laser = true,
	},
}

local byId: { [string]: ModDef } = {}
for _, def in list do
	assert(byId[def.id] == nil, `duplicate mod {def.id}`)
	byId[def.id] = def
end
-- `fits` arrays may be shared between mods (the groups above): freeze each once.
for _, def in list do
	if not table.isfrozen(def.fits) then
		table.freeze(def.fits)
	end
	table.freeze(def)
end

local WeaponMods = {}

-- Floor on the combined fraction for recoil and ADS time (mods never take more than 70% off).
local MIN_FACTOR = 0.3
-- Loudness at or below this counts as suppressed.
local SUPPRESSED_AT = 0.6

function WeaponMods.get(id: string): ModDef?
	return byId[id]
end

function WeaponMods.all(): { ModDef }
	return table.clone(list)
end

function WeaponMods.fits(weaponId: string, modId: string): boolean
	local def = byId[modId]
	return def ~= nil and table.find(def.fits, weaponId) ~= nil
end

-- `current` maps slot -> installed mod id. Returns false and a reason when the
-- mod is unknown, does not fit the weapon, the weapon has no such slot, or the
-- slot is taken.
function WeaponMods.canAttach(
	weaponId: string,
	modId: string,
	current: { [string]: string }
): (boolean, string?)
	local stats = Weapons.get(weaponId)
	if stats == nil then
		return false, "not a weapon"
	end
	local def = byId[modId]
	if def == nil then
		return false, "not a weapon mod"
	end
	if not Weapons.hasSlot(stats, def.slot) then
		return false, `no {def.slot} slot on this weapon`
	end
	if table.find(def.fits, weaponId) == nil then
		return false, "does not fit this weapon"
	end
	if current[def.slot] ~= nil then
		return false, `{def.slot} slot is taken`
	end
	return true, nil
end

-- Handling of a weapon with the given mods installed. Unknown mod ids and
-- mods that do not fit the weapon are ignored.
function WeaponMods.aggregate(weaponId: string, modIds: { string }): Handling
	local stats = Weapons.get(weaponId)
	assert(stats ~= nil, `unknown weapon {weaponId}`)
	local weaponDef = Items.get(weaponId)
	local recoil, ergonomics, adsTime, velocity = 0, 0, 0, 0
	local loudness = 1
	local weight = if weaponDef then weaponDef.weight else 0
	local adsFov, magnification = stats.adsFov, 1
	local reticle: Types.Reticle? = nil
	local light, laser = false, false
	for _, modId in modIds do
		local def = byId[modId]
		if def == nil or table.find(def.fits, weaponId) == nil then
			continue
		end
		recoil += def.recoil or 0
		ergonomics += def.ergonomics or 0
		adsTime += def.adsTime or 0
		velocity += def.velocity or 0
		loudness *= def.loudness or 1
		local item = Items.get(modId)
		if item ~= nil then
			weight += item.weight
		end
		if def.slot == "optic" then
			adsFov = def.adsFov or adsFov
			magnification = def.magnification or magnification
			reticle = def.reticle
		end
		light = light or def.light == true
		laser = laser or def.laser == true
	end
	local recoilFactor = math.max(MIN_FACTOR, 1 + recoil)
	local ergo = math.clamp(stats.ergonomics + ergonomics, 0, 100)
	local ads = stats.adsTime * math.max(MIN_FACTOR, 1 + adsTime) * (1 - (ergo - 50) / 200)
	local handling: Handling = {
		recoilVertical = stats.recoil * recoilFactor,
		recoilHorizontal = stats.recoilHorizontal * recoilFactor,
		ergonomics = ergo,
		adsTime = ads,
		loudness = loudness,
		weight = weight,
		velocity = math.max(0.5, 1 + velocity),
		adsFov = adsFov,
		magnification = magnification,
		reticle = reticle,
		suppressed = loudness <= SUPPRESSED_AT,
		light = light,
		laser = laser,
	}
	return handling
end

-- Item def ids of the mods installed on a weapon instance, sorted.
function WeaponMods.modIdsOf(weapon: Types.ItemInstance): { string }
	local out: { string } = {}
	local mods = weapon.mods
	if mods ~= nil then
		for _, mod in mods do
			out[#out + 1] = mod.defId
		end
	end
	table.sort(out)
	return out
end

return table.freeze(WeaponMods)
