--!strict
-- Draws the loading screen. Also the one that stays up on the way from one place
-- to the other (client/Leaving).
local Layout = require(script.Parent:WaitForChild("Layout")) :: any

export type Screen = {
	gui: ScreenGui,
	draw: (self: Screen, view: any) -> (),
	fade: (self: Screen, share: number) -> (),
}

local WORDS = 0.4 -- share of the fading

local Screen = {}
Screen.__index = Screen

type Row = { box: Frame, label: TextLabel }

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
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = box
	box.Parent = parent
	return { box = box, label = label }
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
		if e.fill then
			r.box.BackgroundColor3 = colour(e.fill)
		end
		r.label.Visible = e.text ~= nil
		if e.text then
			r.label.Text = e.text
			r.label.TextSize = math.floor(e.size + 0.5)
			r.label.TextColor3 = colour(e.colour)
			r.label.FontFace =
				Font.new(Layout.FONT, if e.bold then Enum.FontWeight.Bold else Enum.FontWeight.Regular)
			r.label.TextXAlignment = if e.align == "right"
				then Enum.TextXAlignment.Right
				else Enum.TextXAlignment.Left
		end
	end
end

-- 0 is all there, 1 is gone. The words go first, or they would lie on those of
-- the menu for a moment.
function Screen.fade(self: any, share: number)
	local words = math.clamp(share / WORDS, 0, 1)
	for i, r: Row in self.rows do
		r.label.TextTransparency = words
		if i > 1 and r.box.BackgroundTransparency < 1 then
			r.box.BackgroundTransparency = words
		end
	end
	self.group.GroupTransparency = math.clamp((share - WORDS) / (1 - WORDS), 0, 1)
end

return Screen
