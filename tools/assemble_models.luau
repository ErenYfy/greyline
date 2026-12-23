--!strict
-- Builds assets/Gear/<id>.rbxm and assets/Weapons/<id>.rbxm from art that was
-- uploaded through Open Cloud, without the Studio importer
-- (docs/art/IMPORTING.md, "Without the Studio importer").
--
--   lune run tools/assemble_models.luau <payload dir> <results.json> <assets dir>
--
-- <payload dir>/gear/<id>/ and <payload dir>/weapons/<id>/ hold rig.json and
-- pbr.json. results.json = { textures: { [file stem]: asset id }, meshes: {
-- rows printed by tools/studio_dump_models.luau } }.
--
-- Gear goes through the same checks as an import by hand (GearPrepModel).
-- Guns keep the imported sizes and layout; each moving part's pivot comes from
-- rig.json `pivots` (the rest pivot at the model origin). AssetRig scales and
-- rigs them at server start. An item that doesn't match its rig.json is
-- reported and not written.

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local GearPrep = require("./GearPrep")
local GearPrepModel = require("./GearPrepModel")

local Instance = roblox.Instance
local CFrame = roblox.CFrame
local Vector3 = roblox.Vector3
local Enum = roblox.Enum

type Vec = { number }
type Row = {
	item: string,
	name: string,
	mesh: string,
	size: Vec,
	meshSize: Vec,
	cframe: Vec,
	error: string?,
}

-- Box match tolerance for guns, as a share of the gun's length.
local BOX_TOL = 0.01

if #process.args ~= 3 then
	stdio.ewrite("usage: lune run tools/assemble_models.luau <payload dir> <results.json> <assets dir>\n")
	process.exit(1)
end
local payload, resultsPath, assets = process.args[1], process.args[2], process.args[3]

local function readJson(path: string): any
	return serde.decode("json", fs.readFile(path))
end

local results = readJson(resultsPath)
local rowsOf: { [string]: { Row } } = {}
for _, row in results.meshes :: { Row } do
	rowsOf[row.item] = rowsOf[row.item] or {}
	table.insert(rowsOf[row.item], row)
end

-- The uploaded model as the importer would have left it.
local function rawModel(id: string, rows: { Row }): any
	local model = Instance.new("Model") :: any
	model.Name = id
	for _, row in rows do
		local part = Instance.new("MeshPart") :: any
		part.Name = row.name
		part.MeshId = row.mesh
		part.InitialSize = Vector3.new(row.meshSize[1], row.meshSize[2], row.meshSize[3])
		part.Size = Vector3.new(row.size[1], row.size[2], row.size[3])
		part.CFrame = CFrame.new(table.unpack(row.cframe))
		part.Anchored = true
		part.Parent = model
	end
	return model
end

local function save(kind: string, id: string, model: any)
	fs.writeFile(`{assets}/{kind}/{id}.rbxm`, roblox.serializeModel({ model }, false))
end

local function rowErrors(rows: { Row }): { string }
	local errors: { string } = {}
	for _, row in rows do
		if row.error ~= nil then
			table.insert(errors, row.error)
		end
	end
	return errors
end

local function gear(id: string, rows: { Row }): { string }
	local dir = `{payload}/gear/{id}`
	local rig = readJson(`{dir}/rig.json`)
	local names: { string } = {}
	for name in rig.meshes do
		table.insert(names, name)
	end
	local maps, missing = GearPrep.textures(names, readJson(`{dir}/pbr.json`), results.textures)
	if #missing > 0 then
		return missing
	end
	local result = GearPrepModel.prepare(rawModel(id, rows), rig, maps)
	if not result.ok or result.model == nil then
		return result.errors
	end
	save("Gear", id, result.model)
	return {}
end

-- Guns: Blender +X (muzzle) is the model's -X, +Z its +Y, +Y its +Z.
local function toModel(p: Vec): Vec
	return { -p[1], p[3], p[2] }
end

