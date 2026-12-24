--!strict
-- Puts the real models on every soldier this client can see. Where each mesh
-- goes is worked out in Shared/Wear/Fit; the models are in
-- ReplicatedStorage.Assets.Wear.<item id>, one MeshPart per piece.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Check = require(ReplicatedStorage.Shared.Wear.Check)
local Fit = require(ReplicatedStorage.Shared.Wear.Fit)
local Shapes = require(ReplicatedStorage.Shared.Wear.Shapes)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

local Wear = {}

local WATCHED = { "Worn", "NightVisionDown", "VisorDown" }

type Meshes = { [string]: MeshPart }

local models: { [string]: Meshes } = {}

local function textured(mesh: MeshPart): boolean
	return mesh.TextureID ~= "" or mesh:FindFirstChildOfClass("SurfaceAppearance") ~= nil
end

local function load(id: string): Meshes
	if models[id] then
		return models[id]
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local wear = assets and assets:FindFirstChild("Wear")
	local source = wear and wear:FindFirstChild(id)
	local meshes: Meshes = {}
	-- There are no stand-ins on purpose: missing gear should be obvious.
	if source == nil then
		warn(`[Wear] no model for {id} in ReplicatedStorage.Assets.Wear`)
	else
		local found: { [string]: Check.Found } = {}
		for _, mesh in source:GetDescendants() do
			if mesh:IsA("MeshPart") then
				meshes[mesh.Name] = mesh
				found[mesh.Name] = { size = mesh.Size, textured = textured(mesh) }
			end
		end
		if RunService:IsStudio() then
			for _, problem in Check.problems(id, found) do
				warn(`[Wear] {id}: {problem}`)
			end
		end
	end
	models[id] = meshes
	return meshes
end

local function dress(character: Model)
	local text = character:GetAttribute("Worn")
	if type(text) ~= "string" then
		return
	end
	local ids = Worn.read(text)
	local gear = Instance.new("Model")
	gear.Name = "Gear"
	local placed = Fit.solve(ids, {
		nightVisionDown = character:GetAttribute("NightVisionDown") == true,
		visorDown = character:GetAttribute("VisorDown") == true,
	})
	for _, piece in placed do
		local body = character:FindFirstChild(piece.body)
		local source = load(piece.item)[piece.name]
		if source == nil or body == nil or not body:IsA("BasePart") then
			continue
		end
		local mesh = source:Clone()
		mesh.Size = piece.size
		mesh.Anchored = false
		mesh.Massless = true
		mesh.CanCollide = false
		mesh.CanTouch = false
		mesh.CanQuery = false -- bullets hit the body underneath
		local lens = (Shapes.get(piece.item) :: any).lens
		if lens and lens.name == piece.name then
			mesh.Transparency = 1 - lens.alpha
			mesh.CastShadow = false
		end
		-- The model is laid out facing -Z; the mesh inside may be turned.
		local offset = piece.offset * source.CFrame.Rotation
		mesh.CFrame = body.CFrame * offset
		local weld = Instance.new("Weld")
		weld.Part0, weld.Part1, weld.C0 = body, mesh, offset
		weld.Parent = mesh
		mesh.Parent = gear
	end
	for _, id in ids do
		-- Cloth moves a little apart at the joints: show its colour, not the body's.
		for name, hex in (Shapes.get(id) and (Shapes.get(id) :: any).tint) or {} do
			local body = character:FindFirstChild(name)
			if body and body:IsA("BasePart") then
				body.Color = Color3.fromHex(hex)
			end
		end
	end
	local old = character:FindFirstChild("Gear")
	gear.Parent = character
	if old then
		old:Destroy()
	end
end

local function checkBody(character: Model)
	local sizes: { [string]: Vector3 } = {}
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") then
			sizes[part.Name] = part.Size
		end
	end
	for _, problem in Check.body(sizes) do
		warn(`[Wear] {character.Name}'s body: {problem}`)
	end
end

local function watch(character: Instance)
	if not character:IsA("Model") then
		return
	end
	-- Several things often change at once, and body parts arrive one by one.
	local waiting = false
	local function soon()
		if waiting then
			return
		end
		waiting = true
		task.defer(function()
			waiting = false
			if character.Parent then
				dress(character)
			end
		end)
	end
	for _, name in WATCHED do
		character:GetAttributeChangedSignal(name):Connect(soon)
	end
	character.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") then
			soon()
		end
	end)
	soon()
	if RunService:IsStudio() then
		task.delay(2, checkBody, character) -- its parts can arrive later
	end
end

function Wear.start()
	CollectionService:GetInstanceAddedSignal("Soldier"):Connect(watch)
	for _, character in CollectionService:GetTagged("Soldier") do
		watch(character)
	end
end

return Wear
