--!strict
-- What a gun part is. The lists in Data are written by tools/gunsmith_data.py.

export type Class = "pistol" | "rifle" | "marksman"

-- A place where a part can go, on a gun or on another part.
export type Slot = {
	name: string,
	kinds: { string }, -- what sort of part goes here
	codes: { string }, -- the connections it has; "$family" is the gun's own
	at: Vector3, -- from the origin of what it's on
	mark: Vector3?, -- where to click, when that's another place
	near: Vector3?, -- where a foregrip goes, when `at` is further than an arm reaches
	roll: number?, -- degrees around the barrel: 90 is the left side, 180 is below
	must: boolean?, -- without a part here the gun doesn't fire
	ring: boolean?, -- rings around a scope's tube: `at` is the middle of the tube
	without: { string }?, -- meshes that whatever goes in here leaves off
	instead: { string }?, -- meshes of what this is on that make room for the part
	-- The rail this and the sights next to it stand on: back and front end, Z.
	rail: { number }?,
}

export type Part = {
	id: string, -- also the id of the item
	kind: string,
	brand: string,
	name: string,
	short: string,
	codes: { string }, -- the connections it fits
	slots: { Slot }?,
	-- Can't be on one gun with these: ids, "@suppressor" or "#CODE".
	blocks: { string }?,
	needs: { string }?, -- one of these has to be on the gun: ids, "@dot" or "@scope"
	closes: { string }?, -- places on the gun that are covered while it's on
	hide: { string }?, -- meshes of the gun that come off
	-- Meshes of the gun that sit elsewhere while it is on: a front sight on a cut barrel.
	moves: { [string]: Vector3 }?,
	keeps: { string }?, -- meshes of the gun that stay, though they belong to what it replaces
	class: string?, -- "rifle": not on pistols. "marksman": only on marksman rifles
	place: Vector3?, -- where it sits on the gun, when that isn't the slot itself
	placeOn: { string }?, -- only on these guns, on others the slot is right
	foot: { number }?, -- how much of a rail it takes up: back and front end, Z
	reach: { number }?, -- how far its body goes, past the foot: back and front end, Z
	apart: number?, -- two folding sights: how far apart the model has them
	points: { [string]: Vector3 }?,
	folds: boolean?, -- lies flat under another sight, like the gun's own
	hangs: boolean?, -- its model is under the rail, not on top
	made: boolean?, -- it has a model of its own
	caliber: string?, -- magazines, and barrels that change it
	guns: { string }?, -- magazines
	rounds: number?, -- magazines
}

export type GunSlots = {
	class: Class,
	caliber: string,
	family: { string },
	slots: { Slot },
	factory: { [string]: string }, -- what it comes with, by path ("barrel/muzzle")
	tube: boolean?, -- it has none of its own for a stock to slide on
	post: number?, -- how high its own front sight is, Y
	shift: { [string]: Vector3 }?, -- by path: its own version of the part this is on ends elsewhere
	art: { [string]: { string } }, -- the gun's own meshes, by part id or slot name
}

return nil
