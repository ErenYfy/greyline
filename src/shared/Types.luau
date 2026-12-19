--!strict
-- Core shared types. Pure module: no Roblox services, so it also runs under Lune tests.

export type ItemCategory =
	"Weapon"
	| "Ammo"
	| "Magazine"
	| "Armor"
	| "Helmet"
	| "Rig"
	| "Backpack"
	| "Container"
	| "Medical"
	| "Food"
	| "Drink"
	| "Key"
	| "Barter"
	| "Mod"
	| "Money"

-- Static definition of an item kind (lives in Items.luau, never sent by clients).
export type ItemDef = {
	id: string,
	name: string,
	shortName: string,
	category: ItemCategory,
	width: number,
	height: number,
	weight: number, -- kg
	basePrice: number, -- Marks
	maxStack: number, -- 1 = not stackable
	-- Containers (backpacks, rigs, cases) expose an inner grid.
	gridWidth: number?,
	gridHeight: number?,
	-- Weapons: which equipment slot they go in.
	slot: WeaponSlot?,
	-- Ammo, magazines and weapons share a caliber id such as "9x19" or "556".
	caliber: string?,
	-- Magazines: how many rounds fit.
	capacity: number?,
	-- Body armor and helmets.
	armor: ArmorDef?,
	-- Medical items.
	med: MedDef?,
	-- Food and drink: how much energy and hydration (0-100 scale) one item gives.
	energy: number?,
	hydration: number?,
	-- Seconds it takes to use a medical, food or drink item.
	useTime: number?,
	-- Keys: how many unlocks a fresh key has (nil = unlimited).
	keyUses: number?,
	-- Mods: which slot it goes in (full stats in WeaponMods.luau).
	modSlot: ModSlot?,
}

export type WeaponSlot = "primary" | "holster"

-- Equipment slots a player can fill. Each holds at most one item.
export type EquipSlot = "primary" | "holster" | "backpack" | "helmet" | "armor" | "rig"

-- Body parts with their own health. Roblox hitbox names map onto these.
export type BodyPart = "head" | "thorax" | "stomach" | "leftArm" | "rightArm" | "leftLeg" | "rightLeg"

-- Finer zones inside the head and torso (see HitZones.luau).
export type HitZone =
	"head.top"
	| "head.back"
	| "head.ears"
	| "head.face"
	| "head.jaw"
	| "thorax.front"
	| "thorax.back"
	| "thorax.side"
	| "stomach.front"
	| "stomach.back"
	| "stomach.side"

export type ArmorDef = {
	class: number, -- 1 (weak) to 6 (strongest)
	durability: number, -- max durability points
	zones: { BodyPart }, -- parts this piece protects
	-- Which zones inside those parts it covers; nil = all of them.
	coverage: { HitZone }?,
	ricochet: number?, -- helmets: 0-1 chance a shallow hit glances off
	speedPenalty: number?, -- 0-1 fraction taken off move speed
}

export type MedKind = "bandage" | "tourniquet" | "splint" | "painkiller" | "medkit" | "surgery"

export type MedDef = {
	kind: MedKind,
	-- medkit: total HP it can restore over its life; others: number of uses.
	resource: number,
	-- painkiller: seconds of pain relief.
	duration: number?,
}

-- One concrete item a player owns. `uid` is assigned by the server only.
export type ItemInstance = {
	uid: string,
	defId: string,
	stack: number,
	foundInRaid: boolean,
	-- Magazines: ammo item ids in load order; the last entry is fired first.
	rounds: { string }?,
	-- Weapons: the inserted magazine and the round in the chamber, if any.
	mag: ItemInstance?,
	chambered: string?,
	-- Armor and helmets: durability left.
	durability: number?,
	-- Medical items: resource left (HP for medkits, uses for the rest).
	resource: number?,
	-- Containers such as backpacks carry their own grid with them.
	contents: GridState?,
	-- Keys: unlocks left (nil = a fresh key, ItemDef.keyUses).
	usesLeft: number?,
	-- Weapons: installed mods by slot, selected fire mode, condition.
	-- Weapon `durability` above is 0-100 (nil = 100).
	mods: { [string]: ItemInstance }?, -- keyed by ModSlot
	fireMode: FireMode?,
	malfunction: Malfunction?,
	heat: number?, -- 0-1, server-side; cools over time
}

-- Phase 4: gunplay.
export type FireMode = "semi" | "auto" | "bolt" | "pump"
export type ModSlot = "optic" | "muzzle" | "grip" | "stock" | "handguard" | "tactical"
export type Malfunction = "misfeed" | "jam"
export type Reticle = "dot" | "holo" | "chevron" | "mil"
export type Stance = "stand" | "crouch" | "prone"

-- Static definition of a weapon mod (WeaponMods.luau). Item data (size,
-- weight, price) lives in Items.luau under the same id, category "Mod".
-- Fractions are relative changes: recoil = -0.12 means 12% less recoil.
export type ModDef = {
	id: string,
	slot: ModSlot,
	fits: { string }, -- weapon item ids it mounts on
	recoil: number?, -- fraction, applies to vertical and horizontal
	ergonomics: number?, -- points (+/-), weapon ergonomics is 0-100
	adsTime: number?, -- fraction
	loudness: number?, -- multiplier on gunshot loudness (suppressor ~0.3)
	velocity: number?, -- fraction on muzzle velocity
	flashHider: boolean?,
	magnification: number?, -- optics: 1 = red dot / holo
	reticle: Reticle?,
	adsFov: number?, -- optics: camera FOV while aiming through it
	light: boolean?, -- tactical: flashlight
	laser: boolean?, -- tactical: visible laser
}

-- A weapon's handling after mods (WeaponMods.aggregate).
export type Handling = {
	recoilVertical: number, -- degrees of kick per shot
	recoilHorizontal: number, -- degrees, random left/right per shot
	ergonomics: number, -- 0-100
	adsTime: number, -- seconds hip -> fully aimed
	loudness: number, -- multiplier, 1 = unsuppressed
	weight: number, -- kg, weapon + mods (not the magazine)
	velocity: number, -- multiplier on ammo velocity
	adsFov: number, -- camera FOV while aiming
	magnification: number,
	reticle: Reticle?,
	suppressed: boolean,
	light: boolean,
	laser: boolean,
}

-- Where an item sits inside a grid. (x, y) is the top-left cell, 0-based.
export type Placement = {
	x: number,
	y: number,
	rotated: boolean,
}

export type GridEntry = {
	item: ItemInstance,
	placement: Placement,
}

export type GridState = {
	width: number,
	height: number,
	entries: { [string]: GridEntry }, -- keyed by item uid
}

return {}
