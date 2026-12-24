--!strict
-- Compares what tools/upload/export.py made with what the game asks for:
--
--   lune run tools/upload/check.luau <out>/manifest.json [<icons>]
--
-- Names every item, gun part, uniform and prop without a model, every gun and
-- worn model with the wrong pieces or sizes, and every model nothing uses. With
-- the folder of inventory pictures also every item without one.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local harness = require("../../tests/harness")
local Check = harness.shared("Wear/Check")
local Guns = harness.shared("Gunsmith/Data/Guns")
local Items = harness.shared("Items")
local Props = harness.shared("Map/Props")
local Shapes = harness.shared("Wear/Shapes")
local Vector3 = harness.Vector3

assert(process.args[1], "usage: lune run tools/upload/check.luau <manifest.json> [<icons>]")
local manifest = serde.decode("json", fs.readFile(process.args[1]))

local missing: { string }, odd: { string }, used = {}, {}, {}

-- Some parts are pieces of the gun they come with.
local builtIn = {}
for id, gun in Guns do
	local meshes = (manifest.models.Guns or {})[id]
	for part, pieces in gun.art do
		builtIn[part] = true
		for _, piece in pieces do
			if meshes and meshes[piece] == nil then
				table.insert(odd, `Guns/{id}: no piece {piece} for {part}`)
			end
		end
	end
end

local function want(shelf: string, id: string)
	local models = manifest.models[shelf] or {}
	used[`{shelf}/{id}`] = true
	if models[id] == nil then
		table.insert(missing, `{shelf}/{id}`)
	end
end

for _, def in Items.list do
	if string.sub(def.id, 1, 1) == "@" or builtIn[def.id] then
		used[`GunParts/{def.id}`] = true -- for when it lies around on its own
		continue -- people, bodies and boxes on the map have no model either
	elseif def.gun then
		want("Guns", def.id)
	elseif manifest.models.GunParts and manifest.models.GunParts[def.id] then
		want("GunParts", def.id)
	elseif Shapes.get(def.id) then
		want("Wear", def.id)
	else
		want("Items", def.id)
	end
end
for id in Shapes.all do
	want("Wear", id)
end
for id in Props do
	if manifest.props[id] == nil then
		table.insert(missing, `Props/{id}`)
	end
end
for id, meshes in manifest.models.Wear or {} do
	local model = {}
	for name, mesh in meshes do
		model[name] = {
			size = Vector3.new(mesh.size[1], mesh.size[2], mesh.size[3]),
			textured = mesh.textures.BaseColor ~= nil,
		}
	end
	for _, problem in Check.problems(id, model) do
		table.insert(odd, `Wear/{id}: {problem}`)
	end
end

local spare = {}
for shelf, models in manifest.models do
	local full = string.match(shelf, "^(.+)Lite$")
	for id in models do
		if full then
			-- A light version goes with its full one.
			used[`{shelf}/{id}`] = used[`{full}/{id}`]
		end
		if not used[`{shelf}/{id}`] then
			table.insert(spare, `{shelf}/{id}`)
		end
	end
end
local lists = { ["No model"] = missing, ["Wrong"] = odd, ["Not in the game yet"] = spare }
if process.args[2] then
	local bare = {}
	for _, def in Items.list do
		if string.sub(def.id, 1, 1) ~= "@" and not fs.isFile(`{process.args[2]}/{def.id}.png`) then
			table.insert(bare, def.id)
		end
	end
	lists["No inventory picture"] = bare
end
for title, list in lists do
	table.sort(list)
	print(`{title}: {#list}`)
	if #list > 0 then
		print(`  {table.concat(list, if #list > 40 then ", " else "\n  ")}`)
	end
end
if #odd > 0 then
	process.exit(1)
end
