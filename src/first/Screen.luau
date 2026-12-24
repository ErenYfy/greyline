--!strict
-- Draws the loading screen. Also the one that stays up on the way from one place
-- to the other (client/Leaving).
local Layout = require(script.Parent:WaitForChild("Layout")) :: any

export type Screen = {
	gui: ScreenGui,
	draw: (self: Screen, view: any) -> (),
	fade: (self: Screen, share: number) -> (),
}

local Screen = {}
Screen.__index = Screen

local WHITE = Color3.new(1, 1, 1)

type Row = { box: Frame, gradient: UIGradient, label: TextLabel }

local function colour(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

function Screen.new(): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Loading"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 1000
	local group = Instance.new("CanvasGroup") -- so all of it can fade out together
	group.Size = UDim2.fromScale(1, 1)
	group.BackgroundTransparency = 1
	group.Parent = gui
	return setmetatable({ gui = gui, group = group, rows = {} :: { Row } }, Screen) :: any
end

local function row(parent: Instance, i: number): Row
	local box = Instance.new("Frame")
	box.BorderSizePixel = 0
	box.ZIndex = i
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Parent = box
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.RichText = true
	label.Parent = box
	box.Parent = parent
	return { box = box, gradient = gradient, label = label }
end

-- Roblox has no letter spacing, so small spaces go in between.
local function apart(text: string, size: number): string
	return table.concat(string.split(text, ""), `<font size="{math.max(1, size // 2)}"> </font>`)
end

function Screen.draw(self: any, view: any)
	for i, e in Layout.solve(view) do
		local r: Row = self.rows[i]
		if r == nil then
			r = row(self.group, i)
			self.rows[i] = r
		end
		r.box.Position = UDim2.fromOffset(e.x, e.y)
		r.box.Size = UDim2.fromOffset(e.w, e.h)
		r.box.BackgroundTransparency = if e.fill then 0 else 1
		r.gradient.Enabled = e.low ~= nil
		if e.low then
			r.box.BackgroundColor3 = WHITE
			r.gradient.Color = ColorSequence.new(colour(e.fill), colour(e.low))
		elseif e.fill then
			r.box.BackgroundColor3 = colour(e.fill)
		end
		r.label.Visible = e.text ~= nil
		if e.text then
			local size = math.floor(e.size * Layout.FONT_SCALE + 0.5)
			r.label.Text = if e.spaced then apart(e.text, size) else e.text
			r.label.TextSize = size
			r.label.TextColor3 = colour(e.colour)
			r.label.FontFace =
				Font.new(Layout.FONT, if e.bold then Enum.FontWeight.Bold else Enum.FontWeight.Regular)
			r.label.TextXAlignment = if e.align == "right"
				then Enum.TextXAlignment.Right
				else Enum.TextXAlignment.Left
		end
	end
end

-- 0 is all there, 1 is gone.
function Screen.fade(self: any, share: number)
	self.group.GroupTransparency = share
end

return Screen
