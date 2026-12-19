-- Offline alternative (no command bar): tools/prepare_gear.luau, see
-- docs/art/IMPORTING.md "Gear".
-- Run in Roblox Studio (edit mode, command bar or Studio MCP run_code) after
-- importing art/gear/<id>/<id>.fbx into Workspace (Model named <id>) and
-- pasting that item's rig.json into RIG_JSON below. Prepares the import for
-- src/shared/GearLook.luau (rules: src/shared/GearArt.luau):
--   ReplicatedStorage.Assets.Gear.<id> = Model of MeshParts named
--   "<R15 part>_<Role>", each with Size from rig.json (any import scale is
--   undone), PivotOffset at its body-part centre, an `Attach` attribute and
--   cosmetic physics flags.
-- Then save that Model as assets/Gear/<id>.rbxm (Save to File). Prints a
-- report; refuses (warns, changes nothing) when the import's axes or layout
-- don't match rig.json. Does not save the place. Brief:
-- docs/art/gear-art-requests.md section 1.

local ITEM = "helmet_hc1"
local RIG_JSON = [[
paste art/gear/<id>/rig.json here
]]

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

type MeshEntry = { part: string, min: { number }, max: { number }, tris: number? }
type Rig = {
	item: string,
	studM: number,
	meshes: { [string]: MeshEntry },
	bodyCentres: { [string]: { number } },
}

local rig = HttpService:JSONDecode(RIG_JSON) :: Rig
assert(rig.item == ITEM, `rig.json is for {rig.item}, not {ITEM}`)
local studM = rig.studM or 0.28

local function v3(t: { number }): Vector3
	return Vector3.new(t[1], t[2], t[3])
end
local function fmt(v: Vector3): string
	return string.format("%.3f, %.3f, %.3f", v.X, v.Y, v.Z)
end

local src = workspace:FindFirstChild(ITEM)
assert(src ~= nil and src:IsA("Model"), `Workspace.{ITEM} (the imported Model) not found`)
local pivot = src:GetPivot()

-- Expected box of each mesh in studs: centre relative to its body part.
local found: { [string]: BasePart } = {}
for _, d in src:GetDescendants() do
	if d:IsA("BasePart") then
		if rig.meshes[d.Name] == nil then
			warn(`{d.Name}: not in rig.json, skipped`)
		elseif found[d.Name] ~= nil then
			error(`duplicate mesh {d.Name}`)
		else
			found[d.Name] = d
		end
	end
end
local names: { string } = {}
for name, entry in rig.meshes do
	assert(found[name] ~= nil, `missing mesh {name}`)
	assert(rig.bodyCentres[entry.part] ~= nil, `{name}: no bodyCentres entry for {entry.part}`)
	table.insert(names, name)
end
table.sort(names)

local function expectedSize(e: MeshEntry): Vector3
	return (v3(e.max) - v3(e.min)) / studM
end
local function expectedCentre(e: MeshEntry): Vector3 -- relative to the body part, studs
	return (v3(e.max) + v3(e.min)) / 2 / studM
end
local function scenePos(e: MeshEntry): Vector3 -- in the Blender scene layout, studs
	return v3(rig.bodyCentres[e.part]) / studM + expectedCentre(e)
end

-- Import scale from the largest mesh, then every mesh must agree per axis.
local biggest = names[1]
for _, n in names do
	if expectedSize(rig.meshes[n]).Magnitude > expectedSize(rig.meshes[biggest]).Magnitude then
		biggest = n
	end
end
local k = found[biggest].Size.Magnitude / expectedSize(rig.meshes[biggest]).Magnitude
print(string.format("== %s: %d meshes, import scale %.4f studs per expected stud", ITEM, #names, k))
local bad = false
for _, n in names do
	local p = found[n]
	local e = rig.meshes[n]
	local rel = pivot:ToObjectSpace(p.CFrame)
	if not rel.Rotation:FuzzyEq(CFrame.identity, 1e-3) then
		warn(`{n}: imported rotated; transforms were not applied`)
		bad = true
	end
	local s = p.Size / k
	local want = expectedSize(e)
	if (s - want).Magnitude > math.max(0.03, want.Magnitude * 0.03) then
		warn(`{n}: size {fmt(s)} vs rig.json {fmt(want)}: axes or bbox wrong`)
		bad = true
	end
end
-- Layout: every mesh's offset from the biggest must match the scene, else the
-- import is turned (X and Z flipped = 180 degrees about Y) or mirrored.
local base = found[biggest].Position
local baseScene = scenePos(rig.meshes[biggest])
for _, n in names do
	local got = (found[n].Position - base) / k
	local want = scenePos(rig.meshes[n]) - baseScene
	if (got - want).Magnitude > 0.05 then
		local turned = Vector3.new(-want.X, want.Y, -want.Z)
		local hint = if (got - turned).Magnitude <= 0.05
			then " (turned 180 about Y: check export axes)"
			else ""
		warn(`{n}: at {fmt(got)} from {biggest}, rig.json says {fmt(want)}{hint}`)
		bad = true
	end
end
if bad then
	warn("Import does not match rig.json; NOT restructuring. Report this with the lines above.")
	return
end

local assets = ReplicatedStorage:FindFirstChild("Assets") or Instance.new("Folder")
assets.Name = "Assets"
assets.Parent = ReplicatedStorage
local gear = assets:FindFirstChild("Gear") or Instance.new("Folder")
gear.Name = "Gear"
gear.Parent = assets
local old = gear:FindFirstChild(ITEM)
if old ~= nil then
	old:Destroy()
end

local model = Instance.new("Model")
model.Name = ITEM
for _, n in names do
	local p = found[n]
	local e = rig.meshes[n]
	p.Size = expectedSize(e)
	p.CFrame = pivot * CFrame.new(scenePos(e))
	p.PivotOffset = CFrame.new(-expectedCentre(e))
	p:SetAttribute("Attach", e.part)
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.Parent = model
end
model.WorldPivot = pivot
model.Parent = gear
src:Destroy()

print(`== ReplicatedStorage.Assets.Gear.{ITEM}: save it as assets/Gear/{ITEM}.rbxm`)
for _, n in names do
	local p = model:FindFirstChild(n) :: BasePart
	local sa = p:FindFirstChildOfClass("SurfaceAppearance")
	print(
		string.format(
			"%s -> %s  size(%s)  centre(%s)  maps:%s",
			n,
			rig.meshes[n].part,
			fmt(p.Size),
			fmt(expectedCentre(rig.meshes[n])),
			if sa ~= nil then "yes" else "NO SurfaceAppearance yet"
		)
	)
end
