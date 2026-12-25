--!strict
-- Builds the map when the raid server starts: ground, then every area's pieces
-- from src/shared/Map, then the invisible tagged parts other systems read.
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Layout = require(ReplicatedStorage.Shared.Map)
local Places = require(ReplicatedStorage.Shared.Ai.Places)
local Plan = require(ReplicatedStorage.Shared.Map.Plan)
local Sketch = require(ReplicatedStorage.Shared.Map.Sketch)
local Surfaces = require(ReplicatedStorage.Shared.Map.Surfaces)

local Map = {}

Map.model = Builder.model

local CELL = 4 -- terrain voxel size
local CHUNK = 64 -- voxels along one side of a terrain write
local DEEP = -28
local HIGH = 60
local WORK = 0.1 -- seconds of building between pauses

local folder = Instance.new("Folder")
folder.Name = "Map"

local rested = 0

-- Without pauses the whole server stands still until the map is built, and Studio
-- stops a script that works too long.
local function rest()
	if os.clock() - rested > WORK then
		task.wait()
		rested = os.clock()
	end
end

-- How full a voxel has to be for the surface to come out at `height`. Roblox
-- draws it from the middle of the voxel up, not from its bottom.
local function filled(height: number, low: number): number
	return math.clamp((height - low - CELL / 2) / CELL, 0, 1)
end

local function ground()
	local terrain = workspace.Terrain
	local kinds: { [string]: Enum.Material } = {}
	for name, surface in Surfaces do
		if surface.terrain then
			kinds[name] = (Enum.Material :: any)[surface.terrain]
			local variant = `ground_{name}`
			if MaterialService:FindFirstChild(variant) then
				MaterialService:SetBaseMaterialOverride(kinds[name], variant)
				-- Terrain multiplies a picture with its material's own colour,
				-- which would make our coloured pictures nearly black.
				terrain:SetMaterialColor(kinds[name], Color3.new(1, 1, 1))
			end
		end
	end
	local rows = (HIGH - DEEP) / CELL
	local side = CHUNK * CELL
	for x0 = -Plan.OUTER, Plan.OUTER - 1, side do
		for z0 = -Plan.OUTER, Plan.OUTER - 1, side do
			local materials = table.create(CHUNK) :: any
			local fill = table.create(CHUNK) :: any
			for i = 1, CHUNK do
				materials[i], fill[i] = table.create(rows), table.create(rows)
				for j = 1, rows do
					materials[i][j] = table.create(CHUNK, Enum.Material.Air)
					fill[i][j] = table.create(CHUNK, 0)
				end
			end
			for i = 1, CHUNK do
				for k = 1, CHUNK do
					local x, z = x0 + (i - 0.5) * CELL, z0 + (k - 0.5) * CELL
					local height, surface = Ground.at(x, z)
					local kind = kinds[surface]
					for j = 1, rows do
						local low = DEEP + (j - 1) * CELL
						local full = filled(height, low)
						-- Water does start at the bottom of its voxel.
						local wet = math.clamp((Ground.WATER - low) / CELL, 0, 1)
						if full > 0 then
							materials[i][j][k], fill[i][j][k] = kind, full
						elseif wet > 0 then
							materials[i][j][k], fill[i][j][k] = Enum.Material.Water, wet
						end
					end
				end
			end
			local region = Region3.new(Vector3.new(x0, DEEP, z0), Vector3.new(x0 + side, HIGH, z0 + side))
			terrain:WriteVoxels(region, CELL, materials, fill)
			rest()
		end
	end
end

-- The enemies learn where its doors, windows and stairs are.
local function build(zone: string, sketch: Sketch.Sketch)
	Builder.build(zone, sketch, true, rest).Parent = folder
	Places.add(sketch.openings)
end

-- `only` leaves out everything but the ground and that one area.
function Map.start(only: string?)
	rested = os.clock()
	ground()
	for _, area in Layout.areas do
		if only == nil or area.zone == only then
			build(area.zone, area.build())
		end
	end
	if only == nil then
		for _, area in Layout.between do
			build(area.zone, area.build())
		end
		build("Edges", Layout.edges())
	end
	folder.Parent = workspace
	Builder.report("Map")
end

return Map
