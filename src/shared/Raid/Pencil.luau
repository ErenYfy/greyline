--!strict
-- What a soldier draws on their own map: a cross somewhere, with a word if they want.
-- It stays from raid to raid, and the squad sees it on theirs.
export type Kind = "cross" | "meet" | "loot" | "danger"
export type Mark = { x: number, z: number, kind: Kind }
-- Of one person. `name` is nil when it's your own.
export type Sheet = { who: number, name: string?, marks: { Mark } }

local Pencil = {}

Pencil.MOST = 10 -- on one map. The oldest goes when there are more
Pencil.KINDS = {
	{ id = "cross", name = "Cross" },
	{ id = "meet", name = "Meet here" },
	{ id = "loot", name = "Loot" },
	{ id = "danger", name = "Danger" },
} :: { { id: Kind, name: string } }

function Pencil.word(kind: Kind): string?
	for _, one in Pencil.KINDS do
		if one.id == kind then
			return if kind == "cross" then nil else one.name
		end
	end
	return nil
end

function Pencil.known(kind: unknown): boolean
	for _, one in Pencil.KINDS do
		if one.id == kind then
			return true
		end
	end
	return false
end

-- The one nearest to a point, no further than `reach` studs.
function Pencil.near(marks: { Mark }, x: number, z: number, reach: number): Mark?
	local best: Mark?, least = nil, reach
	for _, mark in marks do
		local far = math.sqrt((mark.x - x) ^ 2 + (mark.z - z) ^ 2)
		if far <= least then
			best, least = mark, far
		end
	end
	return best
end

-- In whole studs: that is finer than anybody can draw.
function Pencil.draw(marks: { Mark }, x: number, z: number, kind: Kind)
	local mark: Mark = { x = math.floor(x + 0.5), z = math.floor(z + 0.5), kind = kind }
	Pencil.rub(marks, mark.x, mark.z)
	table.insert(marks, mark)
	while #marks > Pencil.MOST do
		table.remove(marks, 1)
	end
end

function Pencil.rub(marks: { Mark }, x: number, z: number)
	local mark = Pencil.near(marks, x, z, 1)
	local at = if mark then table.find(marks, mark) else nil
	if at then
		table.remove(marks, at)
	end
end

return Pencil
