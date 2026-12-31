--!strict
-- The map as plain data: the whole layout, plus every area built so far.
local Apartments = require("@self/Areas/Apartments")
local Border = require("@self/Areas/Border")
local Canal = require("@self/Areas/Canal")
local Checkpoint = require("@self/Areas/Checkpoint")
local Docks = require("@self/Areas/Docks")
local EastBridge = require("@self/Areas/EastBridge")
local Factory = require("@self/Areas/Factory")
local Fields = require("@self/Areas/Fields")
local GasStation = require("@self/Areas/GasStation")
local Ground = require("@self/Ground")
local Litter = require("@self/Litter")
local Plan = require("@self/Plan")
local Places = require("@self/Areas/Places")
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

-- The same area with small loose things lying about in it.
local function lived(area: Area): Area
	local copy = table.clone(area)
	copy.build = function()
		local sketch = area.build()
		Litter.add(sketch)
		return sketch
	end
	return copy
end

Map.areas = {} :: { Area }
for _, area in
	{
		GasStation,
		Town,
		Apartments,
		RailYard,
		Factory,
		Docks,
		Canal,
		EastBridge,
		Sawmill,
		RadioHill,
		Checkpoint,
	} :: { Area }
do
	table.insert(Map.areas, lived(area))
end

table.move(Places, 1, #Places, #Map.areas + 1, Map.areas) -- the small ones in between

-- Laid out but not dressed: walls, rooms, cover and marks are final, models are
-- still missing (Wanted.luau). The server doesn't build these. When an area is
-- finished it moves up to `areas`.
Map.planned = {} :: { Area }

-- Barns, ruins, boulders and trees in the open land.
Map.fields = Fields :: Area

-- Everything between the areas, over the whole map. The server builds it too.
Map.between = { Roads, Fields, Woods, Border } :: { Area }

-- What the part of the map is called that somebody is in, if it has a name.
function Map.where(at: Vector3): string?
	for _, area in Map.areas do
		local b = area.bounds
		if at.X >= b.x0 and at.X <= b.x1 and at.Z >= b.z0 and at.Z <= b.z1 then
			return area.zone
		end
	end
	return nil
end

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
