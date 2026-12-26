--!strict
-- Lays things out on a table in rows, the big ones at the back.
export type Size = { w: number, d: number }
-- From the middle of the table, z to the front. What is longer than wide, like a
-- gun, is `turned` a quarter: tables are wide.
export type Spot = { x: number, z: number, turned: boolean }

local Spread = {}

local GAP = 0.18

type Row = { list: { number }, w: number, d: number }

-- How much bigger a thing is shown: a coin would hardly be seen from there. The
-- longest side counts, or a can gets taller than a camera. A rifle longer than
-- the `room` is shown a little smaller.
function Spread.grow(size: Vector3, small: number, most: number, room: number): number
	return math.min(
		math.clamp(small / math.max(size.X, size.Y, size.Z), 1, most),
		room / math.max(size.X, size.Z)
	)
end

-- A place for each, or false where no room was left.
function Spread.lay(given: { Size }, wide: number, deep: number): { Spot | false }
	local sizes: { Size } = {}
	for i, size in given do
		sizes[i] = { w = math.max(size.w, size.d), d = math.min(size.w, size.d) }
	end
	local order: { number } = {}
	local spots: { Spot | false } = {}
	for i in sizes do
		order[i], spots[i] = i, false
	end
	table.sort(order, function(a: number, b: number): boolean
		local one, two = sizes[a], sizes[b]
		return if one.d == two.d then a < b else one.d > two.d
	end)
	local rows: { Row } = {}
	local used = 0
	for _, i in order do
		local size = sizes[i]
		local home: Row? = nil
		for _, row in rows do
			if row.w + GAP + size.w <= wide and size.d <= row.d then
				home = row
				break
			end
		end
		if home then
			table.insert(home.list, i)
			home.w += GAP + size.w
		elseif size.w <= wide and used + size.d <= deep then
			table.insert(rows, { list = { i }, w = size.w, d = size.d })
			used += size.d + GAP
		end
	end
	-- What is left between the rows and the things is shared out evenly.
	local free = math.max(0, deep - (used - GAP)) / (#rows + 1)
	local z = -deep / 2 + free
	for _, row in rows do
		local between = math.min(0.7, (wide - row.w) / (#row.list + 1))
		local x = -(row.w + between * (#row.list - 1)) / 2
		for _, i in row.list do
			spots[i] = { x = x + sizes[i].w / 2, z = z + row.d / 2, turned = given[i].d > given[i].w }
			x += sizes[i].w + GAP + between
		end
		z += row.d + GAP + free
	end
	return spots
end

return Spread
