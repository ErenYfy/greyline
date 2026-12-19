--!strict
-- 3D clothing shells over the blocky R15 body: per outfit, a Model in
-- ReplicatedStorage.Assets.Wear.<outfit id> holding MeshParts named after the
-- R15 parts they cover (UpperTorso, LeftUpperArm, ...). Each shell's pivot is
-- the centre of its body part (art/wear3d README), so it is placed with
-- PivotTo(bodyPart.CFrame) and welded on. Looks only: no collision, no hits,
-- no mass. Outfits without shells just wear their Shirt/Pants textures.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WearMesh = {}

-- Standard blocky R15 part sizes the shells were modelled for (studs).
WearMesh.MODEL_SIZES = table.freeze({
	UpperTorso = Vector3.new(2, 1.6, 1),
	LowerTorso = Vector3.new(2, 0.4, 1),
	LeftUpperArm = Vector3.new(1, 1.2, 1),
	RightUpperArm = Vector3.new(1, 1.2, 1),
	LeftLowerArm = Vector3.new(1, 1.1, 1),
	RightLowerArm = Vector3.new(1, 1.1, 1),
	LeftHand = Vector3.new(1, 0.3, 1),
	RightHand = Vector3.new(1, 0.3, 1),
	LeftUpperLeg = Vector3.new(1, 1.2, 1),
	RightUpperLeg = Vector3.new(1, 1.2, 1),
	LeftLowerLeg = Vector3.new(1, 1.2, 1),
	RightLowerLeg = Vector3.new(1, 1.2, 1),
	LeftFoot = Vector3.new(1, 0.3, 1),
	RightFoot = Vector3.new(1, 0.3, 1),
} :: { [string]: Vector3 })

-- Exports from the first art run named the shells from the wrong side (the
-- Blender scene faced +Y, so its "Left" pieces sit on the character's right).
-- Outfits listed here get Left/Right swapped on lookup until they're re-exported.
local SWAPPED_SIDES: { [string]: boolean } = {
	op_mtp = true,
	op_woodland = true,
	op_flecktarn = true,
	op_digital_flora = true,
	op_desert_tan = true,
	op_ranger_green = true,
	op_black = true,
	op_mtp_combat = true,
}

-- Those same exports also face backwards (the importer turned the scene 180
-- degrees about Y), so their shells are turned around when placed.
local TURN = CFrame.Angles(0, math.pi, 0)

-- Extra rotation (in body-part space) a shell of this outfit needs.
function WearMesh.turn(outfitId: string): CFrame
	return if SWAPPED_SIDES[outfitId] == true then TURN else CFrame.identity
end

-- Width of the UpperTorso shell as modelled (studs); used to undo an import
-- scale (FBX metres vs centimetres) when a whole set came in 100x off.
local TORSO_SHELL_WIDTH = 2.144

local function swapSide(name: string): string
	if string.sub(name, 1, 4) == "Left" then
		return "Right" .. string.sub(name, 5)
	elseif string.sub(name, 1, 5) == "Right" then
		return "Left" .. string.sub(name, 6)
	end
	return name
end

type Index = { parts: { [string]: BasePart }, scale: number }
local indexCache: { [Model]: Index } = {}

-- Shells by R15 part name, found anywhere under the set (imports can nest).
local function index(outfitId: string, set: Model): Index
	local cached = indexCache[set]
	if cached ~= nil then
		return cached
	end
	local swap = SWAPPED_SIDES[outfitId] == true
	local parts: { [string]: BasePart } = {}
	for _, d in set:GetDescendants() do
		if d:IsA("BasePart") then
			local name = if swap then swapSide(d.Name) else d.Name
			if WearMesh.MODEL_SIZES[name] ~= nil and parts[name] == nil then
				parts[name] = d
			end
		end
	end
	local scale = 1
	local torso = parts.UpperTorso
	if torso ~= nil then
		local ratio = torso.Size.X / TORSO_SHELL_WIDTH
		if ratio > 3 or ratio < 1 / 3 then
			scale = 1 / ratio
		end
	end
	local result = { parts = parts, scale = scale }
	indexCache[set] = result
	return result
end

-- The shells for an outfit, or nil when it has none.
function WearMesh.shells(outfitId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local wear = assets and assets:FindFirstChild("Wear")
	local set = wear and wear:FindFirstChild(outfitId)
	if set ~= nil and set:IsA("Model") then
		return set
	end
	return nil
end

local function cosmetic(part: BasePart)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = true
end

-- A copy of one shell, scaled from its modelled body-part size to `size`.
function WearMesh.piece(outfitId: string, partName: string, size: Vector3): BasePart?
	local set = WearMesh.shells(outfitId)
	if set == nil then
		return nil
	end
	local found = index(outfitId, set)
	local shell = found.parts[partName]
	if shell == nil then
		return nil
	end
	local copy = shell:Clone()
	for _, child in copy:GetChildren() do
		if child:IsA("BasePart") then
			child:Destroy() -- nested shells of other parts
		end
	end
	copy.Name = partName
	local base = WearMesh.MODEL_SIZES[partName]
	if base ~= nil then
		local k = size / base * found.scale
		copy.Size = copy.Size * k
		copy.PivotOffset = CFrame.new(copy.PivotOffset.Position * k) * copy.PivotOffset.Rotation
	end
	-- PivotTo(bodyPart.CFrame) then lands the shell turned the right way.
	copy.PivotOffset = copy.PivotOffset * WearMesh.turn(outfitId):Inverse()
	cosmetic(copy)
	return copy
end

-- Dress `model` (an R15 character) in the outfit's shells, replacing any put
-- on before. Returns whether the outfit has shells.
function WearMesh.apply(model: Model, outfitId: string): boolean
	local old = model:FindFirstChild("WearShells")
	if old ~= nil then
		old:Destroy()
	end
	local set = WearMesh.shells(outfitId)
	if set == nil then
		return false
	end
	local folder = Instance.new("Folder")
	folder.Name = "WearShells"
	for partName in index(outfitId, set).parts do
		local body = model:FindFirstChild(partName)
		if body == nil or not body:IsA("BasePart") then
			continue
		end
		local copy = WearMesh.piece(outfitId, partName, body.Size)
		if copy == nil then
			continue
		end
		copy:PivotTo(body.CFrame)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = body
		weld.Part1 = copy
		weld.Parent = copy
		copy.Parent = folder
	end
	folder.Parent = model
	return true
end

return table.freeze(WearMesh)
