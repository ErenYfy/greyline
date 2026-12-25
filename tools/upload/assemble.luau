--!strict
-- Turns what is uploaded into what the game loads:
--
--   lune run tools/upload/assemble.luau <pack> [out folder] [--pretend]
--
-- Reads <pack>/plan.json, journal.jsonl and meshes.json and writes, into the
-- repository or the out folder,
--
--   assets/<shelf>/<id>.rbxm     every model, with its pictures
--   assets/Overlays/<id>.rbxm    stains and cracks on the map
--   surfaces/<name>.rbxm         the map's tiling surfaces, for MaterialService
--   the ids in src/shared: Sounds/Ids.luau, Items/Pictures.luau and Effects/Ids.luau
--
-- Every mesh is compared with the size it was made in. A model that came out
-- different, or isn't complete, is named and left out; the command then fails.
-- What isn't uploaded yet is counted, and the game does without it.
--
-- --pretend makes ids up, to try everything after the upload without one.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Surfaces = harness.shared("Map/Surfaces")

local CFrame, Color3, Enum, Vector3 = roblox.CFrame, roblox.Color3, roblox.Enum, roblox.Vector3
local MAPS =
	{ BaseColor = "ColorMap", Normal = "NormalMap", Roughness = "RoughnessMap", Metalness = "MetalnessMap" }
local OFF = 0.02 -- how far a mesh may be off in size, as a share of its longest side

local pretend = table.find(process.args, "--pretend") ~= nil
local folders: { string } = {}
for _, arg in process.args do
	if arg ~= "--pretend" then
		table.insert(folders, arg)
	end
end
assert(folders[1], "usage: lune run tools/upload/assemble.luau <pack> [out folder] [--pretend]")
local pack, out = folders[1], folders[2] or "."

type Mesh = {
	at: { number },
	size: { number },
	textures: { [string]: string }?,
	see_through: boolean?,
	surface: string?,
	colour: { number }?,
	clear: number?,
	glow: boolean?,
}
type Found = { name: string, mesh: string, size: { number }, turn: { number } }

local plan = serde.decode("json", fs.readFile(`{pack}/plan.json`))

local assets: { [string]: number } = {}
local read: { [string]: { asset: number, meshes: { Found } } } = {}
if pretend then
	for i, file in plan.files do
		assets[file.key] = 1000000 + i
	end
	for shelf, models in plan.models do
		for id, model in models do
			local meshes = {}
			for name, mesh: Mesh in model.meshes do
				local n = 5000000 + #meshes
				table.insert(
					meshes,
					{ name = name, mesh = `rbxassetid://{n}`, size = mesh.size, turn = { 0, 0, 0 } }
				)
			end
			read[`model/{shelf}/{id}`] = { asset = assets[`model/{shelf}/{id}`], meshes = meshes }
		end
	end
else
	local now: { [string]: string } = {}
	for _, file in plan.files do
		now[file.key] = file.sha
	end
	for line in string.gmatch(fs.readFile(`{pack}/journal.jsonl`), "[^\r\n]+") do
		local ok, row = pcall(serde.decode, "json" :: any, line)
		if ok and row.asset and now[row.key] == row.sha then
			assets[row.key] = row.asset
		end
	end
	if fs.isFile(`{pack}/meshes.json`) then
		read = serde.decode("json", fs.readFile(`{pack}/meshes.json`))
	end
end

local function make(class: string, name: string, parent: any?): any
	local made = roblox.Instance.new(class :: any) :: any
	made.Name = name
	if parent then
		made.Parent = parent
	end
	return made
end

local waiting = 0

local function uri(key: string): string?
	if assets[key] == nil then
		return nil
	end
	return `rbxassetid://{assets[key]}`
end

-- Studio bundles the pictures of every look into one file (a texture pack) and
-- uploads it, once for each look that has none. With thousands of looks at once
-- Roblox refuses most of them, and looks without one are black in the game. So
-- each different look gets its pack once (tools/upload/make_packs.luau), and
-- every model that has this look is saved with its id.
type Look = { class: string, maps: { [string]: string }, clear: boolean? }
local looks: { [string]: Look } = {}
local packs: { [string]: string } = {}
if not pretend and fs.isFile(`{pack}/packs.json`) then
	packs = serde.decode("json", fs.readFile(`{pack}/packs.json`))
