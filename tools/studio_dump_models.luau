--!nocheck
-- Reads the mesh ids of uploaded Model assets, without the Studio importer.
--
-- Open Cloud turns an FBX into a Model of MeshParts but returns only the
-- Model's asset id. This temporary local plugin loads each Model and prints one
-- line per mesh to the Studio log. Nothing is saved or changed.
--
-- 1. Replace IDS with { ["<item id>"] = <model asset id>, ... } and save a copy
--    as %LOCALAPPDATA%\Roblox\Plugins\GreylineDump.lua.
-- 2. Start Studio on any place. Wait for "GLDUMP done" in the newest log in
--    %LOCALAPPDATA%\Roblox\logs, then close that Studio and delete the plugin.
-- 3. Pass the GLDUMP lines to tools/assemble_models.luau.

local IDS = {}

local HttpService = game:GetService("HttpService")

for item, assetId in IDS do
	local ok, roots = pcall(function()
		return game:GetObjects(`rbxassetid://{assetId}`)
	end)
	if not ok then
		print(`GLDUMP {HttpService:JSONEncode({ item = item, error = tostring(roots) })}`)
		continue
	end
	for _, root in roots do
		local list = root:GetDescendants()
		table.insert(list, root)
		for _, d in list do
			if d:IsA("MeshPart") then
				local row = {
					item = item,
					name = d.Name,
					mesh = d.MeshId,
					size = { d.Size.X, d.Size.Y, d.Size.Z },
					meshSize = { d.MeshSize.X, d.MeshSize.Y, d.MeshSize.Z },
					cframe = { d.CFrame:GetComponents() },
					pivot = { d.PivotOffset:GetComponents() },
				}
				print(`GLDUMP {HttpService:JSONEncode(row)}`)
			end
		end
	end
end
print("GLDUMP done")
