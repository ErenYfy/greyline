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
	roll: number?, -- degrees around the barrel: 90 is the left side, 180 is below
	must: boolean?, -- without a part here the gun doesn't fire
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
	class: string?, -- "rifle": not on pistols. "marksman": only on marksman rifles
	place: Vector3?, -- where it sits on the gun, when that isn't the slot itself
	points: { [string]: Vector3 }?,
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
	art: { [string]: { string } }, -- the gun's own meshes, by part id or slot name
}

return nil
