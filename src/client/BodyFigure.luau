--!strict
-- An original body figure drawn from plain frames: head, thorax, stomach, two
-- arms and two legs. Each part is a button tinted by its hp fraction, with
-- small effect markers. Used large in the inventory health panel and small on
-- the raid HUD.

local Theme = require(script.Parent.Theme)
local HealthView = require(script.Parent.HealthView)

export type BodyFigure = {
	root: Frame,
	parts: { [string]: TextButton },
	set: (self: BodyFigure, snap: HealthView.Snapshot) -> (),
	setHighlight: (self: BodyFigure, on: boolean) -> (),
}

-- Unscaled layout in pixels: x, y, width, height.
local LAYOUT: { [string]: { number } } = {
	head = { 60, 0, 40, 40 },
	thorax = { 38, 44, 84, 72 },
	stomach = { 42, 118, 76, 52 },
	leftArm = { 0, 46, 34, 120 },
	rightArm = { 126, 46, 34, 120 },
	leftLeg = { 40, 174, 38, 132 },
	rightLeg = { 82, 174, 38, 132 },
}
local WIDTH, HEIGHT = 160, 306

-- Effect marker look: background colour and glyph (detailed figure only).
local MARKERS: { { string } } = {
	{ "lightBleed", "b" },
	{ "heavyBleed", "B" },
	{ "fracture", "F" },
	{ "destroyed", "X" },
}
local MARKER_COLORS: { [string]: Color3 } = {
	lightBleed = Color3.fromRGB(150, 60, 50),
	heavyBleed = Color3.fromRGB(210, 40, 36),
	fracture = Color3.fromRGB(190, 186, 170),
	destroyed = Color3.fromRGB(12, 10, 10),
}

local BodyFigure = {}

BodyFigure.MARKER_COLORS = MARKER_COLORS

function BodyFigure.size(scale: number): Vector2
	return Vector2.new(WIDTH * scale, HEIGHT * scale)
end

-- `detailed` adds hp text and lettered markers (inventory); the small HUD
-- figure only shows colours and marker dots.
function BodyFigure.new(parent: Instance, scale: number, detailed: boolean): BodyFigure
	local root = Theme.make("Frame", {
		Name = "Body",
		Size = UDim2.fromOffset(WIDTH * scale, HEIGHT * scale),
		BackgroundTransparency = 1,
		Parent = parent,
	}) :: Frame

	local parts: { [string]: TextButton } = {}
	local hpLabels: { [string]: TextLabel } = {}
	local maxLabels: { [string]: TextLabel } = {}
	local markerRows: { [string]: Frame } = {}
	local strokes: { UIStroke } = {}

	for _, name in HealthView.PARTS do
		local l = LAYOUT[name]
		local button = Theme.make("TextButton", {
			Name = name,
			Position = UDim2.fromOffset(l[1] * scale, l[2] * scale),
			Size = UDim2.fromOffset(l[3] * scale, l[4] * scale),
			BackgroundColor3 = Theme.Colors.PanelLight,
			BorderSizePixel = 0,
			AutoButtonColor = false,
			Text = "",
			Active = detailed,
			Selectable = false,
			Parent = root,
		}) :: TextButton
		Theme.corner(
			button,
			if name == "head" then math.floor(20 * scale) else math.max(1, math.floor(4 * scale))
		)
		local stroke = Theme.make("UIStroke", {
			Color = Theme.Colors.Background,
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = button,
		}) :: UIStroke
		table.insert(strokes, stroke)
		parts[name] = button

		if detailed then
			hpLabels[name] = Theme.label("", 13, {
				Name = "Hp",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, -6),
				Size = UDim2.new(1, 0, 0, 14),
				FontFace = Theme.FontBold,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = Theme.Colors.Background,
				Parent = button,
			})
			maxLabels[name] = Theme.label("", 10, {
				Name = "Max",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, 7),
				Size = UDim2.new(1, 0, 0, 11),
				FontFace = Theme.Mono,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = Theme.Colors.Background,
				Parent = button,
			})
		end
		local row = Theme.make("Frame", {
			Name = "Markers",
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(1, -4, 0, if detailed then 13 else 4),
			BackgroundTransparency = 1,
			Parent = button,
		}) :: Frame
		Theme.make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, if detailed then 2 else 1),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = row,
		})
		markerRows[name] = row
	end

	local figure = {}
	figure.root = root
	figure.parts = parts

	function figure.set(_self: BodyFigure, snap: HealthView.Snapshot)
		for _, name in HealthView.PARTS do
			local p = snap.parts[name]
			local button = parts[name]
			if p == nil or button == nil then
				continue
			end
			local destroyed = p.hp <= 0
			button.BackgroundColor3 = HealthView.partColor(p.hp, p.max)
			local hpLabel = hpLabels[name]
			if hpLabel ~= nil then
				hpLabel.Text = tostring(math.floor(math.max(0, p.hp) + 0.5))
				hpLabel.TextColor3 = if destroyed then Theme.Colors.Bad else Theme.Colors.Background
			end
			local maxLabel = maxLabels[name]
			if maxLabel ~= nil then
				maxLabel.Text = `/{p.max}`
				maxLabel.TextColor3 = if destroyed then Theme.Colors.TextDim else Theme.Colors.Background
			end
			local row = markerRows[name]
			for _, child in row:GetChildren() do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
			local active: { [string]: boolean } = {
				lightBleed = p.lightBleed,
				heavyBleed = p.heavyBleed,
				fracture = p.fracture,
				destroyed = destroyed,
			}
			for order, m in MARKERS do
				local key = m[1]
				if not active[key] then
					continue
				end
				local size = if detailed then 13 else 4
				local marker = Theme.make("Frame", {
					Name = key,
					Size = UDim2.fromOffset(size, size),
					BackgroundColor3 = MARKER_COLORS[key],
					BorderSizePixel = 0,
					LayoutOrder = order,
					Parent = row,
				}) :: Frame
				if detailed then
					Theme.stroke(marker, Theme.Colors.Background)
					Theme.label(m[2], 10, {
						Size = UDim2.fromScale(1, 1),
						FontFace = Theme.FontBold,
						TextXAlignment = Enum.TextXAlignment.Center,
						TextColor3 = if key == "fracture" then Theme.Colors.Background else Theme.Colors.Text,
						Parent = marker,
					})
				end
			end
		end
	end

	-- Outline every part while a medical item is being applied.
	function figure.setHighlight(_self: BodyFigure, on: boolean)
		for _, stroke in strokes do
			stroke.Color = if on then Theme.Colors.Accent else Theme.Colors.Background
			stroke.Thickness = if on then 2 else 1
		end
	end

	return (figure :: any) :: BodyFigure
end

return BodyFigure
