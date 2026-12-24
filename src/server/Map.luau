--!strict
-- Builds the map when the raid server starts: ground, then every area's pieces
-- from src/shared/Map, then the invisible tagged parts other systems read.
--
-- Props are cloned from ReplicatedStorage.Assets.Props.<id>. A prop that isn't
-- in the game yet is left out and named in one warning; nothing stands in.
local MaterialService = game:GetService("MaterialService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Fragile = require(ReplicatedStorage.Shared.Map.Fragile)
local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Lamps = require(ReplicatedStorage.Shared.Map.Lamps)
local Layout = require(ReplicatedStorage.Shared.Map)
local Loose = require(ReplicatedStorage.Shared.Map.Loose)
local Places = require(ReplicatedStorage.Shared.Ai.Places)
local Plan = require(ReplicatedStorage.Shared.Map.Plan)
local Props = require(ReplicatedStorage.Shared.Map.Props)
local Sketch = require(ReplicatedStorage.Shared.Map.Sketch)
local Surfaces = require(ReplicatedStorage.Shared.Map.Surfaces)

local Map = {}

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

-- A shadow costs as much as drawing the thing again. Skirting boards, cables and
-- small junk go without.
local function shades(size: Vector3): boolean
	local thin = math.min(size.X, size.Y, size.Z)
	return size.X + size.Y + size.Z - thin - math.max(size.X, size.Y, size.Z) >= 1
end

local function box(piece: Sketch.Piece): Instance
	local part = base(piece.id, Vector3.new(piece.size[1], piece.size[2], piece.size[3]), place(piece))
	dress(part, piece.id)
	part.Color = colour(piece.colour)
	part.Transparency = piece.clear
	part.CanCollide = piece.solid
	part.CanQuery = piece.solid and piece.clear < 1 -- sight and shots pass what can't be seen
	part.CastShadow = piece.clear < 0.2 and shades(part.Size)
	if piece.id == "glass" and piece.solid then
		part.CanQuery = false -- like the panes of window models
		part:AddTag("Window")
	end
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

-- Trees: only the trunk stops people, sight and bullets, as wide as this. Each
-- player's own Client/Trees draws the tree on it, whole or light.
local TRUNKS: { [string]: number } =
	{ spruce_tall = 1.7, spruce_mid = 1.3, spruce_small = 0.8, birch_tall = 1.4, birch_mid = 1 }

local function trunk(piece: Sketch.Piece): Part
	local wide, high = TRUNKS[piece.id] * piece.size[1], 14 * piece.size[1]
	local part = base("Trunk", Vector3.new(wide, high, wide), place(piece) * CFrame.new(0, high / 2, 0))
	part.Material = Enum.Material.Wood
	part.Transparency = 1
	part.CastShadow = false
	part:SetAttribute("Prop", piece.id)
	part:SetAttribute("Size", piece.size[1])
	part:AddTag("Tree")
	return part
end

-- One model of the map, ready to be put into it. Nil when it isn't in the game yet.
function Map.model(id: string, at: CFrame, scale: number): Model?
	local source = asset("Props", id)
	if source == nil then
		return nil
	end
	local model = source:Clone() :: Model
	local collide = Props[id].collide
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanTouch = false
			part.CanCollide = collide ~= "none"
			part.CastShadow = part.Transparency < 0.2 and shades(part.Size)
			-- Leaves, netting and window panes let sight and bullets through.
			local pane = collide == "window" and string.sub(part.Name, 1, 5) == "glass"
			local thin = string.sub(part.Name, 1, 5) == "leaf_" or part.Name == "netting"
			part.CanQuery = not thin and not pane
			if thin then
				part.CanCollide = part.Name == "netting"
			end
		end
	end
	if scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:PivotTo(at)
	return model
end

local function prop(piece: Sketch.Piece): Instance?
	if TRUNKS[piece.id] then
		asset("Props", `{piece.id}_far`) -- names it in the warning when it is missing
		return if asset("Props", piece.id) then trunk(piece) else nil
	end
	local model = Map.model(piece.id, place(piece), piece.size[1])
	if model then
		-- What reacts to being shot is found by its tag, see server/Breakables.
		if Fragile.window(piece.id) then
			model:AddTag("Window")
		elseif Fragile.LAMPS[piece.id] then
			model:AddTag("LampModel")
		elseif Loose[piece.id] then
			model:AddTag("Loose")
		end
	end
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
	truss:AddTag("Ladder")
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

-- Lamps `outside` are only on when it is dark.
local function lamp(light: Sketch.Light, parent: Instance, outside: boolean)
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
	-- Client/Nearby switches on what is near (and `Night` ones only in the dark), with shadows on the nearest.
	source.Enabled, source.Shadows = false, false
	if light.bulb then
		part:SetAttribute("Bulb", Vector3.new(light.bulb[1], light.bulb[2], light.bulb[3]))
	end
	if outside then
		part:SetAttribute("Night", true)
	end
	source.Parent = part
	part:AddTag("MapLamp")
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
		rest()
	end
	Places.add(sketch.openings)
	for _, light in sketch.lights do
		lamp(light, area, false)
	end
	for _, light in Lamps.of(sketch) do
		lamp(light, area, true)
	end
	for _, point in sketch.marks do
		mark(point, area)
	end
	area.Parent = folder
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
			rest()
		end
	end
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
