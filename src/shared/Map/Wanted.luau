--!strict
-- Models the planned areas need that nobody has made yet, with the size each
-- one takes up in the layout: `w` across, `h` high, `d` front to back, in studs
-- (3.57 to a metre). The origin is on the floor in the middle, front to +Z.
-- When a model exists it moves to Props.luau, with the same name.

export type Wanted = { w: number, h: number, d: number, lift: number?, what: string }

local Wanted: { [string]: Wanted } = {
	-- Streets and yards
	-- Apartment blocks
	-- Shops, offices, public rooms
	-- Containers with loot
	-- Factory
	-- Rail yard
	-- Sawmill and fields
	-- Radio hill and checkpoint
}

return Wanted
