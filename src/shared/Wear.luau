--!strict
-- Clothing textures (classic Shirt/Pants templates) uploaded as Roblox Image
-- assets; ids from assets/wear-ids.json (tools/upload-images.py). Pure data.
-- Art: art/wear/<outfit>/ on branch art/uniforms-batch1 (batch 3: camo sets,
-- two-tone combat shirt, softshell, rolled sleeves; gloves on the hand band).

export type Outfit = {
	shirt: string,
	pants: string,
	-- First-person arms: seamless sleeve fabric tile, glove and cuff colours,
	-- rolled-up sleeves (bare forearms).
	sleeve: string?,
	glove: Color3?,
	gloveTile: string?, -- glove texture on every face of the hand
	cuff: Color3?,
	rolled: boolean?,
}

local Wear = {}

-- Operator presets (Operator.luau uses the same ids).
Wear.OPERATOR = table.freeze({
	op_olive = table.freeze({
		shirt = "rbxassetid://123688590198041",
		pants = "rbxassetid://128411034617320",
	}),
	op_tan = table.freeze({ shirt = "rbxassetid://85215277810404", pants = "rbxassetid://101685386808891" }),
	op_grey = table.freeze({ shirt = "rbxassetid://132070688586660", pants = "rbxassetid://119887106959011" }),
	op_combat = table.freeze({ shirt = "rbxassetid://83026839686150", pants = "rbxassetid://94212557147319" }),
	op_softshell = table.freeze({
		shirt = "rbxassetid://72980447310891",
		pants = "rbxassetid://95503095530624",
	}),
	op_rolled = table.freeze({
		shirt = "rbxassetid://85240349917047",
		pants = "rbxassetid://108100819587286",
	}),
} :: { [string]: Outfit })

-- Drifter outfits, picked per NPC by seed.
Wear.DRIFTER = table.freeze({
	table.freeze({ shirt = "rbxassetid://124585835357711", pants = "rbxassetid://89723604314265" }),
	table.freeze({ shirt = "rbxassetid://140123864336405", pants = "rbxassetid://116144891955571" }),
	table.freeze({ shirt = "rbxassetid://110236759717095", pants = "rbxassetid://89253006833003" }),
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
