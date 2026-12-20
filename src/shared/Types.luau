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
	| "Valuable" -- trinkets and data worth Marks; no use, sold or bartered
	| "Mod"
	| "Money"
	| "Headset" -- earpieces and comms headsets (headset slot)
	| "FaceCover" -- balaclavas, scarves, masks, armored face shields
	| "Eyewear" -- glasses and goggles
	| "Armband" -- team armbands (cosmetic)
	| "Melee" -- knives, machetes, hatchets (melee slot)
	| "GearPart" -- bolt-on helmet parts and carrier/rig/belt pouches (GearParts.luau)
	| "Belt" -- battle and duty belts (belt slot); pouches go on them

-- Static definition of an item kind (lives in Items.luau, never sent by clients).
export type ItemDef = {
	id: string,
	name: string, -- display name, maker first ("Ostrin Steeple 4x scope")
	-- Maker of weapons and weapon parts (fictional brands, Items.luau).
	brand: string?,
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
	-- Magazines: the well it fits (a weapon lists the wells it takes in
	-- Weapons.luau `magWells`), and ergonomics points it adds while inserted.
	magWell: string?,
	magErgonomics: number?,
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
	-- Mods (weapon parts): the slot type it occupies (full data in WeaponParts.luau).
	modSlot: ModSlot?,
	-- Gear parts (helmet bolt-ons, pouches): the shell slot names it can go
	-- in, e.g. { "LightLeft", "LightRight" } (full data in GearParts.luau).
	gearSlots: { string }?,
	-- Worn cosmetic gear (headsets, face covers, eyewear, armbands, melee):
	-- the GearLook piece set shown on the body while equipped.
	look: string?,
	-- Headsets: multiplier on how well the wearer hears (1 = bare ears);
	-- Hearing.profile turns it into sound settings.
	hearing: number?,
	-- Helmets with a built-in face piece: the face cover or eyewear slot
	-- cannot be filled while the helmet is worn (EquipSlots.canEquip).
	blocksFaceCover: boolean?,
	blocksEyewear: boolean?,
	-- Armbands: the band's colour as { r, g, b } (0-255) and its name.
	color: { number }?,
	colorName: string?,
	-- Melee weapons: swing stats (Melee.luau, MeleeCombat on the server).
	melee: MeleeDef?,
	-- Colourways: one product (one 3D model) sold in several colours. Every
	-- colourway names itself "<colour> <product>" ("Tan Ballistic Helmet").
	-- The base item carries `product` and its own `colour`; a colour variant
	-- (ItemVariants.luau) sets `variantOf` to the base id and copies the
	-- base's stats, size, price and mesh. `tint` is the colourway's main colour
	-- { r, g, b } (0-255): stand-in looks and tint-ready art are recoloured to it.
	product: string?,
	colour: string?,
	variantOf: string?,
	tint: { number }?,
	-- The colour is a camo print (Veldt, Woodland, Mossgrid, Ashgrid;
	-- ItemVariants.CAMO), not a solid colour: its art needs its own albedo
	-- map, and borrowed art is never tinted to it (GearArt.artTint).
	camo: boolean?,
}

export type MeleeDef = {
	damage: number, -- body damage per hit
	reach: number, -- studs
	swingTime: number, -- seconds per swing
}

-- "primary2" is the second (slung) primary slot; item defs only ever use
-- "primary" or "holster" (EquipSlots.weaponKind maps a slot to the kind it takes).
export type WeaponSlot = "primary" | "primary2" | "holster"

-- Equipment slots a player can fill. Each holds at most one item.
export type EquipSlot =
	"primary"
	| "primary2"
	| "holster"
	| "melee"
	| "backpack"
	| "helmet"
	| "headset"
	| "faceCover"
	| "eyewear"
	| "armor"
	| "armband"
	| "rig"
	| "belt"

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
	-- Weapons: installed parts by slot name, selected fire mode, condition.
	-- Weapon `durability` above is 0-100 (nil = 100).
	-- The parts form a tree: an installed part may carry its own `mods` for the
	-- child slots it adds (WeaponMods.walk). Keys are slot names, not types.
	mods: { [string]: ItemInstance }?,
	fireMode: FireMode?,
	malfunction: Malfunction?,
	heat: number?, -- 0-1, server-side; cools over time
	-- Helmets, carriers, rigs and belts reuse `mods` for fitted gear parts
	-- (shell slot name -> part item, one level deep; GearMods.luau). A fitted
	-- pouch with a grid carries it in `contents`.
	-- Gear parts with two states: true = NVG flipped down / light or strobe on.
	active: boolean?,
}

