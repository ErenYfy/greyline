--!strict
-- Dark military UI palette and helpers shared by every client screen.

local Theme = {}

Theme.Font = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
Theme.FontBold = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
Theme.Mono = Font.new("rbxasset://fonts/families/RobotoMono.json", Enum.FontWeight.Regular)

Theme.Colors = table.freeze({
	Background = Color3.fromRGB(14, 15, 14),
	Panel = Color3.fromRGB(24, 26, 24),
	PanelLight = Color3.fromRGB(34, 37, 34),
	Cell = Color3.fromRGB(30, 33, 30),
	CellLine = Color3.fromRGB(52, 56, 50),
	Text = Color3.fromRGB(214, 210, 196),
	TextDim = Color3.fromRGB(138, 136, 126),
	Accent = Color3.fromRGB(176, 150, 92), -- worn brass
	Good = Color3.fromRGB(110, 170, 110),
	Bad = Color3.fromRGB(180, 70, 60),
})

-- Item tile colours by category: muted so the grid stays readable.
Theme.Category = table.freeze({
	Weapon = Color3.fromRGB(58, 60, 56),
	Ammo = Color3.fromRGB(86, 74, 46),
	Magazine = Color3.fromRGB(70, 64, 48),
	Armor = Color3.fromRGB(56, 64, 70),
	Helmet = Color3.fromRGB(56, 64, 70),
	Rig = Color3.fromRGB(60, 68, 52),
	Backpack = Color3.fromRGB(60, 68, 52),
	Container = Color3.fromRGB(48, 52, 60),
	Medical = Color3.fromRGB(96, 52, 50),
	Food = Color3.fromRGB(78, 84, 56),
	Drink = Color3.fromRGB(52, 74, 88),
	Key = Color3.fromRGB(100, 88, 50),
	Barter = Color3.fromRGB(66, 62, 58),
	Valuable = Color3.fromRGB(92, 80, 52),
	Mod = Color3.fromRGB(62, 58, 70),
	Money = Color3.fromRGB(70, 90, 64),
	Headset = Color3.fromRGB(52, 58, 62),
	FaceCover = Color3.fromRGB(58, 60, 54),
	Eyewear = Color3.fromRGB(50, 62, 68),
	Armband = Color3.fromRGB(64, 58, 60),
	Melee = Color3.fromRGB(66, 62, 56),
} :: { [string]: Color3 })

export type Props = { [string]: any }

-- Create an instance with properties and children in one call.
function Theme.make(className: string, props: Props, children: { Instance }?): Instance
	local inst = Instance.new(className)
	for key, value in props do
		if key ~= "Parent" then
			(inst :: any)[key] = value
		end
	end
	if children then
		for _, child in children do
			child.Parent = inst
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function Theme.label(text: string, size: number, props: Props?): TextLabel
	local p: Props = {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		FontFace = Theme.Font,
		TextColor3 = Theme.Colors.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
	}
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	return Theme.make("TextLabel", p) :: TextLabel
end

function Theme.corner(parent: Instance, radius: number)
	Theme.make("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function Theme.stroke(parent: Instance, color: Color3, thickness: number?)
	Theme.make("UIStroke", { Color = color, Thickness = thickness or 1, Parent = parent })
end

return Theme
