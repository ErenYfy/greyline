-- Run in Roblox Studio (edit mode, command bar or Studio MCP run_code) after
-- importing art/wear3d/<id>/<id>.fbx into Workspace. Prepares the import for
-- src/shared/WearMesh.luau: Model ReplicatedStorage.Assets.Wear.<id> whose
-- direct children are the 14 R15-named MeshParts, pivots at the body-part
-- centres, cosmetic physics flags. Prints a report; does not save the place.
--
-- SWAP_SIDES: the Blender scenes face +Y with the "Left*" objects at +X,
-- which is the character's RIGHT side, so every Left/Right shell is the
-- mirror of what its name says (outer pockets/patches would face inward).
-- Swapping the names on import puts each shell on the side it was modelled
-- for. Set false once build_outfit.py is fixed to name them correctly.

local OUTFIT = "op_mtp"
local SWAP_SIDES = false -- true only for FBX exported before the build_outfit.py export fix

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PARTS = {
	"UpperTorso", "LowerTorso",
	"LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot",
	"RightUpperLeg", "RightLowerLeg", "RightFoot",
}

-- Shell bounding-box size in studs (Roblox axes X, Y, Z) and the body-part
-- centre relative to the bbox centre, from op_mtp.blend (Blender (x,y,z) ->
-- Roblox (x, z, -y)), before any side swap.
local BLEND = {
	UpperTorso = { size = Vector3.new(2.144, 1.802, 1.182), pivot = Vector3.new(0, -0.069, 0) },
	LowerTorso = { size = Vector3.new(2.112, 0.46, 1.158), pivot = Vector3.new(0, 0, 0.001) },
	LeftUpperArm = { size = Vector3.new(1.156, 1.271, 1.152), pivot = Vector3.new(-0.002, -0.003, 0) },
	LeftLowerArm = { size = Vector3.new(1.154, 1.209, 1.148), pivot = Vector3.new(-0.003, 0.023, 0) },
	LeftHand = { size = Vector3.new(1.136, 0.375, 1.136), pivot = Vector3.new(0, 0.007, 0) },
	LeftUpperLeg = { size = Vector3.new(1.138, 1.264, 1.123), pivot = Vector3.new(-0.01, 0, 0.002) },
	LeftLowerLeg = { size = Vector3.new(1.154, 1.289, 1.157), pivot = Vector3.new(0, 0.012, 0.001) },
	LeftFoot = { size = Vector3.new(1.158, 0.369, 1.159), pivot = Vector3.new(0, -0.002, 0) },
}
for _, n in { "UpperArm", "LowerArm", "Hand", "UpperLeg", "LowerLeg", "Foot" } do
	local l = BLEND["Left" .. n]
	BLEND["Right" .. n] = { size = l.size, pivot = Vector3.new(-l.pivot.X, l.pivot.Y, l.pivot.Z) }
end

local function fmt(v: Vector3): string
	return string.format("%.3f, %.3f, %.3f", v.X, v.Y, v.Z)
end

local src = workspace:FindFirstChild(OUTFIT)
assert(src, "Workspace." .. OUTFIT .. " not found")
local pivot = src:GetPivot()

print(("== %s: descendants (relative to model pivot)"):format(OUTFIT))
local meshes: { [string]: MeshPart } = {}
for _, d in src:GetDescendants() do
	local line = ("%s  %s"):format(d:GetFullName(), d.ClassName)
	if d:IsA("BasePart") then
		local rel = pivot:ToObjectSpace(d.CFrame)
		local rx, ry, rz = rel:ToOrientation()
		line ..= ("  size(%s) pos(%s) rot(%.1f, %.1f, %.1f)"):format(fmt(d.Size), fmt(rel.Position), math.deg(rx), math.deg(ry), math.deg(rz))
	end
	if d:IsA("MeshPart") then
		line ..= ("  MeshId=%s TextureID=%s"):format(d.MeshId, d.TextureID)
		local sa = d:FindFirstChildOfClass("SurfaceAppearance")
		if sa then
			line ..= ("  SurfaceAppearance.ColorMap=%s"):format(sa.ColorMap)
		end
		if table.find(PARTS, d.Name) then
			assert(meshes[d.Name] == nil, "duplicate MeshPart " .. d.Name)
			meshes[d.Name] = d
		end
	end
	print(line)
end

for _, n in PARTS do
	assert(meshes[n], "missing MeshPart " .. n)
end

-- Import scale: compare the torso against its modelled size.
local k = meshes.UpperTorso.Size.X / BLEND.UpperTorso.size.X
print(("== scale factor vs Blender: %.4f"):format(k))
local rotated = false
for _, n in PARTS do
	local rel = pivot:ToObjectSpace(meshes[n].CFrame)
	if rel.Rotation:FuzzyEq(CFrame.identity, 1e-3) == false then
		rotated = true
	end
	local s = meshes[n].Size / k
	local e = BLEND[n].size
	if (s - e).Magnitude > 0.05 then
		warn(("%s size %s differs from Blender %s (after scale): axes may be swapped"):format(n, fmt(s), fmt(e)))
		rotated = true
	end
end
if rotated then
	warn("Parts are rotated or axes differ from the expected Roblox axes; NOT restructuring. Report this.")
	return
end

-- Restructure.
local assets = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = ReplicatedStorage
local wear = assets:FindFirstChild("Wear") or Instance.new("Folder")
wear.Name = "Wear"
wear.Parent = assets
local old = wear:FindFirstChild(OUTFIT)
if old then
	old:Destroy()
end

local model = Instance.new("Model")
model.Name = OUTFIT
local fix = 1 / k
for _, n in PARTS do
	local p = meshes[n]
	local rel = pivot:ToObjectSpace(p.CFrame)
	p.Size *= fix
	p.CFrame = pivot * CFrame.new(rel.Position * fix)
	p.PivotOffset = CFrame.new(BLEND[n].pivot)
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	if SWAP_SIDES then
		if n:sub(1, 4) == "Left" then
			p.Name = "Right" .. n:sub(5)
		elseif n:sub(1, 5) == "Right" then
			p.Name = "Left" .. n:sub(6)
		end
	end
	p.Parent = model
end
model.Parent = wear
model.WorldPivot = pivot
src:Destroy()

print(("== ReplicatedStorage.Assets.Wear.%s (swap sides: %s)"):format(OUTFIT, tostring(SWAP_SIDES)))
for _, p in model:GetChildren() do
	if p:IsA("BasePart") then
		print(("%s  size(%s)  pivotOffset(%s)"):format(p.Name, fmt(p.Size), fmt(p.PivotOffset.Position)))
	end
end
