--!strict
-- Where wild things grow. The same spot always gets the same plants, so the
-- server never has to send grass: each player draws what is near them.
local Ground = require("./Ground")

export type Plant = { id: string, x: number, z: number, turn: number, scale: number }

local Scatter = {}

Scatter.CELL = 6 -- studs between grass patches

-- A fixed random number from 0 to 1 for a spot. n picks another one.
local function chance(x: number, z: number, n: number): number
	local v = math.sin(x * 127.1 + z * 311.7 + n * 74.7) * 43758.5453
	return v - math.floor(v)
end

-- The grass patch in one cell, if there is one.
function Scatter.grass(cx: number, cz: number): Plant?
	local x = (cx + chance(cx, cz, 1)) * Scatter.CELL
	local z = (cz + chance(cx, cz, 2)) * Scatter.CELL
	local road = Ground.offRoad(x, z)
	local pad = Ground.offPad(x, z)
	local edge = math.min(road, pad)
	if edge < 2.5 or Ground.height(x, z) < Ground.WATER + 1 then
		return nil
	end
	local lush = math.noise(x / 33, z / 33, 2.2) + 0.5
	local pick = chance(cx, cz, 3)
	if pick > lush * 0.75 + 0.42 then
		return nil
	end
	local tall = edge > 9 and lush > 0.42
	return {
		id = if tall then "grass_a" else "grass_b",
		x = x,
		z = z,
		turn = chance(cx, cz, 4) * 360,
		scale = 0.75 + chance(cx, cz, 5) * 0.55,
	}
end

-- Trees and bushes inside a rectangle. They block bullets and sight, so the
-- server places them. `thick` runs from 0 (field) to 1 (forest).
function Scatter.trees(
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	thick: (x: number, z: number) -> number
): { Plant }
	local found: { Plant } = {}
	local step = 13
	for cx = math.floor(x0 / step), math.floor(x1 / step) do
		for cz = math.floor(z0 / step), math.floor(z1 / step) do
			local x = (cx + 0.15 + chance(cx, cz, 11) * 0.7) * step
			local z = (cz + 0.15 + chance(cx, cz, 12) * 0.7) * step
			local inside = x >= x0 and x < x1 and z >= z0 and z < z1
			local clear = math.min(Ground.offRoad(x, z) - 14, Ground.offPad(x, z) - 7)
			if inside and clear > 0 and chance(cx, cz, 13) < thick(x, z) then
				local kind = chance(cx, cz, 14)
				local id = if kind < 0.34
					then "spruce_tall"
					elseif kind < 0.56 then "spruce_mid"
					elseif kind < 0.68 then "spruce_small"
					elseif kind < 0.8 then "birch_tall"
					elseif kind < 0.9 then "birch_mid"
					else "shrub"
				table.insert(found, {
					id = id,
					x = x,
					z = z,
					turn = chance(cx, cz, 15) * 360,
					scale = 0.85 + chance(cx, cz, 16) * 0.35,
				})
			end
		end
	end
	return found
end

return Scatter
