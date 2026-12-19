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
