--!strict
-- Tells the hideout which files the town needs, so they come while somebody is
-- still in the menu (client/TownAhead). Run it on the two finished places, each
-- time they are built:
--
--   lune run tools/upload/town_files.luau <raid.rbxl> <hideout.rbxl>
--
-- It writes the folder TownFiles into the hideout's ReplicatedStorage.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local harness = require("../../tests/harness")
local Here = harness.shared("Map/Here")
local Marks = harness.shared("Map/Marks")
local TownFiles = harness.shared("TownFiles")

assert(process.args[2], "usage: lune run tools/upload/town_files.luau <raid.rbxl> <hideout.rbxl>")
local raid = roblox.deserializePlace(fs.readFile(process.args[1]))
local home = roblox.deserializePlace(fs.readFile(process.args[2]))

Here.set(function(attribute: string): any
	return (raid:GetService("Workspace") :: any):GetAttribute(attribute)
end)
local starts: { any } = {}
for _, mark in Marks.now() do
	if mark.tag == "PlayerSpawn" then
		table.insert(starts, mark.at)
	end
end
assert(#starts > 0, "no starts in Map/Marks")

local seen: { [string]: any }, all: { any } = {}, {}
local looks: { [string]: any }, order: { string } = {}, {}
local others: { [string]: boolean } = {}

local function add(kind: string, content: any, part: any)
	local id = string.match(tostring(content), "^rbxassetid://(%d+)$")
	if id == nil then
		if tostring(content) ~= "" then
			others[tostring(content)] = true
		end
		return
	end
	local key = kind .. id
	local one = seen[key]
	if one == nil then
		one = { file = { kind = kind, id = id }, gaps = table.create(#starts, math.huge) }
		seen[key] = one
		table.insert(all, one)
	end
	for i, start in starts do
		one.gaps[i] =
			math.min(one.gaps[i], (part.CFrame.Position - start).Magnitude - part.Size.Magnitude / 2)
	end
end

local MAPS = { "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap" }
for _, part: any in (raid:GetService("Workspace") :: any):GetDescendants() do
	if part.ClassName ~= "MeshPart" then
		continue
	end
	add("m", part.MeshId, part)
	add("p", part.TextureID, part)
	local look = part:FindFirstChildOfClass("SurfaceAppearance")
	if look then
		local key = ""
		for _, map in MAPS do
			key ..= tostring(look[map]) .. " "
		end
		if looks[key] == nil then
			looks[key] = part
			table.insert(order, key)
		end
	end
end
assert(#all > 0, "the raid has no uploaded files")

local shared: any = home:GetService("ReplicatedStorage")
local old = shared:FindFirstChild(TownFiles.NAME)
if old then
	old:Destroy()
end
local folder: any = roblox.Instance.new("Folder")
folder.Name = TownFiles.NAME
for i, text in TownFiles.write(TownFiles.order(all)) do
	local value: any = roblox.Instance.new("StringValue")
	value.Name, value.Value = tostring(i), text
	value.Parent = folder
end
local surfaces: any = roblox.Instance.new("Folder")
surfaces.Name = TownFiles.LOOKS
for i, key in order do
	local piece: any = looks[key]:Clone()
	for _, thing in piece:GetChildren() do
		if thing.ClassName ~= "SurfaceAppearance" then
			thing:Destroy()
		end
	end
	piece.Name, piece.Anchored = tostring(i), true
	local long = math.max(piece.Size.X, piece.Size.Y, piece.Size.Z)
	piece.Size = piece.Size * (0.9 / long)
	piece.Parent = surfaces
end
surfaces.Parent = folder
folder.Parent = shared
fs.writeFile(process.args[2], roblox.serializePlace(home))
local left = 0
for _ in others do
	left += 1
end
print(`{#all} files and {#order} surfaces of the town are on the hideout's list, {left} aren't uploaded`)
