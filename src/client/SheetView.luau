--!strict
-- Draws sheets (Shared/Menu/Sheet) and keeps the instances between draws.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Effects = require(ReplicatedStorage.Shared.Effects.Pictures)
local GunPicture = require("./GunPicture")
local Input = require("./Input")
local Letters = require(ReplicatedStorage.Shared.Menu.Letters)
local Look = require(ReplicatedStorage.Shared.Menu.Look)
local Pictures = require(ReplicatedStorage.Shared.Items.Pictures)
local Pointer = require("./Pointer")
local Sheet = require(ReplicatedStorage.Shared.Menu.Sheet)
local Style = require(ReplicatedStorage.Shared.Menu.Style)

local SheetView = {}
SheetView.__index = SheetView

-- What the mouse is on, in whichever sheet: MenuSounds wants to know.
local under: { view: any, element: Sheet.Element }? = nil

-- The box is behind, with fill, outline and picture; the text is in front, so
-- a gradient doesn't colour the letters.
type Row = {
	box: Frame,
	stroke: UIStroke,
	corner: UICorner?,
	image: ImageLabel?,
	gun: GunPicture.Shot?, -- instead of the image, once it is there
	before: GunPicture.Shot?, -- the same gun with other parts, until then
	gradient: UIGradient?,
	thin: UIGradient?,
	label: TextLabel?,
	-- What it shows now, so that only what changed is set again: most screens
	-- are drawn every frame and hardly ever change.
	shown: Sheet.Element?, -- nil while it's hidden
	hover: boolean,
	text: string?,
}

export type SheetView = {
	draw: (self: SheetView, sheet: Sheet.Sheet, hover: number?) -> (),
}

local NORMAL = Font.new(Style.font, Enum.FontWeight.Regular)
local BOLD = Font.new(Style.font, Enum.FontWeight.Bold)
local LOOK = Font.new(Look.font, Enum.FontWeight.Regular)
local LOOK_BOLD = Font.new(Look.font, Enum.FontWeight.Bold)
local BOLDER = 1.04 -- how much wider bold letters are
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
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

local DOWN = {
	top = Enum.TextYAlignment.Top,
	middle = Enum.TextYAlignment.Center,
	bottom = Enum.TextYAlignment.Bottom,
}

local function forget(row: Row)
	if row.before then
		GunPicture.give(row.before)
		row.before = nil
	end
end

-- A part went on or off: what it was stands there until the new one does. Its still
-- picture would be another gun for a moment.
local function same(row: Row, next: Sheet.Element?, sheet: Sheet.Sheet): boolean
	local shot = row.gun
	local text = next and next.gun
	if shot == nil or text == nil or not GunPicture.settled(shot) then
		return false
	elseif string.match(text, "^[^;]+") ~= string.match(shot.text, "^[^;]+") then
		return false
	end
	for _, element in sheet do
		if element.gun == shot.text then
			return false -- it only moved to another row
		end
	end
	return true
end

local function putAway(row: Row)
	forget(row)
	if row.gun then
		GunPicture.give(row.gun)
		row.gun = nil
	end
end

-- A gun with other parts than on its still picture. That one stays until this
-- one is there.
local function gunOn(row: Row, element: Sheet.Element)
	local share = 1 - (element.pad or 0)
	local w, h = element.w * share, element.h * share
	local text = element.gun
	local shot = row.gun
	if shot and not (text and GunPicture.suits(shot, text, w, h, element.turned)) then
		putAway(row)
		shot = nil
	end
	if text == nil then
		return
	end
	local new = shot or GunPicture.take(text, w, h, element.turned)
	row.gun = new
	local function show()
		GunPicture.fit(new, w, h, element.turned)
		-- It only gets its surfaces while it is drawn. Without them the cell was empty.
		local there = GunPicture.settled(new) or (new.ready and row.image == nil)
		if there then
			forget(row)
		end
		new.frame.Visible = new.ready
		new.frame.ImageTransparency = if there then element.fade or 0 else GunPicture.CLEAR
		if row.image then
			row.image.Visible = not there and row.before == nil
		end
	end
	new.told = show
	new.frame.Position = UDim2.fromScale(0.5, 0.5)
	new.frame.Parent = row.box
	show()
end

-- The quarter of the round glow that gets thinner towards that corner: where it
-- starts on the picture, and half of how big that is.
local PIECES = 1024 -- pixels of a picture that is shown in pieces (Menu/DrawnMap), each way
local HALF = 64
local QUARTERS = {
	upleft = Vector2.zero,
	upright = Vector2.new(HALF, 0),
	downleft = Vector2.new(0, HALF),
	downright = Vector2.new(HALF, HALF),
}