end

local function bundle(look: any, clear: boolean?)
	local maps, parts = {}, { look.ClassName, if clear then "clear" else "solid" }
	for _, map in { "ColorMap", "MetalnessMap", "NormalMap", "RoughnessMap" } do
		if look[map] ~= "" then
			maps[map] = look[map]
		end
		table.insert(parts, (string.gsub(look[map], "%D", "")))
	end
	local key = string.sub(serde.hash("sha256", table.concat(parts, "|")), 1, 16)
	looks[key] = { class = look.ClassName, maps = maps, clear = clear }
	if packs[key] then
		look.TexturePack = packs[key]
	end
end

local function save(path: string, instance: any)
	local folder = string.match(path, "^(.+)/") :: string
	if not fs.isDir(`{out}/{folder}`) then
		fs.writeDir(`{out}/{folder}`)
	end
	fs.writeFile(`{out}/{path}`, roblox.serializeModel({ instance }))
end

-- What is wrong with a mesh as Roblox has it. Its unit doesn't matter.
local function compare(wanted: Mesh, found: Found): string?
	for _, angle in found.turn do
		if math.abs(angle) > 0.001 then
			return "is turned"
		end
	end
	local longest = math.max(table.unpack(wanted.size))
	local scale = math.max(table.unpack(found.size)) / longest
	for axis = 1, 3 do
		if math.abs(found.size[axis] / scale - wanted.size[axis]) > OFF * longest + 0.002 then
			local has = {}
			for i = 1, 3 do
				has[i] = string.format("%.3f", found.size[i] / scale)
			end
			return `is {table.concat(has, " x ")} and not {table.concat(wanted.size, " x ")}`
		end
	end
	return nil
end

local function mesh(name: string, wanted: Mesh, found: Found, collide: string?): (any, string?)
	local part = make("MeshPart", name)
	part.MeshId = found.mesh
	part.InitialSize = Vector3.new(found.size[1], found.size[2], found.size[3])
	part.Size = Vector3.new(
		math.max(wanted.size[1], 0.001),
		math.max(wanted.size[2], 0.001),
		math.max(wanted.size[3], 0.001)
	)
	part.CFrame = CFrame.new(wanted.at[1], wanted.at[2], wanted.at[3])
	part.Anchored = true
	part.CanCollide = collide ~= nil and collide ~= "none"
	if wanted.surface then
		local surface = Surfaces[wanted.surface]
		local c = wanted.colour :: { number }
		part.Color = Color3.fromRGB(c[1], c[2], c[3])
		part.Material = (Enum :: any).Material[if wanted.glow then "Neon" else surface.base]
		part.Transparency = wanted.clear
		if wanted.textures == nil and not wanted.glow and plan.surfaces[wanted.surface] then
			part.MaterialVariant = wanted.surface
		end
		if string.sub(wanted.surface, 1, 5) == "leaf_" or wanted.surface == "netting" then
			part.DoubleSided = true
		end
	end
	if wanted.textures and next(wanted.textures) then
		local look = make("SurfaceAppearance", "Look", part)
		for kind, key in wanted.textures do
			local id = uri(key)
			if id == nil then
				return nil, key
			end
			look[MAPS[kind]] = id
		end
		if wanted.surface then
			look.Color = part.Color
		end
		if wanted.see_through then
			look.AlphaMode = (Enum :: any).AlphaMode.Transparency
		end
		bundle(look, wanted.see_through)
	end
	return part, nil
end

local problems: { string } = {}
local made: { [string]: number } = {}