-- Phase 4: gunplay.
export type FireMode = "semi" | "auto" | "bolt" | "pump"
-- A slot type name: what kind of part a slot takes and a part is, e.g.
-- "barrel", "handguard", "gasblock", "muzzle", "mount", "optic", "foregrip",
-- "tactical", "stock", "buttpad", "pistolgrip", "charging", "rail_ext".
-- Open-ended on purpose: new types are just new strings in the data.
export type ModSlot = string
export type Malfunction = "misfeed" | "jam"
export type Reticle = "dot" | "holo" | "chevron" | "mil"
export type Stance = "stand" | "crouch" | "prone"

-- A slot on a weapon or on a part (see WeaponParts.luau and docs/phase4/contracts.md "Mod tree").
-- `name` is the path segment ("handguard", "rail_top"); `types` are the part
-- slot types it takes. With `tags`, a part must carry at least one of them
-- (e.g. a muzzle thread). Required slots must be filled for the weapon to fire.
export type SlotDef = {
	name: string,
	types: { ModSlot },
	tags: { string }?,
	required: boolean?,
	-- Optics in this slot are backup sights (piggyback dot, offset mount): the
	-- main ADS sight is the first optic in a non-secondary slot.
	secondary: boolean?,
	-- Handling penalty while the slot is empty (fractions / points, like ModDef).
	whenEmpty: { recoil: number?, ergonomics: number?, adsTime: number? }?,
}

-- Static definition of a weapon part (a "mod"). Item data (size, weight,
-- price) lives in Items.luau under the same id, category "Mod", modSlot = slot.
-- Fractions are relative changes: recoil = -0.12 means 12% less recoil.
export type ModDef = {
	id: string,
	slot: ModSlot, -- the slot type this part occupies
	-- Parents it mounts on: weapon ids, platform ids or part ids, matched against
	-- the parent part and the weapon. nil = any slot that accepts its type and tags.
	fits: { string }?,
	tags: { string }?, -- e.g. "thread_556", "mini_dot", "barrel_short"
	platform: string?, -- parts of a platform (barrels) let children fit by platform
	slots: { SlotDef }?, -- child slots this part adds
	conflicts: { string }?, -- part ids or tags that can't be installed at the same time
	length: number?, -- studs, for procedural models (barrels, handguards)
	recoil: number?, -- fraction, applies to vertical and horizontal
	ergonomics: number?, -- points (+/-), weapon ergonomics is 0-100
	adsTime: number?, -- fraction
	loudness: number?, -- multiplier on gunshot loudness (suppressor ~0.3)
	velocity: number?, -- fraction on muzzle velocity
	spread: number?, -- fraction on the weapon's spread (accuracy: -0.1 = 10% tighter)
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
	spread: number, -- multiplier on the weapon's spread (barrels)
	adsFov: number, -- camera FOV while aiming
	magnification: number,
	reticle: Reticle?,
	suppressed: boolean,
	light: boolean,
	laser: boolean,
}

-- Modular gear (GearParts.luau, GearMods.luau) ------------------------------

-- What a gear part does. Pouch kinds only differ in looks and grid size.
export type GearPartKind =
	"shroud"
	| "nvg"
	| "light"
	| "strobe"
	| "counterweight"
	| "earpro"
	| "goggles"
	| "patch"
	| "cover"
	| "placard"
	| "pouch"
	| "holster"

-- Static definition of a gear part. Item data (size, weight, price) lives in
-- ItemsGearMods.luau under the same id, category "GearPart".
export type GearPartDef = {
	id: string,
	kind: GearPartKind,
	-- Shell slot names it can go in ("NVG", "LeftChest", ...).
	slots: { string },
	-- Slots that must hold a part before this one fits (NVG needs a Shroud).
	requires: { string }?,
	-- Has two states (NVG up/down, light on/off, strobe on/off).
	toggle: boolean?,
	-- EarPro: hearing multiplier, same scale as a headset's `hearing`.
	hearing: number?,
	-- Helmet balance in kg·studs off the neck: NVGs and lights put weight in
	-- front (+), a counterweight behind (-). GearMods.helmetStats.
	frontLoad: number?,
	-- Pouches: the small grid it adds (lives in the fitted part's `contents`).
	grid: { width: number, height: number }?,
	-- Pouches: extra quick-use keys while fitted on worn gear.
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
