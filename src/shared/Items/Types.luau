--!strict
-- What an item is. Every system (inventory, guns, health, traders, loot) reads
-- items through these types, so change them only together with docs/SYSTEMS.md.

-- One kind of item. Written once in Items, the same for every player.
export type Def = {
	id: string,
	name: string,
	short: string, -- fits on an inventory tile
	size: { w: number, h: number }, -- grid cells, not turned
	weight: number, -- kg, empty
	price: number, -- Marks
	stack: number, -- 1 when it doesn't stack
	slots: { Slot }, -- where it can be worn; empty for most items
	grids: { { w: number, h: number } }?, -- space inside: bags, rigs, cases
	-- Storage cases: which things go in, by what they do ("ammo", "magazine",
	-- "key"), or "any". They only hold something while they lie in the stash.
	keeps: { string }?,
	carry: boolean?, -- this one also works in a raid
	pack: { id: string, count: number }?, -- a closed box; opening it gives these
	partSlots: { Slot }?, -- helmets and mounts: what can be fitted
	fits: { string }?, -- fitted parts: the ids they go on
	-- What it does. One entry per thing it can do, each read by one system.
	gun: string?, -- id in Guns
	grenade: string?, -- id in Grenades
	melee: string?, -- id in Melee
	part: string?, -- goes on a gun: id in Gunsmith
	guns: { string }?, -- gun parts: every gun it can end up on
	magazine: { caliber: string, size: number, fits: { string } }?,
	-- Guns loaded round by round: what goes in, besides the one in the chamber.
	holds: { caliber: string, size: number }?,
	ammo: Ammo?,
	armor: Armor?,
	medical: Medical?,
	hearing: number?, -- headsets: how much louder quiet sounds get
	bangs: number?, -- headsets: share of a bang that still deafens
	shade: number?, -- eyewear and gas masks: share of a flash kept out of the eyes
	food: { energy: number, water: number, time: number }?,
	key: { uses: number, part: string? }?, -- `part` of the map its door is in (Map/Here)
	quest: boolean?, -- good for nothing but quests (Items/There)
	money: boolean?,
	special: boolean?, -- goes in the special slots, which are kept after dying
	trophy: boolean?, -- only bosses have one: never loot, in no shop
	goods: ("tool" | "valuable")?, -- no use of its own; which trader wants it
}

export type Slot =
	"primary"
	| "secondary"
	| "holster"
	| "melee"
	| "helmet"
	| "headset"
	| "eyes"
	| "face"
	| "armor"
	| "rig"
	| "backpack"
	| "armband"
	| "secure"
	| "tag" -- on bodies: who it was
	| "special1"
	| "special2"
	| "special3"
	| "magazine" -- on a gun
	-- On a helmet, night vision on its mount.
	| "mount"
	| "nightVision"
	| "light"
	| "visor"
	| "ears"
	| "jaw"
	| "plate"
	| "cover"

export type Ammo = {
	caliber: string,
	damage: number, -- flesh damage at the muzzle
	penetration: number, -- 0 to 100, against armor class * 10
	armorDamage: number, -- 0 to 1, how fast it wears armor down
	pellets: number?, -- how many fly out of one shell; damage is for each
	scatter: number?, -- degrees they spread, on top of the gun's own
	speed: number, -- multiplier on the gun's muzzle speed
}

export type Zone = "head" | "thorax" | "stomach" | "leftArm" | "rightArm" | "leftLeg" | "rightLeg"

-- One side of the head or torso. The head has all but "side", the torso only
-- front, back and side.
export type Area = "front" | "back" | "side" | "top" | "ears" | "face" | "jaw"

export type Armor = {
	class: number, -- 1 to 6
	durability: number,
	zones: { Zone },
	covers: { Area }?, -- which sides of the head or torso; nothing means all
	ricochet: number?, -- 0 to 1, chance a weak round glances off a helmet
}

export type Medical = {
	time: number, -- seconds to use
	uses: number, -- counted down only when it has no `heals`
	heals: number?, -- health points in the whole item, counted down as they're used
	fixes: { Trouble },
	relief: number?, -- painkillers: seconds without pain
}

export type Trouble = "lightBleed" | "heavyBleed" | "fracture" | "pain" | "destroyed"

-- The thing somebody is just getting out of what they search: where and how big,
-- not what.
export type Finding = {
	holder: string,
	slot: Slot?,
	grid: number?,
	x: number,
	y: number,
	w: number,
	h: number,
	time: number, -- seconds it takes
	till: number, -- server time
}

-- One real item that somebody has. Plain data only, because it is saved.
export type Item = {
	uid: string, -- unique for ever; two items with one uid means a cheat or a bug
	id: string,
	count: number?, -- stacks
	rounds: { string }?, -- magazines and guns loaded round by round: ammo ids, the last one is fired first
	freeRounds: number?, -- magazines: how many of the rounds came with the free start kit
	chamber: string?, -- guns: the ammo id in the chamber
	durability: number?,
	uses: number?, -- what's left of a medical item (uses, or health points) or a key
	found: boolean?, -- found in this raid
	issued: boolean?, -- from the free start kit; traders don't pay for it
	insured: number?, -- user id of who paid for it
	tag: { name: string, level: number }?, -- a soldier's tag: who they were
	label: number?, -- what its owner wrote on it, see Inventory/Labels
	locked: boolean?, -- its owner keeps it: not sold, swapped or built with
	stays: { string }?, -- a body: what is seen on it but can't be taken
	searching: boolean?, -- only on a client: there is more in it to find
	finding: Finding?, -- only on a client: what turns up next in it
	parts: { [string]: Item }?, -- guns and helmets: what is fitted, by slot
	grids: { { Placed } }?, -- what is inside, one list per grid
}

export type Placed = { x: number, y: number, turned: boolean, item: Item }

return nil
