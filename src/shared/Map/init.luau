--!strict
-- The map as plain data: the whole layout, plus every area built so far.
local GasStation = require("@self/Areas/GasStation")
local Ground = require("@self/Ground")
local Plan = require("@self/Plan")
local Sketch = require("@self/Sketch")

export type Area = {
	zone: string,
	bounds: { x0: number, z0: number, x1: number, z1: number },
	middle: { number },
	build: () -> Sketch.Sketch,
}

local Map = {}

Map.areas = { GasStation } :: { Area }

-- Player spawns and extracts belong to the whole map, not to one area.
function Map.edges(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	for _, spawn in Plan.spawns do
		local x, z = spawn[1], spawn[2]
		-- Face the middle of the map.
		s:mark("PlayerSpawn", x, Ground.height(x, z), z, nil, math.deg(math.atan2(x, z)))
	end
	for _, extract in Plan.extracts do
		local y = Ground.height(extract.x, extract.z)
		s:mark("Extract", extract.x, y + 6, extract.z, { Id = extract.id }, 0, { 28, 16, 28 })
	end
	return s
end

return Map
