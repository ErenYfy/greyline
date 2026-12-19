--!strict
-- Offline gear prep: the file-based twin of tools/studio_prepare_gear.luau
-- (no Studio command bar). Takes the raw Studio import of
-- art/gear/<id>/<id>.fbx and writes the Model that src/shared/GearLook.luau
-- reads from ReplicatedStorage.Assets.Gear.<id> (rules: GearArt.luau):
--   Model <id> of MeshParts "<R15 part>_<Role>", each with Size from rig.json
--   (studs = metres / studM, any uniform import scale undone), PivotOffset at
--   its body-part centre, an `Attach` attribute, cosmetic physics flags and a
--   SurfaceAppearance from pbr.json + the uploaded image ids.
--
--   lune run tools/prepare_gear.luau <raw.rbxm> <rig.json> <pbr.json|-> <uploaded-ids.json|-> <out.rbxm>
--
-- raw.rbxm: Studio "Save to File" of the imported Model (meshes may be nested;
-- they are flattened). The import may be uniformly scaled; a mirrored, turned,
-- axis-swapped or rotated import is refused with a hint, nothing is written.
-- uploaded-ids.json: pbr.json png path (or file stem, as written by
-- tools/upload-images.py) -> "rbxassetid://N", N, or {"assetId": "N"}.
-- `-` for pbr and ids keeps the import's own SurfaceAppearances.
-- Steps: docs/art/IMPORTING.md, "Gear (helmets, armor, rigs, worn kit)".

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local stdio = require("@lune/stdio")

local GearPrep = require("./GearPrep")
local GearPrepModel = require("./GearPrepModel")

local USAGE =
	"usage: lune run tools/prepare_gear.luau <raw.rbxm> <rig.json> <pbr.json|-> <uploaded-ids.json|-> <out.rbxm>"

local function fail(lines: { string } | string): never
	if type(lines) == "string" then
		lines = { lines }
	end
	for _, l in lines :: { string } do
		stdio.ewrite(`ERROR {l}\n`)
	end
	stdio.ewrite("Nothing written.\n")
	return process.exit(1)
end

local function readJson(path: string, what: string): any
	if not fs.isFile(path) then
		fail(`{what} not found: {path}`)
	end
	local ok, data = pcall(serde.decode, "json" :: "json", fs.readFile(path))
	if not ok then
		fail(`{what} is not valid JSON: {path}: {data}`)
	end
	return data
end

local args = process.args
if #args ~= 5 then
	fail(USAGE)
end
local rawPath, rigPath, pbrPath, idsPath, outPath = args[1], args[2], args[3], args[4], args[5]
if (pbrPath == "-") ~= (idsPath == "-") then
	fail("give both pbr.json and uploaded-ids.json, or `-` for both")
end

local rig = readJson(rigPath, "rig.json")
local rigErrors = GearPrep.validateRig(rig)
if #rigErrors > 0 then
	fail(rigErrors)
end

if not fs.isFile(rawPath) then
	fail(`raw import not found: {rawPath}`)
end
local okRoots, roots = pcall(roblox.deserializeModel, fs.readFile(rawPath))
if not okRoots then
	fail(`can't read {rawPath} as a model file: {roots}`)
end
local src, findErr = GearPrepModel.findImport(roots)
if src == nil then
	fail(`{rawPath}: {findErr}`)
end

local textures: { [string]: GearPrep.Maps }? = nil
if pbrPath ~= "-" then
	local pbr = readJson(pbrPath, "pbr.json")
	local ids = readJson(idsPath, "uploaded-ids.json")
	local names: { string } = {}
	for name in rig.meshes do
		table.insert(names, name)
	end
	table.sort(names)
	local maps, missing = GearPrep.textures(names, pbr, ids)
	if #missing > 0 then
		local lines = { `{#missing} texture map(s) missing (upload them, see docs/art/IMPORTING.md):` }
		for _, m in missing do
			table.insert(lines, `  {m}`)
		end
		fail(lines)
	end
	textures = maps
end

local result = GearPrepModel.prepare(src :: any, rig, textures)
for _, w in result.warnings do
	print(`warn  {w}`)
end
if not result.ok or result.model == nil then
	local lines = { "import does not match rig.json:" }
	for _, e in result.errors do
		table.insert(lines, `  {e}`)
	end
	fail(lines)
end
for _, l in result.report do
	print(l)
end

local xml = string.lower(string.sub(outPath, -6)) == ".rbxmx"
local dir = string.match(outPath, "^(.*)[/\\][^/\\]+$")
if dir ~= nil and dir ~= "" and not fs.isDir(dir) then
	fs.writeDir(dir)
end
fs.writeFile(outPath, roblox.serializeModel({ result.model :: any }, xml))
print(`== wrote {outPath} (Model {rig.item}); in game: ReplicatedStorage.Assets.Gear.{rig.item}`)
