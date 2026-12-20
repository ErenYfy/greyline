--!strict
-- Shared look for the in-raid HUD: one condensed font, white text at about
-- 75% opacity, small sizes, everything hugging the screen edges.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Theme = require(ReplicatedStorage.Client.Theme)

local HudStyle = {}

local family = Font.fromEnum(Enum.Font.RobotoCondensed).Family
HudStyle.Font = Font.new(family, Enum.FontWeight.Medium)
HudStyle.FontBold = Font.new(family, Enum.FontWeight.Bold)

HudStyle.White = Color3.fromRGB(236, 234, 228)
HudStyle.North = Color3.fromRGB(200, 150, 46) -- #C8962E, muted amber
HudStyle.Alert = Theme.Colors.Bad
-- The magazine in the gun, among the ammo pips.
HudStyle.Accent = Color3.fromRGB(226, 190, 70)
-- Thin vitals bars, bottom right.
HudStyle.Health = Color3.fromRGB(112, 178, 96)
HudStyle.Stamina = Color3.fromRGB(110, 158, 214)
-- Dark fill behind pips, bars and key boxes.
HudStyle.Back = Color3.fromRGB(10, 10, 10)

-- Text transparency: normal HUD text, the brighter active state, dim extras.
HudStyle.Normal = 0.25
HudStyle.Active = 0.1
HudStyle.Dim = 0.55

-- Distance from the screen edge for every edge-anchored element.
HudStyle.Margin = 24

-- Height of the keybind hint strip along the bottom edge (Hud), and the gap
-- above it.
HudStyle.HintHeight = 16
HudStyle.HintGap = 10

-- Distance from the bottom edge for bottom-anchored elements: above the hint
-- strip when it is on.
function HudStyle.bottomInset(): number
	-- The strip is drawn at Config.Hud.Scale, so the gap above it scales too.
	return HudStyle.Margin
		+ if Config.Hud.KeyHints then (HudStyle.HintHeight + HudStyle.HintGap) * Config.Hud.Scale else 0
end

-- Text grows with tall screens (sizes are tuned for 900 px high).
function HudStyle.textScale(): number
	local camera = workspace.CurrentCamera
	local height = if camera then camera.ViewportSize.Y else 900
	return math.clamp(height / 900, 1, 1.8)
end

-- A HUD label: condensed font, white, transparent background, thin dark
-- stroke so it reads on bright sky without a panel behind it.
function HudStyle.label(text: string, size: number, props: Theme.Props?): TextLabel
	local p: Theme.Props = {
		FontFace = HudStyle.Font,
		TextColor3 = HudStyle.White,
		TextTransparency = HudStyle.Normal,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		TextStrokeTransparency = 0.85,
	}
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	return Theme.label(text, math.round(size * HudStyle.textScale()), p)
end

-- A plain filled rectangle (ticks, bars).
function HudStyle.rect(props: Theme.Props): Frame
	local p: Theme.Props = {
		BackgroundColor3 = HudStyle.White,
		BackgroundTransparency = HudStyle.Normal,
		BorderSizePixel = 0,
	}
	for k, v in props do
		p[k] = v
	end
	return Theme.make("Frame", p) :: Frame
end

return HudStyle