local function weapon(id: string, rows: { Row }): { string }
	local dir = `{payload}/weapons/{id}`
	local rig = readJson(`{dir}/rig.json`)
	local errors: { string } = {}
	local lo, hi = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
	local seen: { [string]: boolean } = {}
	local names: { string } = {}
	for _, row in rows do
		if seen[row.name] then
			table.insert(errors, `duplicate mesh {row.name}`)
		end
		seen[row.name] = true
		table.insert(names, row.name)
		for i = 1, 3 do
			lo[i] = math.min(lo[i], row.cframe[i] - row.size[i] / 2)
			hi[i] = math.max(hi[i], row.cframe[i] + row.size[i] / 2)
		end
		for i, want in { 1, 0, 0, 0, 1, 0, 0, 0, 1 } do
			if math.abs(row.cframe[i + 3] - want) > 1e-3 then
				table.insert(errors, `{row.name}: imported rotated`)
				break
			end
		end
	end
	for name in rig.tris or {} do
		if not seen[name] then
			table.insert(errors, `missing mesh {name}`)
		end
	end
	-- The rig's box gives the import scale and where the model origin is.
	local a, b = toModel(rig.bboxMin), toModel(rig.bboxMax)
	local rigLo, rigHi = {}, {}
	for i = 1, 3 do
		rigLo[i], rigHi[i] = math.min(a[i], b[i]), math.max(a[i], b[i])
	end
	local scale = (hi[1] - lo[1]) / (rigHi[1] - rigLo[1])
	local origin: Vec = {}
	for i = 1, 3 do
		if math.abs((hi[i] - lo[i]) / scale - (rigHi[i] - rigLo[i])) > BOX_TOL * (rigHi[1] - rigLo[1]) then
			table.insert(
				errors,
				`box axis {i}: {(hi[i] - lo[i]) / scale} m, rig.json {rigHi[i] - rigLo[i]} m`
			)
		end
		origin[i] = (lo[i] + hi[i]) / 2 - (rigLo[i] + rigHi[i]) / 2 * scale
	end
	local maps, missing = GearPrep.textures(names, readJson(`{dir}/pbr.json`), results.textures)
	table.move(missing, 1, #missing, #errors + 1, errors)
	if #errors > 0 then
		return errors
	end
	local model = rawModel(id, rows)
	local muzzle, receiver = model:FindFirstChild("Muzzle"), model:FindFirstChild("Receiver")
	if muzzle == nil or receiver == nil or muzzle.CFrame.X >= receiver.CFrame.X then
		return { "the muzzle should be on the model's -X side" }
	end
	for _, part in model:GetChildren() do
		local pivot = toModel((rig.pivots or {})[part.Name] or { 0, 0, 0 })
		local at = CFrame.new(
			origin[1] + pivot[1] * scale,
			origin[2] + pivot[2] * scale,
			origin[3] + pivot[3] * scale
		)
		part.PivotOffset = part.CFrame:ToObjectSpace(at)
		part.CanCollide = false
		local sa = Instance.new("SurfaceAppearance") :: any
		for property, uri in maps[part.Name] :: any do
			sa[property] = uri
		end
		if GearPrep.isTransparent(part.Name) then
			sa.AlphaMode = Enum.AlphaMode.Transparency
		end
		sa.Parent = part
	end
	save("Weapons", id, model)
	return {}
end

local failed = 0
for kind, build in { gear = gear, weapons = weapon } do
	for _, id in fs.readDir(`{payload}/{kind}`) do
		local rows = rowsOf[id]
		local errors = if rows == nil then { "no meshes in the results" } else rowErrors(rows)
		if #errors == 0 then
			errors = build(id, rows)
		end
		if #errors == 0 then
			print(`ok    {kind}/{id}: {#rows} meshes`)
		else
			failed += 1
			print(`FAIL  {kind}/{id}`)
			for _, e in errors do
				print(`      {e}`)
			end
		end
	end
end
if failed > 0 then
	process.exit(1)
end
