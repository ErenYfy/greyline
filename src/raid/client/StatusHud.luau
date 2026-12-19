--!strict
-- Body status on the raid HUD. Nothing here is permanent: the small body
-- figure (bottom-left) shows for a few seconds after a change, while any
-- effect is active, or while the inventory is open; status icons appear only
-- while their effect is active; the stamina line only while stamina is not
-- full; the quick slot bar only briefly after a 4-9 press.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local BodyFigure = require(ReplicatedStorage.Client.BodyFigure)
local HealthView = require(ReplicatedStorage.Client.HealthView)
local Items = require(ReplicatedStorage.Shared.Items)
local Theme = require(ReplicatedStorage.Client.Theme)
local Types = require(ReplicatedStorage.Shared.Types)

local player = Players.LocalPlayer

export type MovementState = {
	walkSpeed: number,
	sprintSpeed: number,
	canSprint: boolean,
	stamina: number,
	weight: number,
	weightLimit: number,
	-- Phase 4: server-confirmed stance and lean (-1 left, 0, 1 right).
	stance: Types.Stance?,
	lean: number?,
}

type InventoryLike = {
	slots: { [string]: Types.ItemInstance }?,
	quickSlots: { [string]: string }?,
	containers: { { id: string, grid: Types.GridState } }?,
}

local SHOW_AFTER_CHANGE = 5
local FIGURE_SCALE = 0.34
local QUICK_KEYS = { "4", "5", "6", "7", "8", "9" }

-- Icon order, glyph and colour. Drawn as small framed tags, no image assets.
local ICONS: { { any } } = {
	{ "heavyBleed", "BLD", Color3.fromRGB(210, 40, 36), true },
	{ "lightBleed", "BLD", Color3.fromRGB(170, 70, 60), false },
	{ "fracture", "FRX", Color3.fromRGB(200, 196, 180), false },
	{ "pain", "PAIN", Color3.fromRGB(196, 150, 80), false },
	{ "lowEnergy", "NRG", Color3.fromRGB(176, 150, 92), false },
	{ "lowHydration", "H2O", Color3.fromRGB(96, 140, 170), false },
	{ "overweight", "KG", Color3.fromRGB(160, 150, 130), false },
}

local StatusHud = {}

local figure: BodyFigure.BodyFigure
local figureHolder: Frame
local icons: { [string]: Frame } = {}
local staminaBack: Frame
local staminaFill: Frame
local quickBar: Frame
local quickCells: { [string]: { frame: Frame, name: TextLabel } } = {}
local indicatorLayer: Frame
local fireModeText: TextLabel
local malfunctionText: TextLabel
local fireModeToken = 0

local lastSignature = ""
local showUntil = 0
local hideToken = 0
local inventoryOpen = false
local effectActive = false
local quickToken = 0
local inventoryView: InventoryLike? = nil
local overweight = false

local function refreshFigure()
	local show = inventoryOpen or effectActive or os.clock() < showUntil
	figureHolder.Visible = show
end

