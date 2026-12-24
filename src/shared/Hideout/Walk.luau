--!strict
-- Walking through the hideout. Only the player's own screen knows about it: no
-- character, no server. What stops you is worked out from the same plain data
-- the rooms are built from (Hideout/Place), so the specs can walk it too.
local Place = require("./Place")
local Props = require("../Map/Props")
local Sketch = require("../Map/Sketch")

-- A box standing on the floor, turned round its middle.
export type Solid = { x: number, z: number, w: number, d: number, cos: number, sin: number }

local Walk = {}

Walk.EYE = 5.3
Walk.SPEED = 9
Walk.RUN = 15
Walk.THICK = 1 -- half of a person
Walk.START = { x = -32, z = 0, turn = -90 } -- by the blast door, looking down the hall

local STEP = 0.7 -- lower than this is stepped over
local HEAD = 5.6

local function solid(x: number, z: number, w: number, d: number, turn: number): Solid
	local a = math.rad(turn)
	return { x = x, z = z, w = w / 2, d = d / 2, cos = math.cos(a), sin = math.sin(a) }
end

local function of(piece: Sketch.Piece): Solid?
	local x, y, z = piece.at[1], piece.at[2], piece.at[3]
	if piece.kind == "box" then
		local low, high = y - piece.size[2] / 2, y + piece.size[2] / 2
		if not piece.solid or high < STEP or low > HEAD then
			return nil
		end
		return solid(x, z, piece.size[1], piece.size[3], piece.turn[2])
	elseif piece.kind == "prop" then
		local prop = Props[piece.id]
		local s = piece.size[1]
		if prop == nil or prop.collide == "none" then
			return nil
		elseif y + prop.high[2] * s < STEP or y + prop.low[2] * s > HEAD then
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
			piece.turn[2]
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

-- Pushes a person out of one solid. The way out is the shortest one.
local function out(it: Solid, x: number, z: number): (number, number, boolean)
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
	for _, it in solids do
		local _, _, hit = out(it, x, z)
		if hit then
			return false
		end
	end
	return true
end

-- Deeper in something than a hair.
local function inside(solids: { Solid }, x: number, z: number): boolean
	for _, it in solids do
		local px, pz = out(it, x, z)
		if math.abs(px - x) + math.abs(pz - z) > 0.02 then
			return true
		end
	end
	return false
end

-- One step from x, z by dx, dz, sliding along whatever is in the way.
function Walk.step(solids: { Solid }, x: number, z: number, dx: number, dz: number): (number, number)
	local long = math.sqrt(dx * dx + dz * dz)
	local parts = math.max(1, math.ceil(long / 0.5)) -- never through something thin
	for _ = 1, parts do
		local fromX, fromZ = x, z
		x += dx / parts
		z += dz / parts
		for _ = 1, 3 do
			local moved = false
			for _, it in solids do
				local hit
				x, z, hit = out(it, x, z)
				moved = moved or hit
			end
			if not moved then
				break
			end
		end
		if inside(solids, x, z) then -- squeezed between two things: stay
			return fromX, fromZ
		end
	end
	return x, z
end

-- The room you can use from here, or nil.
function Walk.near(x: number, z: number): string?
	local id = Place.inside(x, z)
	if id then
		return id
	end
	-- From the hall, through the opening.
	for _, spot in Place.spots do
		local px, pz = Place.at(spot, 0, 0)
		if (x - px) ^ 2 + (z - pz) ^ 2 < 4 ^ 2 then
			return spot.id
		end
	end
	return nil
end

-- The room a click from above lands in. `from` is the eye, `way` where it looks.
function Walk.pointed(from: { number }, way: { number }): string?
	if way[2] > -0.05 then
		return nil
	end
	local far = -from[2] / way[2]
	return Place.inside(from[1] + way[1] * far, from[3] + way[3] * far)
end

return Walk
