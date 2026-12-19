--!strict
-- Clothing textures (classic Shirt/Pants templates) uploaded as Roblox Image
-- assets; ids from assets/wear-ids.json (tools/upload-images.py). Pure data.
-- Art: art/wear/<outfit>/ on branch art/uniforms-batch1 (batch 4: detailed
-- camo sets in the reference game's style; the hand band is the same fabric).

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
	-- Outfit id: names its 3D clothing shells (WearMesh, Assets.Wear.<id>).
	id: string?,
}

local Wear = {}

-- Operator presets (Operator.luau uses the same ids).
Wear.OPERATOR = table.freeze({
	op_mtp = table.freeze({
		shirt = "rbxassetid://102534558667147",
		pants = "rbxassetid://111777486509729",
		sleeve = "rbxassetid://133327924505354",
		cuff = Color3.fromRGB(83, 76, 53),
	}),
	op_mtp_combat = table.freeze({
		shirt = "rbxassetid://106324336478708",
		pants = "rbxassetid://106118322190247",
		sleeve = "rbxassetid://126084939130119",
		cuff = Color3.fromRGB(85, 78, 55),
	}),
	op_woodland = table.freeze({
		shirt = "rbxassetid://107845172211167",
		pants = "rbxassetid://105681238042830",
		sleeve = "rbxassetid://119139575407735",
		cuff = Color3.fromRGB(50, 52, 34),
	}),
	op_flecktarn = table.freeze({
		shirt = "rbxassetid://135764394610193",
		pants = "rbxassetid://117501017628938",
		sleeve = "rbxassetid://125851760383282",
		cuff = Color3.fromRGB(45, 47, 30),
	}),
	op_digital_flora = table.freeze({
		shirt = "rbxassetid://94511522855259",
		pants = "rbxassetid://90606451167057",
		sleeve = "rbxassetid://113820796752315",
		cuff = Color3.fromRGB(44, 53, 31),
	}),
	op_desert_tan = table.freeze({
		shirt = "rbxassetid://114299291971856",
		pants = "rbxassetid://92066207625152",
		sleeve = "rbxassetid://118216528748722",
		cuff = Color3.fromRGB(98, 80, 55),
	}),
	op_ranger_green = table.freeze({
		shirt = "rbxassetid://128854885368584",
		pants = "rbxassetid://83220379087117",
		sleeve = "rbxassetid://93346919451762",
		cuff = Color3.fromRGB(50, 55, 42),
	}),
	op_black = table.freeze({
		shirt = "rbxassetid://78505808858774",
		pants = "rbxassetid://72244524646941",
		sleeve = "rbxassetid://126982922225453",
		cuff = Color3.fromRGB(20, 21, 23),
	}),
} :: { [string]: Outfit })

-- Drifter outfits, picked per NPC by seed.
Wear.DRIFTER = table.freeze({
	table.freeze({
		id = "drifter_hoodie",
		shirt = "rbxassetid://113980691882397",
		pants = "rbxassetid://94159911944149",
		sleeve = "rbxassetid://139461704550550",
	}),
	table.freeze({
		id = "drifter_tracksuit",
		shirt = "rbxassetid://111942394197509",
		pants = "rbxassetid://96135929293142",
		sleeve = "rbxassetid://105137656780739",
	}),
	table.freeze({
		id = "drifter_workwear",
		shirt = "rbxassetid://137998450232844",
		pants = "rbxassetid://93249196222366",
		sleeve = "rbxassetid://81843453559611",
	}),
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
