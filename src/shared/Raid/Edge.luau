--!strict
-- Outside the map: a strip of ground where nobody is meant to go. One side is
-- mined, another is watched by a sniper (Map/Plan.border says which).
local Plan = require("../Map/Plan")

export type Danger = "mines" | "snipers"

local Edge = {}

Edge.CALM = 8 -- studs behind the line where nothing happens yet
Edge.STEP = 2.2 -- studs from its middle that set off a mine
local CELL = 9 -- studs; there is up to one mine in each square
local OFTEN = 0.8

-- What waits at this place, and how far behind the line it is.
function Edge.at(x: number, z: number): (Danger?, number)
	local side, deep = "north", -Plan.HALF - z
	local others: { [string]: number } =
		{ south = z - Plan.HALF, west = -Plan.HALF - x, east = x - Plan.HALF }
	for name, out in others do
		if out > deep then
			side, deep = name, out
		end
	end
	return if deep > 0 then Plan.border[side] else nil, deep
end

local function dice(a: number, b: number, seed: number): number
	local wild = math.sin(a * 127.1 + b * 311.7 + seed * 74.7) * 43758.5453
	return wild - math.floor(wild)
end

-- The mine somebody at this place stands on. Every raid (its `seed`) has them
-- somewhere else.
function Edge.mine(x: number, z: number, seed: number): (string?, number, number)
	for i = x // CELL - 1, x // CELL + 1 do
		for j = z // CELL - 1, z // CELL + 1 do
			if dice(i, j, seed) < OFTEN then
				local mx = (i + 0.1 + 0.8 * dice(i, j, seed + 1)) * CELL
				local mz = (j + 0.1 + 0.8 * dice(i, j, seed + 2)) * CELL
				local danger, deep = Edge.at(mx, mz)
				local near = (mx - x) ^ 2 + (mz - z) ^ 2 < Edge.STEP ^ 2
				if near and danger == "mines" and deep > Edge.CALM then
					return `{i}_{j}`, mx, mz
				end
			end
		end
	end
	return nil, x, z
end

return Edge
