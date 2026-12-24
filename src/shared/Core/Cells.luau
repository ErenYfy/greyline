--!strict
-- Finds the few things near a place or a line without looking at all of them.
-- The ground is cut into squares; height is left to whoever asks.
local Cells = {}
Cells.__index = Cells

export type Cells<T> = typeof(setmetatable(
	{} :: { size: number, squares: { [string]: { T } }, homes: { [T]: string } },
	Cells
))

function Cells.new(size: number): Cells<any>
	return setmetatable({ size = size, squares = {}, homes = {} }, Cells) :: any
end

local function key(i: number, j: number): string
	return `{i},{j}`
end

-- Puts a thing at a place, or moves it there.
function Cells.put(self: Cells<any>, thing: any, at: Vector3)
	Cells.remove(self, thing)
	local home = key(at.X // self.size, at.Z // self.size)
	self.homes[thing] = home
	self.squares[home] = self.squares[home] or {}
	table.insert(self.squares[home], thing)
end

function Cells.remove(self: Cells<any>, thing: any)
	local home = self.homes[thing]
	if home then
		local square = self.squares[home]
		square[table.find(square, thing) :: number] = square[#square]
		square[#square] = nil
		self.homes[thing] = nil
	end
end

-- Everything that may be within `reach` studs of the line between two places,
-- and some that isn't.
function Cells.along(self: Cells<any>, from: Vector3, to: Vector3, reach: number): { any }
	local found = {}
	local size = self.size
	for i = (math.min(from.X, to.X) - reach) // size, (math.max(from.X, to.X) + reach) // size do
		for j = (math.min(from.Z, to.Z) - reach) // size, (math.max(from.Z, to.Z) + reach) // size do
			local square = self.squares[key(i, j)]
			if square then
				table.move(square, 1, #square, #found + 1, found)
			end
		end
	end
	return found
end

function Cells.near(self: Cells<any>, at: Vector3, reach: number): { any }
	return Cells.along(self, at, at, reach)
end

return Cells
