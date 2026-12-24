--!strict
-- Draws sheets (Shared/Menu/Sheet) and keeps the instances between draws.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Style = require(ReplicatedStorage.Shared.Menu.Style)

local SheetView = {}
SheetView.__index = SheetView

-- What the mouse is on, in whichever sheet: MenuSounds wants to know.
local under: { view: any, element: Sheet.Element }? = nil

type Row = { label: TextLabel, stroke: UIStroke, corner: UICorner?, image: ImageLabel? }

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

-- Few elements have these, so they're made when first needed.
local function extras(row: Row, element: Sheet.Element)
	local corner = row.corner
	if element.round and corner == nil then
		corner = Instance.new("UICorner")
		corner.Parent = row.label
		row.corner = corner
	end
	if corner then
		corner.CornerRadius = UDim.new(0, element.round or 0)
	end
	local id = if element.picture then Pictures[element.picture] else nil
	local image = row.image
	if id and image == nil then
		image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.ScaleType = Enum.ScaleType.Fit
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Parent = row.label
		row.image = image
	end
	if image then
		image.Visible = id ~= nil
		image.Image = id or ""
		image.ImageTransparency = element.fade or 0
		image.Rotation = if element.turned then -90 else 0
		image.Size = if element.turned
			then UDim2.fromOffset(element.h, element.w)
			else UDim2.fromOffset(element.w, element.h)
		image.ZIndex = row.label.ZIndex
	end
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
	return { label = label, stroke = stroke, corner = nil, image = nil }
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
		label.Rotation = element.turn or 0
		extras(row, element)
		label.Visible = true
	end
	for i = #sheet + 1, #self.rows do
		self.rows[i].label.Visible = false
	end
	if hover then
		under = { view = self, element = sheet[hover] }
	elseif under and under.view == self then
		under = nil
	end
end

function SheetView.hovered(): Sheet.Element?
	if under == nil then
		return nil
	end
	local gui: Instance = under.view.parent
	return if gui:IsA("ScreenGui") and not gui.Enabled then nil else under.element
end

return SheetView
