--!strict
-- Weapon handling stats. Pure module. The server uses these to validate fire
-- rate, magazine size and damage; the client uses them for feel only.

export type FireMode = "semi" | "auto"

export type WeaponStats = {
	itemId: string,
	ammoId: string,
	magSize: number,
	rpm: number, -- rounds per minute
	fireMode: FireMode,
	damage: number, -- body hit before multipliers
	range: number, -- studs; hits beyond this are rejected
	spread: number, -- degrees of hip-fire spread
	adsSpread: number,
	recoil: number, -- camera kick per shot, degrees
	reloadTime: number, -- seconds
}

local list: { WeaponStats } = {
	{
		itemId = "p9_warden",
		ammoId = "ammo_9mm_fmj",
		magSize = 15,
		rpm = 450,
		fireMode = "semi",
		damage = 32,
		range = 400,
		spread = 2.0,
		adsSpread = 0.6,
		recoil = 1.6,
		reloadTime = 1.8,
	},
	{
		itemId = "ar556_sentry",
		ammoId = "ammo_556_fmj",
		magSize = 30,
		rpm = 750,
		fireMode = "auto",
		damage = 42,
		range = 1500,
		spread = 2.5,
		adsSpread = 0.25,
		recoil = 1.1,
		reloadTime = 2.4,
	},
}

local byItem: { [string]: WeaponStats } = {}
for _, stats in list do
	byItem[stats.itemId] = stats
	table.freeze(stats)
end

local Weapons = {}

-- Hit multipliers by body part name. Body-part health replaces this in Phase 2.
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

function Weapons.secondsPerShot(stats: WeaponStats): number
	return 60 / stats.rpm
end

return table.freeze(Weapons)