local function build(shelf: string, id: string, model: { meshes: { [string]: Mesh }, collide: string? })
	local key = `model/{shelf}/{id}`
	local up = read[key]
	if up == nil or up.asset ~= assets[key] then
		waiting += 1
		return
	end
	local found: { [string]: Found } = {}
	for _, row in up.meshes do
		if found[row.name] or model.meshes[row.name] == nil then
			table.insert(problems, `{shelf}/{id}: {row.name} is there twice or not ours`)
			return
		end
		found[row.name] = row
	end
	local root = make("Model", id)
	local names = {}
	for name in model.meshes do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local wanted = model.meshes[name]
		local wrong = if found[name] then compare(wanted, found[name]) else "is missing"
		if wrong then
			table.insert(problems, `{shelf}/{id}: {name} {wrong}`)
			return
		end
		local part, picture = mesh(name, wanted, found[name], model.collide)
		if picture then
			waiting += 1
			return
		end
		part.Parent = root
	end
	-- The game places models by their origin, not by their middle.
	root.WorldPivotData = CFrame.new()
	-- How exactly it stops people and shots. Lune can't write a mesh's own
	-- setting for that, so tools/upload/finish_place.luau does it in Studio.
	if model.collide then
		root:SetAttribute("Collide", model.collide)
	end
	save(`assets/{shelf}/{id}.rbxm`, root)
	made[shelf] = (made[shelf] or 0) + 1
end

for shelf, models in plan.models do
	for id, model in models do
		build(shelf, id, model)
	end
end

for id, key in plan.overlays do
	local picture = uri(key)
	if picture then
		local decal = make("Decal", id)
		decal.Texture = picture
		save(`assets/Overlays/{id}.rbxm`, decal)
		made.Overlays = (made.Overlays or 0) + 1
	else
		waiting += 1
	end
end

for name, maps in plan.surfaces do
	local surface = Surfaces[name]
	if surface == nil then
		table.insert(problems, `the game has no surface {name}`)
		continue
	end
	local whole = true
	for _, key in maps do
		whole = whole and uri(key) ~= nil
	end
	if not whole then
		waiting += 1
		continue
	end
	local function variant(file: string, base: string)
		local made = make("MaterialVariant", file)
		made.BaseMaterial = (Enum :: any).Material[base]
		made.StudsPerTile = surface.tile
		for kind, key in maps do
			made[MAPS[if kind == "Color" then "BaseColor" else kind]] = uri(key)
		end
		bundle(made)
		save(`surfaces/{file}.rbxm`, made)
	end
	variant(name, surface.base)
	made.Surfaces = (made.Surfaces or 0) + 1
	-- The ground only takes variants of its own material (server/Map).
	if surface.terrain then
		variant(`ground_{name}`, surface.terrain)
	end
end

-- Fills the table of ids in a file and leaves the rest of it as it is.
local function fill(path: string, keys: { [string]: string })
	local rows: { string } = {}
	for name, key in keys do
		local id = uri(key)
		if id then
			table.insert(rows, `\t["{name}"] = "{id}",\n`)
		else
			waiting += 1
		end
	end
	table.sort(rows)
	-- Git on Windows writes its own line ends.
	local source = string.gsub(fs.readFile(path), "\r\n", "\n")
	local head, tail = string.match(source, "^(.-: { %[string%]: string } = ){.-}(\n\nreturn .+)$")
	if head == nil then
		head, tail = string.match(source, "^(.-\nreturn ){.-}( :: { %[string%]: string }\n)$")
	end
	assert(head and tail, `{path} doesn't look as expected`)
	local folder = string.match(path, "^(.+)/") :: string
	if not fs.isDir(`{out}/{folder}`) then
		fs.writeDir(`{out}/{folder}`)
	end
	local list = if #rows > 0 then `\{\n{table.concat(rows)}\}` else "{}"
	fs.writeFile(`{out}/{path}`, `{head}{list}{tail}`)
	made[path] = #rows
end

fill("src/shared/Sounds/Ids.luau", plan.sounds)
fill("src/shared/Items/Pictures.luau", plan.icons)
fill("src/shared/Effects/Ids.luau", plan.effects)

for name, count in made do
	print(`{name}: {count}`)
end
print(`{waiting} not uploaded or not read yet`)
if not pretend then
	local all, without = 0, 0
	for key in looks do
		all += 1
		without += if packs[key] then 0 else 1
	end
	fs.writeFile(`{pack}/looks.json`, serde.encode("json", looks))
	print(`{all} looks, {without} without a texture pack (tools/upload/ids.py packs)`)
end
table.sort(problems)
for _, problem in problems do
	print(`PROBLEM {problem}`)
end
if #problems > 0 then
	process.exit(1)
end