-- Drawn with the picture of a glow, all of it or a quarter.
local function spot(element: Sheet.Element): boolean
	return element.soft == true and (element.fades == nil or QUARTERS[element.fades] ~= nil)
end

-- Few elements have these, so they're made when first needed.
local function extras(row: Row, element: Sheet.Element)
	local corner = row.corner
	if element.round and corner == nil then
		corner = Instance.new("UICorner")
		corner.Parent = row.box
		row.corner = corner
	end
	if corner then
		corner.CornerRadius = UDim.new(0, element.round or 0)
	end
	local id = if element.picture
		then Pictures[element.picture]
		elseif spot(element) then (Effects.puff("glow"))
		else nil
	local image = row.image
	if id and image == nil then
		image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Parent = row.box
		row.image = image
	end
	if image then
		local share = 1 - (element.pad or 0)
		local w, h = element.w * share, element.h * share
		local piece = element.piece
		image.ScaleType = if element.soft or piece then Enum.ScaleType.Stretch else Enum.ScaleType.Fit
		image.ImageColor3 = if element.soft and element.fill
			then colour(element.fill, 0)
			elseif element.shape then BLACK
			else WHITE
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Visible = id ~= nil
		image.Image = id or ""
		local quarter = if element.soft and element.fades then QUARTERS[element.fades] else nil
		if piece then
			image.ImageRectOffset = Vector2.new(piece.x, piece.y) * PIECES
			image.ImageRectSize = Vector2.new(piece.w, piece.h) * PIECES
		else
			image.ImageRectOffset = quarter or Vector2.zero
			image.ImageRectSize = if quarter then Vector2.one * HALF else Vector2.zero
		end
		image.ImageTransparency = element.fade or 0
		image.Rotation = if element.turned then -90 else 0
		image.Size = if element.turned then UDim2.fromOffset(h, w) else UDim2.fromOffset(w, h)
	end
	gunOn(row, element)
end

-- Degrees to turn a gradient that is full at its start.
local THINNER = { right = 0, down = 90, left = 180, up = 270 }
local STRAIGHT = NumberSequence.new(0, 1)
-- As thin as the picture of a round glow from its middle to its edge, so that a
-- quarter of that one fits into the corner between two of these.
local GLOW = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0),
	NumberSequenceKeypoint.new(0.1, 0.1),
	NumberSequenceKeypoint.new(0.35, 0.67),
	NumberSequenceKeypoint.new(0.5, 0.86),
	NumberSequenceKeypoint.new(0.7, 0.96),
	NumberSequenceKeypoint.new(1, 1),
})

local function paint(row: Row, element: Sheet.Element, hover: boolean)
	local box, gradient = row.box, row.gradient
	local fill, low = element.fill, element.low
	local lighter = if hover and element.over == nil and element.overText == nil then 14 else 0
	if hover and element.over then
		fill, low = element.over, nil
	end
	box.BackgroundTransparency = if fill and not spot(element) then element.fade or 0 else 1
	if fill and low and gradient == nil then
		gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Parent = box
		row.gradient = gradient
	end
	if gradient then
		gradient.Enabled = low ~= nil
	end
	if fill and low and gradient then
		box.BackgroundColor3 = WHITE
		gradient.Color = ColorSequence.new(colour(fill, lighter), colour(low, lighter))
	elseif fill then
		box.BackgroundColor3 = colour(fill, lighter)
	end
	local thin = row.thin
	if element.fades and thin == nil then
		thin = Instance.new("UIGradient")
		thin.Parent = box
		row.thin = thin
	end
	if thin then
		thin.Enabled = element.fades ~= nil
		thin.Transparency = if element.soft then GLOW else STRAIGHT
		thin.Rotation = THINNER[element.fades or "right"] or 0
	end
	row.stroke.Enabled = element.line ~= nil
	if element.line then
		row.stroke.Color = colour(element.line, lighter)
	end
end

-- Roblox has no letter spacing, so small spaces go in between.
local function apart(text: string, size: number): string
	local letters = {}
	for _, code in utf8.codes(text) do
		local letter = utf8.char(code)
		letter = if letter == "&" then "&amp;" elseif letter == "<" then "&lt;" else letter
		table.insert(letters, letter)
	end
	return table.concat(letters, `<font size="{math.max(1, math.floor(size * 0.5))}"> </font>`)
end

local function place(row: Row, element: Sheet.Element)
	local inset, cut = element.inset or 0, element.cut
	if cut then
		-- The box is only as big as what is seen, and hides the rest of what is in it.
		local top = math.max(element.y, cut[1])
		row.box.Position = UDim2.fromOffset(element.x, top)
		row.box.Size = UDim2.fromOffset(element.w, math.min(element.y + element.h, cut[2]) - top)
		local middle = UDim2.fromOffset(element.w / 2, element.y + element.h / 2 - top)
		if row.image then
			row.image.Position = middle
		end
		if row.gun then
			row.gun.frame.Position = middle
		end
		if row.before then
			row.before.frame.Position = middle
		end
		if row.label then
			row.label.Position = UDim2.fromOffset(inset, element.y + inset / 2 - top)
		end
		return
	end
	row.box.Position = UDim2.fromOffset(element.x, element.y)
	if row.label then
		row.label.Position = UDim2.fromOffset(element.x + inset, element.y + inset / 2)
	end
