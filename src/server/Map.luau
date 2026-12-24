--!strict
-- Builds the map when the raid server starts: ground, then every area's pieces
-- from src/shared/Map, then the invisible tagged parts other systems read.
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Builder = require(ReplicatedStorage.Shared.Map.Builder)
local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Layout = require(ReplicatedStorage.Shared.Map)
local Plan = require(ReplicatedStorage.Shared.Map.Plan)
local Surfaces = require(ReplicatedStorage.Shared.Map.Surfaces)

local Map = {}

local CELL = 4 -- terrain voxel size
local CHUNK = 64 -- voxels along one side of a terrain write
local DEEP = -28
local HIGH = 60

local folder = Instance.new("Folder")
folder.Name = "Map"

local function ground()
	local terrain = workspace.Terrain
	local kinds: { [string]: Enum.Material } = {}
	for name, surface in Surfaces do
		if surface.terrain then
			kinds[name] = (Enum.Material :: any)[surface.terrain]
			local variant = `ground_{name}`
			if MaterialService:FindFirstChild(variant) then
				MaterialService:SetBaseMaterialOverride(kinds[name], variant)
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
					local height, kind = Ground.height(x, z), kinds[Ground.surface(x, z)]
					for j = 1, rows do
						local low = DEEP + (j - 1) * CELL
						local full = math.clamp((height - low) / CELL, 0, 1)
						if full > 0 then
							materials[i][j][k], fill[i][j][k] = kind, full
						elseif low + CELL / 2 < Ground.WATER then
							materials[i][j][k], fill[i][j][k] = Enum.Material.Water, 1
						end
					end
				end
			end
			local region = Region3.new(Vector3.new(x0, DEEP, z0), Vector3.new(x0 + side, HIGH, z0 + side))
			terrain:WriteVoxels(region, CELL, materials, fill)
		end
		task.wait() -- keep the server answering while it builds
	end
end

-- `only` leaves out everything but the ground and that one area.
function Map.start(only: string?)
	ground()
	for _, area in Layout.areas do
		if only == nil or area.zone == only then
			Builder.build(area.zone, area.build(), true).Parent = folder
		end
	end
	if only == nil then
		for _, area in Layout.between do
			Builder.build(area.zone, area.build(), true).Parent = folder
		end
		Builder.build("Edges", Layout.edges(), true).Parent = folder
	end
	folder.Parent = workspace
	Builder.report("Map")
end

return Map
