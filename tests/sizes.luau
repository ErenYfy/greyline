--!strict
-- How much room each item takes up where it lies (shared/View/Lying), measured on
-- its model. tools/sizes.luau writes it into shared/View/Sizes.
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local harness = require("./harness")
local Lying = harness.shared("View/Lying")
local Size = harness.shared("Guns/Size")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local SHELVES = { "Items", "Wear", "GunPartsLite", "GunsLite" }

local sizes = {}

-- Long, high and wide in studs, or nil for what has no model of its own.
function sizes.of(def: any): { number }?
	for _, shelf in SHELVES do
		local path = `assets/{shelf}/{def.id}.rbxm`
		if fs.isFile(path) then
			local boxes: { any } = {}
			local scale = if string.sub(shelf, 1, 3) == "Gun" then Size.SCALE else 1 -- as client/Lying draws it
			for _, model in roblox.deserializeModel(fs.readFile(path)) do
				local parts = model:GetDescendants()
				table.insert(parts, model)
				for _, part in parts do
					if part:IsA("BasePart") then
						local size = part.Size
						table.insert(boxes, {
							at = Size.at(CFrame.new(part.CFrame:GetComponents()), scale),
							size = Vector3.new(size.X, size.Y, size.Z) * scale,
						})
					end
				end
			end
			if def.ammo and #boxes == 1 then
				local one = boxes[1]
				for i, at in Lying.few(one.size) do
					boxes[i] = { at = at * one.at, size = one.size }
				end
			end
			local _, size = Lying.solve(boxes, shelf == "Items")
			local function round(value: number): number
				return math.ceil(value * 100) / 100
			end
			return { round(math.max(size.X, size.Z)), round(size.Y), round(math.min(size.X, size.Z)) }
		end
	end
	return nil
end

return sizes
