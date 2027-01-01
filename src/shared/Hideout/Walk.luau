--!strict
-- Walking through the hideout. Only the player's own screen knows about it: no
-- character, no server. What stops you is worked out from the same plain data
-- the rooms are built from (Hideout/Place), so the specs can walk it too.
local Place = require("./Place")
local Props = require("../Map/Props")
local Sketch = require("../Map/Sketch")

-- A box from `low` to `high`, turned round its middle.
export type Solid = {
	x: number,
	z: number,
	w: number,
	d: number,
	cos: number,
	sin: number,
	low: number,
	high: number,
}

local Walk = {}

Walk.EYE = 5.3
Walk.SPEED = 9
Walk.RUN = 15
Walk.THICK = 1 -- half of a person
Walk.START = { x = -40, z = 0, turn = -90 } -- by the blast door, looking down the hall
Walk.CLICK = 5 -- studs before a station that still count as there

local STEP = 0.7 -- lower than this is stepped over
local HEAD = 5.6
-- What one looks at counts from further off. Without this the key named the neighbour
-- of a gun wall one stood six studs before.
local AHEAD = 16
local PIT = 3 -- one looks down into the water room from the steps before it
local EAST = 48 -- the wall the rooms behind the hall begin at, nothing is used through it
local LOOK = math.rad(10) -- stations this close together in the view: the nearer one

local BESIDE = math.rad(70) -- with its front this close it may be at the edge of the view, not behind

local function solid(
	x: number,
	z: number,
	w: number,
	d: number,
	turn: number,
	low: number,
	high: number
): Solid
	local a = math.rad(turn)
	return {
		x = x,
		z = z,
		w = w / 2,
		d = d / 2,
		cos = math.cos(a),
		sin = math.sin(a),
		low = low,
		high = high,
	}
end

local function of(piece: Sketch.Piece): Solid?
	local x, y, z = piece.at[1], piece.at[2], piece.at[3]
	if piece.kind == "box" then
		local low, high = y - piece.size[2] / 2, y + piece.size[2] / 2
		if not piece.solid then
			return nil
		end
		return solid(x, z, piece.size[1], piece.size[3], piece.turn[2], low, high)
	elseif piece.kind == "prop" then
		local prop = Props[piece.id]
		local s = piece.size[1]
		if prop == nil or prop.collide == "none" then
			return nil
		end
		local a = math.rad(piece.turn[2])
		local mx = (prop.low[1] + prop.high[1]) / 2 * s
		local mz = (prop.low[3] + prop.high[3]) / 2 * s
		return solid(
			x + mx * math.cos(a) + mz * math.sin(a),
			z - mx * math.sin(a) + mz * math.cos(a),
			(prop.high[1] - prop.low[1]) * s,
			(prop.high[3] - prop.low[3]) * s,
			piece.turn[2],
			y + prop.low[2] * s,
			y + prop.high[2] * s
		)
	end
	return nil
end

-- Everything in these parts of the hideout that stops a person.
function Walk.solids(parts: { Place.Part }): { Solid }
	local list: { Solid } = {}
	for _, part in parts do
		for _, sketch in { part.main, part.near, part.fire } do
			for _, piece in sketch.pieces do
				local found = of(piece)
				if found then
					table.insert(list, found)
				end
			end
		end
	end
	return list
end

-- Pushes a person whose feet are at `y` out of one solid, the shortest way.
local function out(it: Solid, x: number, z: number, y: number): (number, number, boolean)
	if it.high < y + STEP or it.low > y + HEAD then
		return x, z, false
	end
	local dx, dz = x - it.x, z - it.z
	-- Into the solid's own space.
	local lx, lz = dx * it.cos - dz * it.sin, dx * it.sin + dz * it.cos
	local nx, nz = math.clamp(lx, -it.w, it.w), math.clamp(lz, -it.d, it.d)
	local ox, oz = lx - nx, lz - nz
	local far = math.sqrt(ox * ox + oz * oz)
	if far >= Walk.THICK then
		return x, z, false
	elseif far > 1e-6 then
		lx, lz = nx + ox / far * Walk.THICK, nz + oz / far * Walk.THICK
	elseif it.w - math.abs(lx) < it.d - math.abs(lz) then
		lx = (if lx < 0 then -1 else 1) * (it.w + Walk.THICK)
	else
		lz = (if lz < 0 then -1 else 1) * (it.d + Walk.THICK)
	end
	return it.x + lx * it.cos + lz * it.sin, it.z - lx * it.sin + lz * it.cos, true
end

