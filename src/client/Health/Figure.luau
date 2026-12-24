--!strict
-- The small figure bottom left: one block per zone, coloured by its health,
-- with a line of text for each wound. Hidden while nothing is wrong.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Body = require(ReplicatedStorage.Shared.Health.Body)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

export type Figure = {
	show: (self: Figure, body: Body.Body) -> (),
	hide: (self: Figure) -> (),
}

type Hidden = {
	group: CanvasGroup,
	blocks: { [Zones.Zone]: Frame },
	wounds: TextLabel,
	needs: TextLabel,
	fade: Tween?,
	visible: boolean,
	hurtAt: number,
}

local Figure = {}
Figure.__index = Figure

-- Seen from the front like a mirror would show it: left is left.
-- x, y, width, height in units of one arm's width.
local BLOCKS: { [Zones.Zone]: { number } } = {
	head = { 1.4, 0, 1.2, 1.2 },
	thorax = { 1, 1.3, 2, 1.45 },
	stomach = { 1, 2.8, 2, 0.75 },
	leftArm = { 0, 1.3, 0.92, 2.25 },
	rightArm = { 3.08, 1.3, 0.92, 2.25 },
	leftLeg = { 1, 3.63, 0.96, 2.3 },
	rightLeg = { 2.04, 3.63, 0.96, 2.3 },
}
local UNIT = 17 -- pixels
local HEIGHT = 6 * UNIT

local FINE = Color3.fromRGB(176, 180, 168)
local HURT = Color3.fromRGB(214, 160, 74)
local BAD = Color3.fromRGB(190, 58, 44)
local GONE = Color3.fromRGB(28, 26, 25)
local TEXT = Color3.fromRGB(226, 224, 214)

local STAYS = 5 -- seconds on screen after the last trouble is over

local function colour(share: number): Color3
	if share <= 0 then
		return GONE
	elseif share > 0.5 then
		return HURT:Lerp(FINE, (share - 0.5) * 2)
	end
	return BAD:Lerp(HURT, share * 2)
end

local function text(parent: Instance, position: UDim2, anchor: Vector2, size: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.AnchorPoint = anchor
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamMedium
	label.TextSize = 13
	label.LineHeight = 1.2
	label.TextColor3 = TEXT
	label.TextStrokeTransparency = 0.75
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.RichText = true
	label.Text = ""
	label.Parent = parent
	return label
end

function Figure.new(parent: Instance): Figure
	local group = Instance.new("CanvasGroup")
	group.Name = "Figure"
	group.AnchorPoint = Vector2.new(0, 1)
	group.Position = UDim2.new(0, 28, 1, -28)
	group.Size = UDim2.fromOffset(360, 170)
	group.BackgroundTransparency = 1
	group.GroupTransparency = 1
	group.Parent = parent
	local blocks: { [Zones.Zone]: Frame } = {}
	for zone, at in BLOCKS do
		local block = Instance.new("Frame")
		block.Name = zone
		block.Position = UDim2.new(0, at[1] * UNIT, 1, at[2] * UNIT - HEIGHT)
		block.Size = UDim2.fromOffset(at[3] * UNIT - 1, at[4] * UNIT - 1)
		block.BackgroundColor3 = FINE
		block.BackgroundTransparency = 0.15
		block.BorderSizePixel = 0
		local edge = Instance.new("UIStroke")
		edge.Color = Color3.new(0, 0, 0)
		edge.Transparency = 0.6
		edge.Parent = block
		block.Parent = group
		blocks[zone] = block
	end
	local self: Hidden = {
		group = group,
		blocks = blocks,
		wounds = text(group, UDim2.new(0, 84, 1, -20), Vector2.new(0, 1), UDim2.fromOffset(270, 150)),
		needs = text(group, UDim2.new(0, 84, 1, 0), Vector2.new(0, 1), UDim2.fromOffset(270, 16)),
		fade = nil,
		visible = false,
		hurtAt = -math.huge,
	}
	return (setmetatable(self, Figure) :: any) :: Figure
end

local function setVisible(self: Hidden, visible: boolean)
	if self.visible == visible then
		return
	end
	self.visible = visible
	if self.fade then
		self.fade:Cancel()
	end
	local fade = TweenService:Create(
		self.group,
		TweenInfo.new(if visible then 0.2 else 0.8),
		{ GroupTransparency = if visible then 0 else 1 }
	)
	self.fade = fade
	fade:Play()
end

local function woundLines(body: Body.Body): string
	local lines = {}
	for _, zone in Zones.list do
		local part = body.parts[zone]
		local troubles = {}
		if part.heavy then
			table.insert(troubles, `<font color="#d65a44">heavy bleeding</font>`)
		end
		if part.light then
			table.insert(troubles, `<font color="#d69a5a">bleeding</font>`)
		end
		if part.hp <= 0 then
			table.insert(troubles, "destroyed")
		elseif part.broken then
			table.insert(troubles, "broken")
		end
		if #troubles > 0 then
			table.insert(lines, `{Zones.name[zone]}: {table.concat(troubles, ", ")}`)
		end
	end
	return table.concat(lines, "\n")
end

local function needsLine(body: Body.Body): string
	local words = {}
	if body.water <= 25 then
		table.insert(words, if body.water <= 0 then "Dehydrated" else "Thirsty")
	end
	if body.energy <= 25 then
		table.insert(words, if body.energy <= 0 then "Starving" else "Hungry")
	end
	if body.relief > 0 then
		table.insert(words, "Painkiller")
	elseif Body.inPain(body) then
		table.insert(words, "Pain")
	end
	return table.concat(words, "  ·  ")
end

function Figure.show(self: any, body: Body.Body)
	local hurt = false
	for zone, block in (self :: Hidden).blocks do
		local part = body.parts[zone]
		local share = part.hp / Body.MAX[zone]
		block.BackgroundColor3 = colour(share)
		hurt = hurt or part.hp < part.max or part.light or part.heavy or part.broken
	end
	self.wounds.Text = woundLines(body)
	self.needs.Text = needsLine(body)
	if hurt or self.needs.Text ~= "" then
		self.hurtAt = os.clock()
		setVisible(self, true)
	elseif self.visible then
		task.delay(STAYS, function()
			if os.clock() - self.hurtAt >= STAYS then
				setVisible(self, false)
			end
		end)
	end
end

function Figure.hide(self: any)
	self.hurtAt = -math.huge
	setVisible(self, false)
end

return Figure