end

local function write(row: Row, element: Sheet.Element, parent: Instance, hover: boolean)
	local label = row.label
	if element.text == nil or element.text == "" then
		if label then
			label.Visible = false
		end
		return
	end
	if label == nil then
		label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.BorderSizePixel = 0
		label.ZIndex = row.box.ZIndex + 1
		row.label = label
	end
	assert(label, "no label")
	label.Parent = if element.cut then row.box else parent
	local size = math.floor((element.size or 14) * (if element.look then 1 else Style.fontScale) + 0.5)
	local inset = element.inset or 0
	label.Size = UDim2.fromOffset(element.w - inset * 2, element.h - inset)
	label.RichText = element.spaced == true
	local text = row.text :: string
	label.Text = if element.spaced then apart(text, size) else text
	label.TextSize = size
	label.FontFace = if element.look
		then if element.bold then LOOK_BOLD else LOOK
		elseif element.bold then BOLD
		else NORMAL
	-- Small letters come out up to a tenth wider than they should, and a word that was
	-- made to fit got dots instead of its end. It may stand over by that much.
	local wide = Letters.width(text, size) * (if element.bold then BOLDER else 1)
	label.TextTruncate = if element.look
			and not element.spaced
			and wide <= element.w - inset * 2 + 1
		then Enum.TextTruncate.None
		else Enum.TextTruncate.AtEnd
	label.TextColor3 = colour((if hover then element.overText else nil) or element.colour or Style.text, 0)
	label.TextXAlignment = ALIGN[element.align or "left"]
	label.TextYAlignment = DOWN[element.down or "middle"]
	-- Text on a picture or on the game itself needs an edge to be readable.
	local fade = if element.fill or element.picture then 0 else element.fade or 0
	label.TextTransparency = fade
	local flat = element.flat or element.fill and element.picture == nil
	label.TextStrokeTransparency = if flat then 1 else 0.7 + 0.3 * fade
	label.Rotation = element.turn or 0
	label.Visible = true
end

function SheetView.new(parent: Instance): SheetView
	return setmetatable({ parent = parent, rows = {} :: { Row } }, SheetView) :: any
end

local function newRow(parent: Instance, index: number): Row
	local box = Instance.new("Frame")
	box.BorderSizePixel = 0
	box.ZIndex = index * 2
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = box
	box.Parent = parent
	return { box = box, stroke = stroke, hover = false }
end

-- `hover` is the element the mouse is on.
function SheetView.draw(self: any, sheet: Sheet.Sheet, hover: number?)
	if hover then
		Pointer.over()
	end
	-- First all that is over, so that a list that moved finds its guns again.
	for i, row: Row in self.rows do
		if row.gun and (sheet[i] == nil or sheet[i].gun ~= row.gun.text) then
			if same(row, sheet[i], sheet) then
				forget(row)
				row.gun, row.before = nil, row.gun
			else
				putAway(row)
			end
		elseif row.before and (sheet[i] == nil or sheet[i].gun == nil) then
			forget(row)
		end
	end
	for i, element in sheet do
		local row: Row = self.rows[i]
		if row == nil then
			row = newRow(self.parent, i)
			self.rows[i] = row
		end
		local on = hover == i
		-- The keys in it can change while the element stays the same.
		local text = if element.text then Input.show(element.text) else nil
		local change = if row.shown == nil
				or row.hover ~= on
				or row.text ~= text
			then "all"
			else Sheet.change(row.shown, element)
		if change == "none" then
			continue
		end
		row.shown, row.hover, row.text = table.clone(element), on, text
		if change == "all" then
			row.box.Size = UDim2.fromOffset(element.w, element.h)
			row.box.Rotation = element.turn or 0
			row.box.Visible = true
			row.box.ClipsDescendants = element.cut ~= nil
			paint(row, element, on)
			extras(row, element)
			write(row, element, self.parent, on)
		end
		place(row, element)
	end
	for i = #sheet + 1, #self.rows do
		local row: Row = self.rows[i]
		if row.shown then
			row.shown = nil
			row.box.Visible = false
			if row.label then
				row.label.Visible = false
			end
		end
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
	local gui = (under.view.parent :: Instance):FindFirstAncestorOfClass("ScreenGui")
	return if gui and not gui.Enabled then nil else under.element
end

return SheetView
