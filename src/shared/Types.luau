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
}

export type WeaponSlot = "primary" | "holster"

-- Equipment slots a player can fill. Each holds at most one item.
export type EquipSlot = "primary" | "holster" | "backpack"

-- One concrete item a player owns. `uid` is assigned by the server only.
export type ItemInstance = {
	uid: string,
	defId: string,
	stack: number,
	foundInRaid: boolean,
	-- Weapons: rounds currently in the magazine (hand-loaded mags come in Phase 2).
	loaded: number?,
	-- Containers such as backpacks carry their own grid with them.
	contents: GridState?,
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
