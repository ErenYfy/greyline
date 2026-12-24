--!strict
-- Where everything is in the hideout: its stations, its floors and how high
-- they are. What stands there is in Stations, Corners and Place.
--
-- Studs: +X east, +Y up, +Z south, the hall's floor middle is the origin. The
-- way in is in the west; along the north wall are medical and workbench on a
-- platform, the server deck above them and the generator down on the floor. The
-- stash is in the south west, the water pit in the south east, and the middle
-- is where you live. Behind the east wall lie the shooting range, south of it
-- washroom, scrubber and hatch, and north of it the tunnel somebody walled up.

-- How high a low partition is at the back of a station and at its front.
type Side = { back: number, front: number }

export type Spot = {
	id: string,
	x: number, -- middle of its open front
	z: number,
	turn: number, -- 0 with its back to the north, 90 west, -90 east, 180 south
	y: number, -- its floor
	wide: number?, -- half of its width, WIDE when missing
	deep: number?, -- DEEP when missing
	behind: string?, -- not to be seen before this station is finished
	left: Side?, -- nil where the shelter's own wall is
	right: Side?,
}

-- A piece of floor. With `to` it is a stair along `axis`, from `y` to `to`.
export type Floor = {
	x: { number },
	z: { number },
	y: number,
	to: number?,
	axis: ("x" | "z")?,
}

local Spots = {}

Spots.HIGH = 12 -- of a station
Spots.TOP = 20 -- of the hall
Spots.WIDE = 12 -- half of a station's width
Spots.DEEP = 22
Spots.HALL = { x = 48, north = -36, south = 30 } -- `x` is half of its length
Spots.RANGE = { from = 49, to = 139, z = 6 }
Spots.WING = { from = 49, to = 81, north = -7, south = 7 } -- behind the east wall, on both sides of the range
Spots.BREACH = { from = -13, to = -8, high = 8 } -- the hole in it, for whoever breaks it open

Spots.UP, Spots.DECK, Spots.PIT = 2.4, 4.8, -2.4 -- platform, deck and water pit

local UP, DECK, PIT = Spots.UP, Spots.DECK, Spots.PIT
local WIDE, DEEP, HALL, RANGE, WING = Spots.WIDE, Spots.DEEP, Spots.HALL, Spots.RANGE, Spots.WING

Spots.spots = {
	{
		id = "medical",
		x = -36,
		z = -14,
		turn = 0,
		y = UP,
		right = { back = 8, front = 3.2 },
	},
	{
		id = "workbench",
		x = -12,
		z = -14,
		turn = 0,
		y = UP,
		left = { back = 8, front = 3.2 },
		right = { back = 9.4, front = 5.6 },
	},
	{
		id = "server",
		x = 12,
		z = -14,
		turn = 0,
		y = DECK,
		left = { back = 7, front = 3.2 },
		right = { back = 7, front = 3.2 },
	},
	{
		id = "generator",
		x = 36,
		z = -14,
		turn = 0,
		y = 0,
		left = { back = 11.8, front = 8 },
	},
	{ id = "stash", x = -26, z = 18, turn = 90, y = 0, right = { back = 8, front = 3.2 } },
	{ id = "water", x = 26, z = 18, turn = -90, y = PIT, left = { back = 9.4, front = 5.6 } },
	-- The small ones, in the hall.
	{ id = "door", x = -44, z = 0, turn = 90, y = 0, wide = 5.5, deep = 4 },
	{ id = "light", x = -42, z = 2.6, turn = 180, y = 0, wide = 4, deep = 3.4 },
	{ id = "runner", x = -32.5, z = 1.6, turn = 180, y = 0, wide = 4, deep = 4.2 },
	{ id = "vents", x = 28.5, z = -10.8, turn = 90, y = 0, wide = 3, deep = 4.4 },
	{ id = "heat", x = 2, z = 12, turn = 0, y = 0, wide = 3.5, deep = 6 },
	{ id = "rest", x = -11, z = 19.5, turn = 180, y = 0, wide = 14.5, deep = 10.5 },
	{ id = "kitchen", x = 11.2, z = 21, turn = 180, y = 0, wide = 7, deep = 9 },
	{ id = "still", x = 22, z = 25, turn = 180, y = 0, wide = 3.6, deep = 5 },
	{ id = "library", x = -9, z = -3.6, turn = 0, y = 0, wide = 6, deep = 4.4 },
	{ id = "intel", x = 14, z = -2.6, turn = 0, y = 0, wide = 8, deep = 5.4 },
	{ id = "solar", x = 40.8, z = 2.4, turn = 180, y = 0, wide = 3.8, deep = 3.4 },
	{ id = "range", x = 43.5, z = 0, turn = -90, y = 0, wide = 3, deep = 4.5 },
	{ id = "wall", x = 44, z = -10.5, turn = -90, y = 0, wide = 3.3, deep = 4 },
	-- South of the range.
	{ id = "washroom", x = 60, z = 22, turn = 90, y = 0, wide = 8, deep = 11 },
	{ id = "filter", x = 71, z = 24, turn = -90, y = 0, wide = 6, deep = 10 },
	{ id = "hatch", x = 71, z = 12.5, turn = -90, y = 0, wide = 4.5, deep = 10 },
	-- North of it, once the wall is gone.
	{ id = "gym", x = 57.5, z = -24, turn = 0, y = 0, wide = 8.3, deep = 12, behind = "wall" },
	{ id = "trophies", x = 55, z = -18.5, turn = 90, y = 0, wide = 4.5, deep = 6, behind = "wall" },
	{ id = "guns", x = 73.4, z = -28, turn = 0, y = 0, wide = 7.5, deep = 8, behind = "wall" },
	{ id = "gear", x = 74, z = -19.5, turn = -90, y = 0, wide = 6.5, deep = 7, behind = "wall" },
} :: { Spot }

