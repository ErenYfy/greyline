--!strict
-- The Roblox-instance half of tools/prepare_gear.luau, under Lune
-- (@lune/roblox). Takes the roots of a raw import (.rbxm of the Studio
-- Import 3D Model) and builds the prepared Model exactly like
-- tools/studio_prepare_gear.luau does in Studio. Checks and maths: GearPrep.

local roblox = require("@lune/roblox")

local GearPrep = require("./GearPrep")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Enum = roblox.Enum

type Instance = roblox.Instance
type CFrame = roblox.CFrame
type Vector3 = roblox.Vector3

local GearPrepModel = {}

export type Result = {
	ok: boolean,
	errors: { string },
	warnings: { string },
	report: { string },
	model: Instance?,
	check: GearPrep.Check?,
}

local function vec(v: Vector3): GearPrep.Vec
	return { v.X, v.Y, v.Z }
end
local function v3(t: GearPrep.Vec): Vector3
	return Vector3.new(t[1], t[2], t[3])
end

-- Rotation part of a CFrame is identity (within eps).
local function unrotated(cf: CFrame, eps: number): boolean
	local c = { cf:GetComponents() }
	local id = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	for i = 1, 9 do
		if math.abs(c[i + 3] - id[i]) > eps then
			return false
		end
	end
	return true
end

-- The pivot Studio's Model:GetPivot() returns: PrimaryPart's pivot, else the
-- saved WorldPivot, else the origin.
local function modelPivot(model: Instance): (CFrame, boolean)
	local primary = (model :: any).PrimaryPart
	if primary ~= nil then
		return primary.CFrame * primary.PivotOffset, true
	end
	local ok, data = pcall(function()
		return (model :: any).WorldPivotData
	end)
	if ok and typeof(data) == "CFrame" then
		return data, true
	end
	return CFrame.new(), false
end

-- The import Model among the file's roots: one Model (or one Folder holding
-- one Model, for files saved one level up).
function GearPrepModel.findImport(roots: { Instance }): (Instance?, string?)
	if #roots ~= 1 then
		return nil, `expected 1 top-level instance (the imported Model), found {#roots}`
	end
	local root = roots[1]
	if root:IsA("Model") then
		return root, nil
	end
	if root:IsA("Folder") then
		local models = {}
		for _, c in root:GetChildren() do
			if c:IsA("Model") then
				table.insert(models, c)
			end
		end
		if #models == 1 then
			return models[1], nil
		end
	end
	return nil, `top-level {root.ClassName} {root.Name} is not the imported Model`
end

-- textures: per-mesh maps from GearPrep.textures, or nil to keep whatever
-- SurfaceAppearance the import already has.
function GearPrepModel.prepare(
	src: Instance,
	rig: GearPrep.Rig,
	textures: { [string]: GearPrep.Maps }?
): Result
	local result: Result = { ok = false, errors = {}, warnings = {}, report = {}, model = nil, check = nil }
	local rigErrors = GearPrep.validateRig(rig)
	if #rigErrors > 0 then
		result.errors = rigErrors
		return result
	end
	if src.Name ~= rig.item then
		table.insert(result.warnings, `import Model is named {src.Name}; output is named {rig.item}`)
	end
	local pivot, hasPivot = modelPivot(src)
	if not hasPivot then
		table.insert(result.warnings, "the import has no saved pivot; using the origin")
	end

	-- Flatten: every BasePart anywhere under the import.
	local parts: { [string]: Instance } = {}
	local found: { [string]: GearPrep.Found } = {}
	local extra: { string } = {}
	local dupes: { [string]: boolean } = {}
	for _, d in src:GetDescendants() do
		if not d:IsA("BasePart") then
			continue
		end
		local name = d.Name
		if rig.meshes[name] == nil then
			table.insert(extra, name)
		elseif parts[name] ~= nil then
			dupes[name] = true
		else
			local p = d :: any
			local rel = pivot:ToObjectSpace(p.CFrame)
			parts[name] = d
			found[name] = { size = vec(p.Size), pos = vec(rel.Position), rotated = not unrotated(rel, 1e-3) }
		end
	end
	table.sort(extra)

	local check = GearPrep.check(rig, found, extra)
	result.check = check
	result.warnings = table.move(check.warnings, 1, #check.warnings, #result.warnings + 1, result.warnings)
	for name in dupes do
		table.insert(result.errors, `duplicate mesh {name}`)
	end
	table.move(check.errors, 1, #check.errors, #result.errors + 1, result.errors)
	if #result.errors > 0 then
		return result
	end
	if textures ~= nil then
		for _, n in check.names do
			if textures[n] == nil then
				table.insert(result.errors, `{n}: no texture maps`)
			end
		end
		if #result.errors > 0 then
			return result
		end
	end

	table.insert(
		result.report,
		string.format("== %s: %d meshes, import scale %.4f", rig.item, #check.names, check.scale)
	)
	local model = Instance.new("Model")
	model.Name = rig.item
	for _, n in check.names do
		local p = parts[n] :: any
		local e = rig.meshes[n]
		p.Parent = nil
		p.Size = v3(GearPrep.expectedSize(rig, e))
		p.CFrame = pivot * CFrame.new(v3(GearPrep.scenePos(rig, e)))
		p.PivotOffset = CFrame.new(v3(GearPrep.pivotOffset(rig, e)))
		p:SetAttribute("Attach", e.part)
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = true
		if textures ~= nil then
			for _, c in p:GetChildren() do
				if c:IsA("SurfaceAppearance") then
					c.Parent = nil
				end
			end
			local maps = textures[n]
			local sa = Instance.new("SurfaceAppearance") :: any
			sa.ColorMap = maps.ColorMap
			sa.NormalMap = maps.NormalMap
			sa.RoughnessMap = maps.RoughnessMap
			sa.MetalnessMap = maps.MetalnessMap
			if GearPrep.isTransparent(n) then
				sa.AlphaMode = Enum.AlphaMode.Transparency
			end
			sa.Parent = p
		end
		p.Parent = model
	end
	-- Skipped meshes nested under a rig mesh go with the rest of the import.
	for _, n in check.names do
		for _, c in parts[n]:GetChildren() do
			if c:IsA("BasePart") then
				c.Parent = nil
			end
		end
	end
	(model :: any).WorldPivotData = pivot

	for _, n in check.names do
		local p = parts[n] :: any
		local e = rig.meshes[n]
		local sa = p:FindFirstChildOfClass("SurfaceAppearance")
		table.insert(
			result.report,
			string.format(
				"%s -> %s  size(%s)  pivot(%s)  maps:%s",
				n,
				e.part,
				GearPrep.fmt(vec(p.Size)),
				GearPrep.fmt(GearPrep.pivotOffset(rig, e)),
				if sa ~= nil then (if sa.ColorMap ~= "" then "yes" else "empty SurfaceAppearance") else "none"
			)
		)
	end
	result.model = model
	result.ok = true
	return result
end

return GearPrepModel