function StatusHud.mount(gui: ScreenGui)
	local size = BodyFigure.size(FIGURE_SCALE)
	figureHolder = Theme.make("Frame", {
		Name = "BodyStatus",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24, 1, -24),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}) :: Frame
	figure = BodyFigure.new(figureHolder, FIGURE_SCALE, false)
	for _, part in figure.parts do
		part.BackgroundTransparency = 0.15
	end

	local row = Theme.make("Frame", {
		Name = "StatusIcons",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 24 + size.X + 12, 1, -24),
		Size = UDim2.fromOffset(300, 22),
		BackgroundTransparency = 1,
		Parent = gui,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})
	for order, def in ICONS do
		local key = def[1] :: string
		local color = def[3] :: Color3
		local filled = def[4] :: boolean
		local icon = Theme.make("Frame", {
			Name = key,
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = if filled then color else Theme.Colors.Panel,
			BackgroundTransparency = if filled then 0.05 else 0.2,
			BorderSizePixel = 0,
			LayoutOrder = order,
			Visible = false,
			Parent = row,
		}) :: Frame
		Theme.stroke(icon, color)
		Theme.make(
			"UIPadding",
			{ PaddingLeft = UDim.new(0, 5), PaddingRight = UDim.new(0, 5), Parent = icon }
		)
		Theme.label(def[2] :: string, 11, {
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			FontFace = Theme.FontBold,
			TextColor3 = if filled then Theme.Colors.Text else color,
			Parent = icon,
		})
		icons[key] = icon
	end

	staminaBack = Theme.make("Frame", {
		Name = "Stamina",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -18),
		Size = UDim2.fromOffset(180, 2),
		BackgroundColor3 = Theme.Colors.CellLine,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		Visible = false,
		Parent = gui,
	}) :: Frame
	staminaFill = Theme.make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Text,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		Parent = staminaBack,
	}) :: Frame

	quickBar = Theme.make("Frame", {
		Name = "QuickSlots",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.fromOffset(6 * 70 - 6, 40),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = quickBar,
	})
	for i, key in QUICK_KEYS do
		local cell = Theme.make("Frame", {
			Name = key,
			Size = UDim2.fromOffset(64, 40),
			BackgroundColor3 = Theme.Colors.Panel,
			BackgroundTransparency = 0.25,
			BorderSizePixel = 0,
			LayoutOrder = i,
			Parent = quickBar,
		}) :: Frame
		Theme.stroke(cell, Theme.Colors.CellLine)
		Theme.label(key, 11, {
			Position = UDim2.fromOffset(4, 2),
			Size = UDim2.fromOffset(12, 12),
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.Accent,
			Parent = cell,
		})
		local name = Theme.label("", 11, {
			Position = UDim2.fromOffset(4, 18),
			Size = UDim2.new(1, -8, 0, 16),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = cell,
		})
		quickCells[key] = { frame = cell, name = name }
	end

	indicatorLayer = Theme.make("Frame", {
		Name = "DamageDirection",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = gui,
	}) :: Frame

	fireModeText = Theme.label("", 15, {
		Name = "FireMode",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -32, 1, -56),
		Size = UDim2.fromOffset(200, 20),
		FontFace = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.Colors.Accent,
		TextTransparency = 1,
		Parent = gui,
	})
	malfunctionText = Theme.label("", 16, {
		Name = "Malfunction",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromOffset(320, 22),
		FontFace = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.Bad,
		Visible = false,
		Parent = gui,
	})
end

local FIRE_MODE_TEXT: { [string]: string } = {
	semi = "SEMI",
	auto = "AUTO",
	bolt = "BOLT",
	pump = "PUMP",
}