-- Later ones lie on top of earlier ones.
Spots.floors = {
	{ x = { -48, 48 }, z = { -36, 30 }, y = 0 },
	{ x = { 48, RANGE.to }, z = { -RANGE.z, RANGE.z }, y = 0 },
	{ x = { 48, WING.to }, z = { HALL.north, HALL.south }, y = 0 },
	{ x = { -48, 0 }, z = { -36, -8 }, y = UP },
	{ x = { 0, 24 }, z = { -36, -8 }, y = DECK },
	{ x = { 26, 48 }, z = { 6, 30 }, y = PIT },
	{ x = { -28, -18 }, z = { -8, -3.6 }, y = UP, to = 0, axis = "z" },
	{ x = { -4.4, 0 }, z = { -12.8, -8 }, y = UP, to = DECK, axis = "x" },
	{ x = { 26, 30.4 }, z = { 14.5, 21.5 }, y = 0, to = PIT, axis = "x" },
} :: { Floor }

function Spots.spot(id: string): Spot
	for _, spot in Spots.spots do
		if spot.id == id then
			return spot
		end
	end
	error(`no room {id}`)
end

-- Half of its width, and how deep it is.
function Spots.size(spot: Spot): (number, number)
	return spot.wide or WIDE, spot.deep or DEEP
end

-- A point of a station in the hideout: `x` from its middle, to the right for
-- someone who looks in from the front, `deep` from its front.
function Spots.at(spot: Spot, x: number, deep: number): (number, number)
	if spot.turn == 90 then
		return spot.x - deep, spot.z - x
	elseif spot.turn == -90 then
		return spot.x + deep, spot.z + x
	elseif spot.turn == 180 then
		return spot.x - x, spot.z + deep
	end
	return spot.x + x, spot.z - deep
end

-- Which station a point is in, or nil. `front` studs before one count too, for
-- the nearest when there are several.
function Spots.inside(x: number, z: number, front: number?): string?
	local best: string?, nearest = nil, front or 0
	for _, spot in Spots.spots do
		local dx, dz = x - spot.x, z - spot.z
		local side, deep = dx, -dz
		if spot.turn == 90 then
			side, deep = -dz, -dx
		elseif spot.turn == -90 then
			side, deep = dz, dx
		elseif spot.turn == 180 then
			side, deep = -dx, dz
		end
		local wide, back = Spots.size(spot)
		if math.abs(side) < wide and deep < back and -deep < nearest then
			best, nearest = spot.id, math.max(0, -deep)
		end
	end
	return best
end

-- How high the floor is.
function Spots.floor(x: number, z: number): number
	for i = #Spots.floors, 1, -1 do
		local floor = Spots.floors[i]
		if x >= floor.x[1] and x <= floor.x[2] and z >= floor.z[1] and z <= floor.z[2] then
			if floor.to and floor.axis then
				local from, to = floor.x, x
				if floor.axis == "z" then
					from, to = floor.z, z
				end
				return floor.y + (floor.to - floor.y) * (to - from[1]) / (from[2] - from[1])
			end
			return floor.y
		end
	end
	return 0
end

return Spots
