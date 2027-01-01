--!strict
-- Writes down every part, lamp and picture of a finished copy of the game, for
-- tools/speed/town.py:
--
--   lune run tools/speed/town.luau <copy.rbxl> <out>/parts.json
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

assert(process.args[2], "usage: lune run tools/speed/town.luau <copy.rbxl> <parts.json>")
local place = roblox.deserializePlace(fs.readFile(process.args[1]))

local SHAPES = { MeshPart = true, Part = true, WedgePart = true, CornerWedgePart = true }

local function file(id: any): string
	return (string.gsub(tostring(id), "^.*greyline%-test/", ""))
end

local parts: { any }, lights: { any } = {}, {}
for _, thing: any in place:GetDescendants() do
	if SHAPES[thing.ClassName] then
		local mesh, at = thing.ClassName == "MeshPart", thing.CFrame.Position
		table.insert(parts, {
			n = thing:GetFullName(),
			p = { at.X, at.Y, at.Z },
			s = { thing.Size.X, thing.Size.Y, thing.Size.Z },
			t = thing.Transparency,
			sh = thing.CastShadow,
			m = if mesh then file(thing.MeshId) else nil,
			tx = if mesh then file(thing.TextureID) else nil,
			look = thing:GetAttribute("Look"),
			maps = thing:GetAttribute("Maps"),
			leaf = thing:GetAttribute("Leaf"),
		})
	elseif string.find(thing.ClassName, "Light$") then
		local holder = if thing.Parent:IsA("Attachment") then thing.Parent.Parent else thing.Parent
		if holder:IsA("BasePart") then
			local at = holder.CFrame.Position
			table.insert(lights, { r = thing.Range, sh = thing.Shadows, p = { at.X, at.Y, at.Z } })
		end
	end
end
fs.writeFile(process.args[2], serde.encode("json", { parts = parts, lights = lights }))