-- Flash the selected fire mode briefly (bottom right).
function StatusHud.flashFireMode(mode: Types.FireMode)
	fireModeText.Text = FIRE_MODE_TEXT[mode] or string.upper(mode)
	fireModeText.TextTransparency = 0
	fireModeToken += 1
	local token = fireModeToken
	task.delay(1.2, function()
		if token == fireModeToken then
			TweenService:Create(fireModeText, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		end
	end)
end

-- Shown while the equipped weapon has a misfeed or jam.
function StatusHud.setMalfunction(kind: Types.Malfunction?)
	if kind == nil then
		malfunctionText.Visible = false
		return
	end
	malfunctionText.Text = if kind == "jam" then "JAM — press V" else "MISFEED — press V"
	malfunctionText.Visible = true
end

function StatusHud.setHealth(snap: HealthView.Snapshot)
	figure:set(snap)
	local f = HealthView.flags(snap)
	local active: { [string]: boolean } = {
		heavyBleed = f.heavyBleed,
		lightBleed = f.lightBleed and not f.heavyBleed,
		fracture = f.fracture,
		pain = f.pain,
		lowEnergy = f.lowEnergy,
		lowHydration = f.lowHydration,
		overweight = overweight,
	}
	for key, icon in icons do
		icon.Visible = active[key] == true
	end
	effectActive = not snap.dead and (f.lightBleed or f.heavyBleed or f.fracture or f.destroyed or f.pain)

	local signature = HealthView.signature(snap)
	if signature ~= lastSignature then
		lastSignature = signature
		showUntil = os.clock() + SHOW_AFTER_CHANGE
		hideToken += 1
		local token = hideToken
		task.delay(SHOW_AFTER_CHANGE + 0.05, function()
			if token == hideToken then
				refreshFigure()
			end
		end)
	end
	refreshFigure()
end

function StatusHud.setInventoryOpen(open: boolean)
	inventoryOpen = open
	refreshFigure()
end

function StatusHud.setMovement(m: MovementState)
	local full = m.stamina >= 0.999
	staminaBack.Visible = not full
	staminaFill.Size = UDim2.fromScale(math.clamp(m.stamina, 0, 1), 1)
	staminaFill.BackgroundColor3 = if m.stamina < 0.2 then Theme.Colors.Bad else Theme.Colors.Text
	overweight = m.weight > m.weightLimit
	icons.overweight.Visible = overweight
end

function StatusHud.setInventory(view: InventoryLike)
	inventoryView = view
end

local function findItem(uid: string): Types.ItemInstance?
	local view = inventoryView
	if view == nil then
		return nil
	end
	local containers = view.containers
	if containers ~= nil then
		for _, c in containers do
			local entry = c.grid.entries[uid]
			if entry ~= nil then
				return entry.item
			end
		end
	end
	return nil
end

-- Flash the quick slot bar; `pressed` is highlighted.
function StatusHud.showQuickSlots(pressed: string?)
	local view = inventoryView
	local bound = if view then view.quickSlots else nil
	for key, cell in quickCells do
		local uid = if bound then bound[key] else nil
		local item = if uid then findItem(uid) else nil
		local def = if item then Items.get(item.defId) else nil
		cell.name.Text = if def then def.shortName else ""
		cell.name.TextColor3 = if uid ~= nil and item == nil then Theme.Colors.TextDim else Theme.Colors.Text
		cell.frame.BackgroundColor3 = if key == pressed then Theme.Colors.PanelLight else Theme.Colors.Panel
		local stroke = cell.frame:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if key == pressed then Theme.Colors.Accent else Theme.Colors.CellLine
		end
	end
	quickBar.Visible = true
	quickToken += 1
	local token = quickToken
	task.delay(2.2, function()
		if token == quickToken then
			quickBar.Visible = false
		end
	end)
end

-- A short red bar around the screen centre pointing towards where the hit
-- came from. Placed once at hit time and faded out.
function StatusHud.damageFrom(fromPosition: Vector3?)
	if fromPosition == nil then
		return
	end
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if camera == nil or rootPart == nil then
		return
	end
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	local toSource = (fromPosition - rootPart.Position) * Vector3.new(1, 0, 1)
	if look.Magnitude < 1e-3 or toSource.Magnitude < 1e-3 then
		return
	end
	look = look.Unit
	toSource = toSource.Unit
	-- Signed angle from the view direction to the source, clockwise positive on screen.
	local angle = math.atan2(look:Cross(toSource).Y, look:Dot(toSource))
	angle = -angle
	local radius = 150
	local bar = Theme.make("Frame", {
		Name = "Hit",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, math.sin(angle) * radius, 0.5, -math.cos(angle) * radius),
		Size = UDim2.fromOffset(84, 5),
		Rotation = math.deg(angle),
		BackgroundColor3 = Color3.fromRGB(190, 40, 34),
		BackgroundTransparency = 0.15,
		BorderSizePixel = 0,
		Parent = indicatorLayer,
	}) :: Frame
	Theme.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = bar,
	})
	local tween = TweenService:Create(
		bar,
		TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ BackgroundTransparency = 1 }
	)
	tween.Completed:Connect(function()
		bar:Destroy()
	end)
	tween:Play()
end

function StatusHud.clear()
	figureHolder.Visible = false
	quickBar.Visible = false
	staminaBack.Visible = false
	for _, icon in icons do
		icon.Visible = false
	end
	effectActive = false
	inventoryOpen = false
	malfunctionText.Visible = false
	fireModeText.TextTransparency = 1
end

return StatusHud
