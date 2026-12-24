--!strict
-- The map as plain data: the whole layout, plus every area built so far.
local Apartments = require("@self/Areas/Apartments")
local Canal = require("@self/Areas/Canal")
local Checkpoint = require("@self/Areas/Checkpoint")
local Docks = require("@self/Areas/Docks")
local EastBridge = require("@self/Areas/EastBridge")
local Factory = require("@self/Areas/Factory")
local GasStation = require("@self/Areas/GasStation")
local Ground = require("@self/Ground")
local Plan = require("@self/Plan")
local RadioHill = require("@self/Areas/RadioHill")
local RailYard = require("@self/Areas/RailYard")
local Roads = require("@self/Areas/Roads")
local Sawmill = require("@self/Areas/Sawmill")
local Sketch = require("@self/Sketch")
local Town = require("@self/Areas/Town")
local Woods = require("@self/Areas/Woods")

export type Area = {
	zone: string,
	bounds: { x0: number, z0: number, x1: number, z1: number },
	middle: { number },
	build: () -> Sketch.Sketch,
}

local Map = {}

Map.areas = { GasStation, Town, Apartments } :: { Area }

-- Laid out but not dressed: walls, rooms, cover and marks are final, models are
-- still missing (Wanted.luau). The server doesn't build these. When an area is
-- finished it moves up to `areas`.
Map.planned = {
	Factory,
	RailYard,
	Docks,
	Canal,
	EastBridge,
	Sawmill,
	RadioHill,
	Checkpoint,
} :: { Area }

-- Everything between the areas.
Map.between = { Roads, Woods } :: { Area }

-- Laid out but not dressed: walls, rooms, cover and marks are final, models are
-- still missing (Wanted.luau). The server doesn't build these. When an area is
-- finished it moves up to `areas`.
Map.planned = {
	Factory,
	RailYard,
	Town,
	Apartments,
	Docks,
	Canal,
	EastBridge,
	Sawmill,
	RadioHill,
	Checkpoint,
} :: { Area }

-- Everything between the areas.
Map.between = { Roads, Woods } :: { Area }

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
