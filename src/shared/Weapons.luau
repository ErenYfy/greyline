--!strict
-- Weapon handling stats. Pure module. The server uses these to validate fire
-- rate and range and to time reloads; the client uses them for feel only.
-- Damage and penetration come from the chambered round (Ammo.luau); the
-- caliber matches the weapon's entry in Items.luau.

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
	},
}

local byItem: { [string]: WeaponStats } = {}
for _, stats in list do
	byItem[stats.itemId] = stats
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

return table.freeze(Weapons)