function Walk.free(solids: { Solid }, x: number, z: number): boolean
	local y = Place.floor(x, z)
	for _, it in solids do
		local _, _, hit = out(it, x, z, y)
		if hit then
			return false
		end
	end
	return true
end

-- Deeper in something than a hair.
local function inside(solids: { Solid }, x: number, z: number): boolean
	local y = Place.floor(x, z)
	for _, it in solids do
		local px, pz = out(it, x, z, y)
		if math.abs(px - x) + math.abs(pz - z) > 0.02 then
			return true
		end
	end
	return false
end

-- One step from x, z by dx, dz, sliding along whatever is in the way.
local function go(solids: { Solid }, x: number, z: number, dx: number, dz: number): (number, number)
	local fromX, fromZ, y = x, z, Place.floor(x, z)
	x += dx
	z += dz
	for _ = 1, 3 do
		local moved = false
		for _, it in solids do
			local hit
			x, z, hit = out(it, x, z, y)
			moved = moved or hit
		end
		if not moved then
			break
		end
	end
	-- Not up or down an edge, and not into two things at once: stay.
	if math.abs(Place.floor(x, z) - y) > STEP or inside(solids, x, z) then
		return fromX, fromZ
	end
	return x, z
end

function Walk.step(solids: { Solid }, x: number, z: number, dx: number, dz: number): (number, number)
	local parts = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / 0.5)) -- never through something thin
	for _ = 1, parts do
		local nx, nz = go(solids, x, z, dx / parts, dz / parts)
		if nx == x and nz == z then -- along an edge, one way at a time
			nx, nz = go(solids, x, z, dx / parts, 0)
			if nx == x and nz == z then
				nx, nz = go(solids, x, z, 0, dz / parts)
			end
		end
		x, z = nx, nz
	end
	return x, z
end

-- How far the back of a station is from the middle of the view, in radians, and how far
-- away it is there.
local function aside(spot: Place.Spot, x: number, z: number, way: number): (number, number)
	local wide, deep = Place.size(spot)
	local least, far = math.huge, 0
	local from: number? = nil
	for i = -4, 4 do
		local px, pz = Place.at(spot, wide * i / 4, deep)
		local dx, dz = px - x, pz - z
		local off = (math.atan2(dx, dz) - way + math.pi) % (2 * math.pi) - math.pi
		local away = math.sqrt(dx * dx + dz * dz)
		-- The middle of the view lies between this point and the last one.
		if from and from * off <= 0 and math.abs(from - off) < math.pi then
			return 0, away
		end
		from = off
		if math.abs(off) < least then
			least, far = math.abs(off), away
		end
	end
	return least, far
end

-- The station you can use from here, or nil. Of several the one you look at: `way` is
-- where to, as atan2(x, z).
function Walk.near(x: number, z: number, way: number?): string?
	local best: string?, least = nil, math.huge
	for _, spot in Place.spots do
		local wide, deep = Place.size(spot)
		local dx, dz = Place.at(spot, 0, 0)
		local sx, sz = Place.at(spot, 1, 0)
		local bx, bz = Place.at(spot, 0, 1)
		local side = (x - dx) * (sx - dx) + (z - dz) * (sz - dz)
		local into = (x - dx) * (bx - dx) + (z - dz) * (bz - dz)
		-- Not from the floor below its edge.
		local over = Place.floor(x, z) - spot.y
		if
			(x > EAST) == (spot.x > EAST)
			and math.abs(side) < wide
			and into < deep
			and -into < (if way then AHEAD else Walk.CLICK)
			and (math.abs(over) < 1 or way ~= nil and spot.y < 0 and over > 0 and over < PIT)
		then
			local bad = math.max(0, -into)
			if way then
				local off, far = aside(spot, x, z, way)
				if off >= (if -into >= Walk.CLICK then LOOK elseif into < 0 then BESIDE else math.huge) then
					continue
				end
				bad = math.floor(off / LOOK) * 100 + far
			end
			if bad < least then
				best, least = spot.id, bad
			end
		end
	end
	return best
end

-- The station a click from above lands in. `from` is the eye, `way` where it
-- looks, `levels` what is built: nobody clicks on what they don't know of.
function Walk.pointed(from: { number }, way: { number }, levels: { [string]: number }): string?
	if way[2] > -0.05 then
		return nil
	end
	for _, spot in Place.spots do
		if not Place.known(spot.id, levels) then
			continue
		end
		local far = (spot.y - from[2]) / way[2]
		if Place.inside(from[1] + way[1] * far, from[3] + way[3] * far) == spot.id then
			return spot.id
		end
	end
	return nil
end

return Walk
