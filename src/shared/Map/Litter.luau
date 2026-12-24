--!strict
-- Puts the small loose things (see Loose) onto an area that is otherwise done:
-- on tables, and on the floor next to bins, sofas and cartons. The same map
-- always gets the same litter.
local Ground = require("./Ground")
local Props = require("./Props")
local Sketch = require("./Sketch")

local Litter = {}

type Spot = { x: number, y: number, z: number, ids: { string } }

local DRINKS = { "soda_bottle", "water_bottle", "soda_bottle", "tin_can" }
local BOXES = { "small_box", "small_box", "bucket" }
local TRASH = { "soda_bottle", "tin_can", "water_bottle", "small_box" }

-- Free places on and around a model, from its own origin.
local SPOTS: { [string]: { Spot } } = {
	canteen_table = {
		{ x = 0.2, y = 3, z = 0.4, ids = DRINKS },
		{ x = -4.3, y = 3, z = -0.8, ids = DRINKS },
		{ x = 2.6, y = 3, z = -1, ids = DRINKS },
	},
	desk = { { x = 2.6, y = 3.05, z = 1, ids = DRINKS } },
	workbench = { { x = 0.9, y = 3.5, z = 0.7, ids = DRINKS } },
	bin = { { x = 1.7, y = 0, z = 0.5, ids = TRASH }, { x = -1.5, y = 0, z = 1.3, ids = TRASH } },
	dumpster = {
		{ x = 4.4, y = 0, z = 1, ids = BOXES },
		{ x = -4.2, y = 0, z = 1.6, ids = TRASH },
		{ x = 1.2, y = 0, z = 3.1, ids = TRASH },
	},
	bench = { { x = 1.3, y = 0, z = 1.8, ids = DRINKS } },
	sofa = { { x = 2.2, y = 0, z = 2.4, ids = DRINKS }, { x = -0.7, y = 0, z = 2.9, ids = DRINKS } },
	carton_pile = { { x = 2.8, y = 0, z = 0.6, ids = BOXES } },
	wash_trough = { { x = 0, y = 0, z = 2.4, ids = { "bucket" } } },
	kiosk = { { x = 2, y = 0, z = 5.5, ids = TRASH } },
	burning_drum = { { x = 2.1, y = 0, z = 0.8, ids = DRINKS }, { x = -1.4, y = 0, z = 1.9, ids = DRINKS } },
}
local SHARE = 0.55 -- of the places that get something
local ROOM = 0.6 -- studs it stays away from everything else
local LEVEL = 0.12 -- studs a floor may differ

local function roll(x: number, z: number, i: number): number
	local wild = math.sin(x * 12.9898 + z * 78.233 + i * 37.719) * 43758.5453
	return wild - math.floor(wild)
end

type Block = {
	x: number,
	z: number,
	low: number,
	high: number,
	hx: number,
	hz: number,
	c: number,
	s: number,
}

local function block(piece: Sketch.Piece): Block?
	local turn = math.rad(piece.turn[2])
	local c, s = math.cos(turn), math.sin(turn)
	if piece.kind == "box" then
		if piece.turn[1] ~= 0 or piece.turn[3] ~= 0 then
			-- Leaning: as big as it can be.
			local r = math.max(piece.size[1], piece.size[2], piece.size[3]) / 2
			return {
				x = piece.at[1],
				z = piece.at[3],
				low = piece.at[2] - r,
				high = piece.at[2] + r,
				hx = r,
				hz = r,
				c = 1,
				s = 0,
			}
		end
		local hx, hy, hz = piece.size[1] / 2, piece.size[2] / 2, piece.size[3] / 2
		local y = piece.at[2]
		return {
			x = piece.at[1],
			z = piece.at[3],
			low = y - hy,
			high = y + hy,
			hx = hx,
			hz = hz,
			c = c,
			s = s,
		}
	elseif piece.kind ~= "prop" then
		return nil
	end
	local prop, k = Props[piece.id], piece.size[1]
	if prop == nil then
		return nil
	end
	local mx, mz = (prop.low[1] + prop.high[1]) / 2 * k, (prop.low[3] + prop.high[3]) / 2 * k
	return {
		x = piece.at[1] + mx * c + mz * s,
		z = piece.at[3] - mx * s + mz * c,
		low = piece.at[2] + prop.low[2] * k,
		high = piece.at[2] + prop.high[2] * k,
		hx = (prop.high[1] - prop.low[1]) / 2 * k,
		hz = (prop.high[3] - prop.low[3]) / 2 * k,
		c = c,
		s = s,
	}
end

local function over(b: Block, x: number, z: number, room: number): boolean
	local dx, dz = x - b.x, z - b.z
	return math.abs(dx * b.c - dz * b.s) < b.hx + room and math.abs(dx * b.s + dz * b.c) < b.hz + room
end

-- Free, and with a floor under it.
local function fits(blocks: { Block }, x: number, y: number, z: number): boolean
	local held = math.abs(Ground.height(x, z) - y) < LEVEL
	for _, b in blocks do
		if b.high > y + 0.15 and b.low < y + 1.1 and over(b, x, z, ROOM) then
			return false
		end
		held = held or (math.abs(b.high - y) < LEVEL and over(b, x, z, -0.3))
	end
	return held
end

function Litter.add(sketch: Sketch.Sketch)
	local blocks: { Block } = {}
	for _, piece in sketch.pieces do
		local b = block(piece)
		if b then
			table.insert(blocks, b)
		end
	end
	for _, piece in table.clone(sketch.pieces) do
		local spots = if piece.kind == "prop" then SPOTS[piece.id] else nil
		if spots == nil then
			continue
		end
		local turn = math.rad(piece.turn[2])
		local c, s = math.cos(turn), math.sin(turn)
		for i, spot in spots do
			local chance = roll(piece.at[1], piece.at[3], i)
			if chance > SHARE then
				continue
			end
			local x = piece.at[1] + spot.x * c + spot.z * s
			local z = piece.at[3] - spot.x * s + spot.z * c
			local y = piece.at[2] + spot.y
			if spot.y > 0 or fits(blocks, x, y, z) then
				local id = spot.ids[1 + math.floor(chance / SHARE * #spot.ids) % #spot.ids]
				sketch:prop(
					id,
					x - sketch.origin[1],
					y - sketch.origin[2],
					z - sketch.origin[3],
					math.floor(chance * 7919) % 360
				)
			end
		end
	end
end

return Litter
