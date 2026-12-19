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
--   modSlots           mod slots the weapon has (WeaponMods.luau)
--   durabilityPerShot  durability points (0-100 scale) lost per shot at normal heat
--   heatPerShot        heat (0-1) added per shot; WeaponCondition cools it

local Types = require("./Types")

-- Legacy fire mode: "auto" if the default mode is full auto, else "semi".
export type FireMode = "semi" | "auto"

export type WeaponStats = {
	itemId: string,
	caliber: string,
	defaultMag: string, -- magazine item id the weapon ships with in loot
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
	ergonomics: number,
	recoilHorizontal: number,
	adsTime: number,
	adsFov: number,
	fireModes: { Types.FireMode },
	modSlots: { Types.ModSlot },
	durabilityPerShot: number,
	heatPerShot: number,
}

local list: { WeaponStats } = {
	{
		itemId = "p9_warden",
		caliber = "9x19",
		defaultMag = "mag_p9_15",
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
		modSlots = { "optic", "muzzle", "tactical" },
		durabilityPerShot = 0.015,
		heatPerShot = 0.012,
	},
	{
		itemId = "ar556_sentry",
		caliber = "556",
		defaultMag = "mag_ar_30",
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
		modSlots = { "optic", "muzzle", "grip", "stock", "handguard", "tactical" },
		durabilityPerShot = 0.02,
		heatPerShot = 0.014,
	},
	{
		-- Pump shotgun with a fixed 6-shell tube (mag_m12_tube, never removed).
		itemId = "m12_harrow",
		caliber = "12ga",
		defaultMag = "mag_m12_tube",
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
		modSlots = { "optic", "stock", "handguard", "tactical" },
		durabilityPerShot = 0.05,
		heatPerShot = 0.04,
	},
	{
		-- .45 SMG: fast, soft-shooting, short range, low penetration.
		itemId = "k45_bramble",
		caliber = "45acp",
		defaultMag = "mag_k45_25",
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
		modSlots = { "optic", "muzzle", "grip", "stock", "tactical" },
		durabilityPerShot = 0.018,
		heatPerShot = 0.011,
	},
	{
		-- 7.62 DMR: accurate semi-auto with a hard kick.
		itemId = "sr308_longrun",
		caliber = "308",
		defaultMag = "mag_sr308_10",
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
		modSlots = { "optic", "muzzle", "grip", "stock", "handguard", "tactical" },
		durabilityPerShot = 0.035,
		heatPerShot = 0.03,
	},
	{
		-- .338 bolt-action sniper: slow, heavy, pinpoint when aimed.
		itemId = "b338_ridge",
		caliber = "338",
		defaultMag = "mag_b338_5",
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
		modSlots = { "optic", "muzzle", "stock", "tactical" },
		durabilityPerShot = 0.06,
		heatPerShot = 0.05,
	},
}

local byItem: { [string]: WeaponStats } = {}
for _, stats in list do
	byItem[stats.itemId] = stats
	table.freeze(stats.fireModes)
	table.freeze(stats.modSlots)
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

function Weapons.hasSlot(stats: WeaponStats, slot: Types.ModSlot): boolean
	return table.find(stats.modSlots, slot) ~= nil
end

return table.freeze(Weapons)
