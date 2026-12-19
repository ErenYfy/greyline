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
end

-- A copy of one shell, scaled from its modelled body-part size to `size`.
function WearMesh.piece(outfitId: string, partName: string, size: Vector3): BasePart?
	local set = WearMesh.shells(outfitId)
	local shell = set and set:FindFirstChild(partName)
	if shell == nil or not shell:IsA("BasePart") then
		return nil
	end
	local copy = shell:Clone()
	local base = WearMesh.MODEL_SIZES[partName]
	if base ~= nil then
		local k = size / base
		copy.Size = copy.Size * k
		copy.PivotOffset = CFrame.new(copy.PivotOffset.Position * k) * copy.PivotOffset.Rotation
	end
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
	for _, shell in set:GetChildren() do
		if not shell:IsA("BasePart") then
			continue
		end
		local body = model:FindFirstChild(shell.Name)
		if body == nil or not body:IsA("BasePart") then
			continue
		end
		local copy = WearMesh.piece(outfitId, shell.Name, body.Size)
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
