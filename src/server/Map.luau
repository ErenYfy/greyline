--!strict
-- Builds the map when the raid server starts: ground, then every area's pieces
-- from src/shared/Map, then the invisible tagged parts other systems read.
--
-- Props are cloned from ReplicatedStorage.Assets.Props.<id>. A prop that isn't
-- in the game yet is left out and named in one warning; nothing stands in.
local Lighting = game:GetService("Lighting")
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Layout = require(ReplicatedStorage.Shared.Map)
local Plan = require(ReplicatedStorage.Shared.Map.Plan)
local Props = require(ReplicatedStorage.Shared.Map.Props)
local Sketch = require(ReplicatedStorage.Shared.Map.Sketch)
local Surfaces = require(ReplicatedStorage.Shared.Map.Surfaces)

local Map = {}

local CELL = 4 -- terrain voxel size
local CHUNK = 64 -- voxels along one side of a terrain write
local DEEP = -28
local HIGH = 60

local folder = Instance.new("Folder")
folder.Name = "Map"

local function colour(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function place(piece: Sketch.Piece): CFrame
	return CFrame.new(piece.at[1], piece.at[2], piece.at[3])
		* CFrame.fromOrientation(math.rad(piece.turn[1]), math.rad(piece.turn[2]), math.rad(piece.turn[3]))
end

-- Our own surface pictures live in MaterialService under the surface's name.
-- Until they are there, the built-in material shows.
local function dress(part: BasePart, surface: string)
	local info = Surfaces[surface]
	part.Material = (Enum.Material :: any)[info.base]
	if MaterialService:FindFirstChild(surface) then
		part.MaterialVariant = surface
	end
end

local function base(name: string, size: Vector3, at: CFrame): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanTouch = false
	part.Size = size
	part.CFrame = at
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function box(piece: Sketch.Piece): Instance
	local part = base(piece.id, Vector3.new(piece.size[1], piece.size[2], piece.size[3]), place(piece))
	dress(part, piece.id)
	part.Color = colour(piece.colour)
	part.Transparency = piece.clear
	part.CanCollide = piece.solid
	part.CanQuery = piece.solid
	part.CastShadow = piece.clear < 0.2
	return part
end

local missing: { [string]: boolean } = {}

local function asset(kind: string, id: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local shelf = assets and assets:FindFirstChild(kind)
	local found = shelf and shelf:FindFirstChild(id)
	if found == nil then
		missing[`{kind}/{id}`] = true
	end
	return found
end

local function prop(piece: Sketch.Piece): Instance?
	local source = asset("Props", piece.id)
	if source == nil then
		return nil
	end
	local model = source:Clone() :: Model
	local collide = Props[piece.id].collide
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanTouch = false
			part.CanCollide = collide ~= "none"
			-- Leaves and netting let sight and bullets through.
			local thin = string.sub(part.Name, 1, 5) == "leaf_" or part.Name == "netting"
			part.CanQuery = not thin
			if thin then
				part.CanCollide = part.Name == "netting"
			end
		end
	end
	if piece.size[1] ~= 1 then
		model:ScaleTo(piece.size[1])
	end
	model:PivotTo(place(piece))
	return model
end

local function overlay(piece: Sketch.Piece): Instance?
	local source = asset("Overlays", piece.id)
	if source == nil then
		return nil
	end
	local part = base(piece.id, Vector3.new(piece.size[1], piece.size[2], 0.05), place(piece))
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	local picture = source:Clone() :: Decal
	-- A piece's front is +Z, which Roblox calls the back.
	picture.Face = Enum.NormalId.Back
	picture.Parent = part
	return part
end

local function climb(piece: Sketch.Piece): Instance
	local truss = Instance.new("TrussPart")
	truss.Name = "Ladder"
	truss.Anchored = true
	truss.Size = Vector3.new(2, piece.size[2], 2)
	truss.CFrame = place(piece)
	truss.Transparency = 1
	truss.CanQuery = false
	truss.CastShadow = false
	return truss
end

local BUILD: { [string]: (Sketch.Piece) -> Instance? } =
	{ box = box, prop = prop, overlay = overlay, climb = climb }

local function mark(point: Sketch.Mark, parent: Instance)
	local at = CFrame.new(point.at[1], point.at[2], point.at[3]) * CFrame.Angles(0, math.rad(point.turn), 0)
	local part = base(point.tag, Vector3.new(point.size[1], point.size[2], point.size[3]), at)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	for name, value in point.attributes do
		part:SetAttribute(name, value)
	end
	part:AddTag(point.tag)
	part.Parent = parent
end

local function lamp(light: Sketch.Light, parent: Instance)
	local part = base("Lamp", Vector3.new(0.2, 0.2, 0.2), CFrame.new(light.at[1], light.at[2], light.at[3]))
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CastShadow = false
	local source: any
	if light.cone then
		source = Instance.new("SpotLight")
		source.Face = Enum.NormalId.Bottom
		source.Angle = light.cone
	else
		source = Instance.new("PointLight")
	end
	source.Range = light.range
	source.Brightness = light.bright
	source.Color = colour(light.colour)
	source.Shadows = true
	source.Parent = part
	part.Parent = parent
end

local function build(name: string, sketch: Sketch.Sketch)
	local area = Instance.new("Folder")
	area.Name = name
	for _, piece in sketch.pieces do
		local made = BUILD[piece.kind](piece)
		if made then
			made.Parent = area
		end
	end
	for _, light in sketch.lights do
		lamp(light, area)
	end
	for _, point in sketch.marks do
		mark(point, area)
	end
	area.Parent = folder
end

local function ground()
	local terrain = workspace.Terrain
	terrain.Decoration = false -- our own grass grows on the client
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
	for x0 = -Plan.HALF, Plan.HALF - 1, side do
		for z0 = -Plan.HALF, Plan.HALF - 1, side do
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

-- Late autumn, just after rain: a low warm sun through thin cloud.
local function sky()
	Lighting.ClockTime = 15.6
	Lighting.GeographicLatitude = 58
	Lighting.Brightness = 2.4
	Lighting.Ambient = Color3.fromRGB(44, 47, 52)
	Lighting.OutdoorAmbient = Color3.fromRGB(104, 112, 122)
	Lighting.ExposureCompensation = 0.1
	local air = Instance.new("Atmosphere")
	air.Density = 0.36
	air.Offset = 0.1
	air.Color = Color3.fromRGB(186, 194, 200)
	air.Decay = Color3.fromRGB(122, 126, 130)
	air.Haze = 2.1
	air.Parent = Lighting
	local clouds = Instance.new("Clouds")
	clouds.Cover = 0.78
	clouds.Density = 0.62
	clouds.Color = Color3.fromRGB(214, 217, 220)
	clouds.Parent = workspace.Terrain
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Contrast = 0.08
	grade.Saturation = -0.12
	grade.TintColor = Color3.fromRGB(255, 250, 242)
	grade.Parent = Lighting
end

function Map.start()
	sky()
	ground()
	for _, area in Layout.areas do
		build(area.zone, area.build())
	end
	build("Edges", Layout.edges())
	folder.Parent = workspace
	local names = {}
	for name in missing do
		table.insert(names, name)
	end
	if #names > 0 then
		table.sort(names)
		warn(`[Map] {#names} models or pictures are not in the game yet: {table.concat(names, ", ")}`)
	end
end

return Map
