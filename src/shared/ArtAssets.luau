--!strict
-- Finds imported art under ReplicatedStorage.Assets.<kind> ("Weapons",
-- "Mods", "Mags"). Rojo maps assets/<kind>/<id>.rbxm to Assets.<kind>.<id>
-- (one Model per file, named after the file). A file whose root is a Folder
-- of Models (the old single-file Mods.rbxm layout, or a batch saved as one
-- file) still works: Models one Folder deep are found too. A direct child
-- wins over one inside a Folder.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArtAssets = {}

local function folder(kind: string): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	return if assets then assets:FindFirstChild(kind) else nil
end

-- The art Model for `id` under Assets.<kind>, or nil.
function ArtAssets.find(kind: string, id: string): Model?
	local root = folder(kind)
	if root == nil then
		return nil
	end
	local direct = root:FindFirstChild(id)
	if direct ~= nil and direct:IsA("Model") then
		return direct
	end
	for _, child in root:GetChildren() do
		if child:IsA("Folder") then
			local nested = child:FindFirstChild(id)
			if nested ~= nil and nested:IsA("Model") then
				return nested
			end
		end
	end
	return nil
end

-- Every art Model under Assets.<kind> (direct children and one Folder deep).
-- When an id appears twice, only the one `find` returns is listed.
function ArtAssets.all(kind: string): { Model }
	local root = folder(kind)
	local out: { Model } = {}
	if root == nil then
		return out
	end
	local seen: { [string]: boolean } = {}
	for _, child in root:GetChildren() do
		if child:IsA("Model") and not seen[child.Name] then
			seen[child.Name] = true
			table.insert(out, child)
		end
	end
	for _, child in root:GetChildren() do
		if child:IsA("Folder") then
			for _, nested in child:GetChildren() do
				if nested:IsA("Model") and not seen[nested.Name] then
					seen[nested.Name] = true
					table.insert(out, nested)
				end
			end
		end
	end
	return out
end

return ArtAssets
