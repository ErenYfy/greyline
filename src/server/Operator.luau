--!strict
-- The in-game operator every player plays as. Players never wear their Roblox
-- avatar in Greyline: everyone gets a plain R15 operator built from a fixed
-- HumanoidDescription (body colours) plus the preset's uniform (Wear.luau). A small set of
-- presets is the base for the later first-join character picker; cosmetics
-- come in a later phase.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Wear = require(ReplicatedStorage.Shared.Wear)
local WearMesh = require(ReplicatedStorage.Shared.WearMesh)

local Operator = {}

export type Preset = {
	id: string,
	skin: Color3,
	top: Color3, -- torso and arms (the jacket; first-person arms show it)
	bottom: Color3, -- legs
	-- Cosmetic layers worn on top (GearLook ids).
	faceCover: string?,
	eyewear: string?,
	headset: string?,
	helmetAddon: string?,
	kneepads: string?,
}

local presets: { Preset } = {
	{
		id = "op_olive",
		skin = Color3.fromRGB(204, 160, 128),
		top = Color3.fromRGB(78, 82, 62),
		bottom = Color3.fromRGB(52, 54, 50),
		faceCover = "balaclava",
		eyewear = "glasses",
		headset = "headset_comms",
		helmetAddon = "nvg_shroud",
	},
	{
		id = "op_grey",
		skin = Color3.fromRGB(150, 108, 80),
		top = Color3.fromRGB(70, 72, 74),
		bottom = Color3.fromRGB(46, 47, 50),
		faceCover = "balaclava",
		eyewear = "goggles",
		headset = "headset_comms",
		helmetAddon = "nvg_raised",
	},
	{
		id = "op_tan",
		skin = Color3.fromRGB(110, 76, 56),
		top = Color3.fromRGB(122, 108, 84),
		bottom = Color3.fromRGB(64, 60, 52),
		faceCover = "shemagh",
		eyewear = "glasses",
		headset = "headset_comms",
	},
	{
		id = "op_combat",
		skin = Color3.fromRGB(176, 132, 100),
		top = Color3.fromRGB(70, 80, 58),
		bottom = Color3.fromRGB(60, 66, 48),
		faceCover = "balaclava",
		eyewear = "glasses",
		headset = "headset_comms",
		helmetAddon = "nvg_shroud",
	},
	{
		id = "op_softshell",
		skin = Color3.fromRGB(204, 160, 128),
		top = Color3.fromRGB(56, 58, 60),
		bottom = Color3.fromRGB(120, 100, 74),
		eyewear = "glasses",
		headset = "headset_comms",
	},
	{
		id = "op_rolled",
		skin = Color3.fromRGB(204, 160, 128),
		top = Color3.fromRGB(36, 50, 84),
		bottom = Color3.fromRGB(150, 130, 98),
		faceCover = "shemagh",
		eyewear = "glasses",
		headset = "headset_comms",
	},
}
Operator.PRESETS = presets

function Operator.preset(id: string?): Preset
	for _, p in presets do
		if p.id == id then
			return p
		end
	end
	return presets[1]
end

function Operator.description(id: string?): HumanoidDescription
	local p = Operator.preset(id)
	local desc = Instance.new("HumanoidDescription")
	desc.HeadColor = p.skin
	desc.TorsoColor = p.top
	desc.LeftArmColor = p.top
	desc.RightArmColor = p.top
	desc.LeftLegColor = p.bottom
	desc.RightLegColor = p.bottom
	return desc
end

-- The preset's uniform (Shirt + Pants). Call after the character loads.
function Operator.dress(character: Model, id: string?)
	local p = Operator.preset(id)
	local outfit = Wear.OPERATOR[p.id]
	if outfit ~= nil then
		Wear.dress(character, outfit)
	end
	-- 3D clothing shells over the blocks, where the outfit has them.
	WearMesh.apply(character, p.id)
	-- The first-person arms read this to match the sleeves (Viewmodel).
	character:SetAttribute("Outfit", p.id)
end

return Operator
