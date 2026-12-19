--!strict
-- Clothing textures (classic Shirt/Pants templates) uploaded as Roblox Image
-- assets; ids from assets/wear-ids.json (tools/upload-images.py). Pure data.
-- Art: art/wear/<outfit>/ on branch art/uniforms-batch1.

export type Outfit = { shirt: string, pants: string }

local Wear = {}

-- Operator presets (Operator.luau uses the same ids).
Wear.OPERATOR = table.freeze({
	op_olive = table.freeze({ shirt = "rbxassetid://71470576037066", pants = "rbxassetid://113174256456507" }),
	op_grey = table.freeze({ shirt = "rbxassetid://84456601332947", pants = "rbxassetid://78468730297974" }),
	op_tan = table.freeze({ shirt = "rbxassetid://128032171340623", pants = "rbxassetid://132524418802603" }),
} :: { [string]: Outfit })

-- Drifter outfits, picked per NPC by seed.
Wear.DRIFTER = table.freeze({
	table.freeze({ shirt = "rbxassetid://78178051926976", pants = "rbxassetid://128237911907055" }),
	table.freeze({ shirt = "rbxassetid://96019010337545", pants = "rbxassetid://123209166093252" }),
	table.freeze({ shirt = "rbxassetid://82159764893140", pants = "rbxassetid://106923750781211" }),
} :: { Outfit })

-- Put a shirt and trousers on a character model (replaces any it has).
function Wear.dress(model: Model, outfit: Outfit)
	for _, old in model:GetChildren() do
		if old:IsA("Shirt") or old:IsA("Pants") then
			old:Destroy()
		end
	end
	local shirt = Instance.new("Shirt")
	shirt.Name = "Shirt"
	shirt.ShirtTemplate = outfit.shirt
	shirt.Parent = model
	local pants = Instance.new("Pants")
	pants.Name = "Pants"
	pants.PantsTemplate = outfit.pants
	pants.Parent = model
end

return table.freeze(Wear)
