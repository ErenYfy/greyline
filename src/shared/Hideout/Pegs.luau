--!strict
-- Where your own things hang in the hideout: guns on the gun wall, trophies on
-- the shelves of their boards. Corners puts the walls up from the same numbers.
local Spots = require("./Spots")

type Wall = { x: number, deep: number, y: number, turn: number, scale: number }

-- `turn` is what the wall faces, 0 south.
export type Peg = { at: { number }, turn: number }

local Pegs = {}

local RACK, BOARD = 0.97, 0.86

local racks: { Wall } = {
	{ x = -3.75, deep = 7.9, y = 1.4, turn = 0, scale = RACK },
	{ x = 3.75, deep = 7.9, y = 1.4, turn = 0, scale = RACK },
	{ x = 7.5, deep = 3.9, y = 1.4, turn = -90, scale = RACK },
}
local boards: { Wall } = {
	{ x = -2.25, deep = 5.88, y = 2, turn = 0, scale = BOARD },
	{ x = 2.25, deep = 5.88, y = 2, turn = 0, scale = BOARD },
	{ x = 0, deep = 5.88, y = 6.6, turn = 0, scale = BOARD },
}

-- The walls of a level. A single one hangs in the middle.
local function up(walls: { Wall }, level: number): { Wall }
	if level == 1 then
		local one = table.clone(walls[1])
		one.x = 0
		return { one }
	end
	return table.move(walls, 1, level, 1, {})
end

function Pegs.racks(level: number): { Wall }
	return up(racks, level)
end

function Pegs.boards(level: number): { Wall }
	return up(boards, level)
end

-- Places on each wall: to the right of its middle, up from its foot, out of it.
-- The ones before your eyes come first.
local GUNS = { { 0, 4.25 }, { 0, 2.6 }, { 0, 5.9 }, { 0, 0.95 } }
local SHELVES = { { -1.2, 2.53 }, { 1.2, 2.53 }, { -1.2, 0.58 }, { 1.2, 0.58 } }

local function pegs(id: string, walls: { Wall }, places: { { number } }, out: number): { Peg }
	local spot, list = Spots.spot(id), {}
	for _, wall in walls do
		local turn = spot.turn + wall.turn
		local a = math.rad(turn)
		local x, z = Spots.at(spot, wall.x, wall.deep)
		for _, place in places do
			local right, off = place[1] * wall.scale, out * wall.scale
			table.insert(list, {
				at = {
					x + right * math.cos(a) + off * math.sin(a),
					spot.y + wall.y + place[2] * wall.scale,
					z - right * math.sin(a) + off * math.cos(a),
				},
				turn = turn,
			})
		end
	end
	return list
end

-- Middles of the guns.
function Pegs.guns(level: number): { Peg }
	return pegs("guns", Pegs.racks(level), GUNS, 0.42)
end

-- Tops of the shelves.
function Pegs.trophies(level: number): { Peg }
	return pegs("trophies", Pegs.boards(level), SHELVES, 0.3)
end

return Pegs
