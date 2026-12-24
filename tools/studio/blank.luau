--!nocheck
-- Makes stand-ins for all models, to run the game with before anything is
-- uploaded:
--
--   lune run tools/studio/blank.luau <assembled> <out>
--
-- <assembled> is what tools/upload/assemble.luau --pretend wrote. The stand-ins
-- have every mesh in its place and size, but nothing to load and nothing to see.
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local from, to = process.args[1], process.args[2]
assert(from and to, "usage: lune run tools/studio/blank.luau <assembled> <out>")
local count = 0
for _, shelf in fs.readDir(`{from}/assets`) do
	local folder = `{from}/assets/{shelf}`
	if not fs.isDir(folder) or shelf == "Overlays" then
		continue
	end
	-- One file for a whole shelf is much smaller than one for each model.
	local whole = roblox.Instance.new("Folder")
	whole.Name = shelf
	for _, file in fs.readDir(folder) do
		for _, model in roblox.deserializeModel(fs.readFile(`{folder}/{file}`)) do
			for _, thing in model:GetDescendants() do
				if thing:IsA("MeshPart") then
					thing.MeshId = ""
				elseif thing:IsA("SurfaceAppearance") then
					thing:Destroy()
				end
			end
			model.Parent = whole
			count += 1
		end
	end
	fs.writeDir(`{to}/assets`)
	fs.writeFile(`{to}/assets/{shelf}.rbxm`, roblox.serializeModel({ whole }))
end
print(`{count} stand-ins`)
