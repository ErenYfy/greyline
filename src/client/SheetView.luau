--!strict
-- Draws sheets (Shared/Menu/Sheet) and keeps the instances between draws.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Style = require(ReplicatedStorage.Shared.Menu.Style)

local SheetView = {}
SheetView.__index = SheetView

type Row = { label: TextLabel, stroke: UIStroke }

export type SheetView = {
	draw: (self: SheetView, sheet: Sheet.Sheet, hover: number?) -> (),
}

local ALIGN = {
	left = Enum.TextXAlignment.Left,
	right = Enum.TextXAlignment.Right,
	middle = Enum.TextXAlignment.Center,
}

local function colour(c: Style.Colour, lighter: number): Color3
	return Color3.fromRGB(
		math.min(255, c[1] + lighter),
		math.min(255, c[2] + lighter),
		math.min(255, c[3] + lighter)
	)
end

function SheetView.new(parent: Instance): SheetView
	return setmetatable({ parent = parent, rows = {} :: { Row } }, SheetView) :: any
end

local function newRow(parent: Instance, index: number): Row
	local label = Instance.new("TextLabel")
	label.BorderSizePixel = 0
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.ZIndex = index
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = label
	label.Parent = parent
	return { label = label, stroke = stroke }
end

-- `hover` is the element the mouse is on.
function SheetView.draw(self: any, sheet: Sheet.Sheet, hover: number?)
	for i, element in sheet do
		local row: Row = self.rows[i]
		if row == nil then
			row = newRow(self.parent, i)
			self.rows[i] = row
		end
		local label, stroke = row.label, row.stroke
		label.Position = UDim2.fromOffset(element.x, element.y)
		label.Size = UDim2.fromOffset(element.w, element.h)
		label.BackgroundTransparency = if element.fill then element.fade or 0 else 1
		if element.fill then
			label.BackgroundColor3 = colour(element.fill, if hover == i then 14 else 0)
		end
		stroke.Enabled = element.line ~= nil
		if element.line then
			stroke.Color = colour(element.line, 0)
		end
		label.Text = element.text or ""
		label.TextSize = element.size or 14
		label.Font = if element.bold then Enum.Font.GothamBold else Enum.Font.GothamMedium
		label.TextColor3 = colour(element.colour or Style.text, 0)
		label.TextXAlignment = ALIGN[element.align or "left"]
		label.TextStrokeTransparency = if element.fill then 1 else 0.75
		label.Visible = true
	end
	for i = #sheet + 1, #self.rows do
		self.rows[i].label.Visible = false
	end
end

return SheetView
