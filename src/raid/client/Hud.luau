--!strict
-- Minimal raid HUD. Always on screen, small and at the edges: the compass
-- (top centre), weapon slots (bottom left), a keybind hint strip (bottom
-- edge, Config.Hud.KeyHints) and, bottom right, the equipped gun's name and
-- fire mode, a boxed raid clock, one pip per magazine carried for the gun
-- with a big round count, and thin health and stamina bars. Everything else
-- appears when asked for (X: extracts, T: check magazine) or when it matters
-- (extracting, reloading, hurt).
--
-- Magazines are never counted exactly unless Config.Hud.ExactAmmo is on: the
-- pips show each magazine's rough band and the count reads "~N", an estimate
-- set by the last mag check or reload and taken down by shots fired
-- (HudAmmo). A check also shows the same rough text the server gives.
--
-- TODO(kill popup): a small "ELIMINATED" / "HEADSHOT" line near the centre
-- (no money) once a kill event reaches the client. The server sends none yet
-- (Remotes.toClient has no kill or hit-confirm event); add one there first.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local HudAmmo = require(ReplicatedStorage.Shared.HudAmmo)
local Items = require(ReplicatedStorage.Shared.Items)
local Magazine = require(ReplicatedStorage.Shared.Magazine)
local Theme = require(ReplicatedStorage.Client.Theme)
local Types = require(ReplicatedStorage.Shared.Types)
local Compass = require(script.Parent.Compass)
local HudStyle = require(script.Parent.HudStyle)

local player = Players.LocalPlayer

export type ExtractInfo = { name: string, open: boolean, rule: string, position: Vector3 }
export type RaidInfo = { endsAt: number, extracts: { ExtractInfo }, extractSeconds: number }

-- The parts of the server's weapon state the HUD reads.
export type WeaponView = {
	equipped: string?,
	weaponId: string?,
	meleeId: string?,
	fireMode: Types.FireMode?,
	magDefId: string?,
	magCount: number?,
	magCapacity: number?,
	reloading: boolean?,
}
type InventoryLike = {
	slots: { [string]: Types.ItemInstance }?,
	containers: { { id: string, grid: Types.GridState } }?,
}

local Hud = {}

local MARGIN = HudStyle.Margin
local WEAPON_SLOTS: { { key: string, slot: Types.EquipSlot } } = {
	{ key = "1", slot = "primary" },
	{ key = "2", slot = "primary2" },
	{ key = "3", slot = "holster" },
	{ key = "G", slot = "melee" },
}
-- Containers a magazine is grabbed from in a fight (not the backpack).
local MAG_CONTAINERS = { rig = true, pockets = true }
-- Real binds (see the header of main.client, WeaponController, StanceController).
local KEY_HINTS: { { string } } = {
	{ "TAB", "INVENTORY" },
	{ "R", "RELOAD" },
	{ "T", "MAG CHECK" },
	{ "L", "INSPECT" },
	{ "B", "FIRE MODE" },
	{ "G", "MELEE" },
	{ "4-9", "QUICK SLOTS" },
	{ "X", "EXTRACTS" },
}
local PIP_SIZE = Vector2.new(6, 20)
local BAR_WIDTH = 168
local FIRE_MODE_TEXT: { [string]: string } = {
	semi = "SEMI",
	auto = "AUTO",
	bolt = "BOLT",
	pump = "PUMP",
}

local gui: ScreenGui
local infoPanel: Frame
local infoText: TextLabel
local slotsFrame: Frame
local slotLabels: { [string]: TextLabel } = {}
local weaponFrame: Frame
local weaponName: TextLabel
local weaponLine: Frame
local clockBox: Frame
local clockText: TextLabel
local ammoRow: Frame
local pipHolder: Frame
local pipFrames: { { frame: Frame, fill: Frame, stroke: UIStroke } } = {}
local overflowText: TextLabel
local countText: TextLabel
local healthFill: Frame
local staminaFill: Frame
local hintStrip: Frame
local clockConnection: RBXScriptConnection? = nil
local lastClockUpdate = 0
local weaponState: WeaponView? = nil
local tracker = HudAmmo.newTracker()
local wasReloading = false
local magText: TextLabel
local fireModeText: TextLabel
local extractBar: Frame
local extractFill: Frame
local extractLabel: TextLabel
local vignette: Frame
local resultFrame: Frame
local raidInfo: RaidInfo? = nil
local hideToken = 0
local fireModeToken = 0
local magTween: Tween? = nil
local equipped: string? = nil
local inventoryView: InventoryLike? = nil

local RULE_TEXT: { [string]: string } = {
	always = "open",
	random = "open this raid",
	key = "needs key (later phase)",
	payment = "needs payment (later phase)",
	radio = "needs field radio (later phase)",
}

function Hud.mount(): ScreenGui
	gui = Theme.make("ScreenGui", {
		Name = "RaidHud",
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	}) :: ScreenGui

	vignette = Theme.make("Frame", {
		Name = "Hurt",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(90, 0, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = gui,
	}) :: Frame
	Theme.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = vignette,
	})

	Compass.mount(gui)

	-- X panel, top right. Text only, no box.
	infoPanel = Theme.make("Frame", {
		Name = "Info",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -MARGIN, 0, MARGIN),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	}) :: Frame
	infoText = HudStyle.label("", 13, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Right,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextTransparency = HudStyle.Active,
		TextStrokeTransparency = 0.7,
		Parent = infoPanel,
	})

	-- Weapon slots, bottom left: "1  SENTRY", the equipped one brighter.
	slotsFrame = Theme.make("Frame", {
		Name = "WeaponSlots",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, MARGIN, 1, -HudStyle.bottomInset()),
		Size = UDim2.fromOffset(200, #WEAPON_SLOTS * 16),
		BackgroundTransparency = 1,
		Parent = gui,
	}) :: Frame
	Theme.make("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Parent = slotsFrame,
	})
	for i, entry in WEAPON_SLOTS do
		slotLabels[entry.slot] = HudStyle.label("", 13, {
			Name = entry.slot,
			Size = UDim2.new(1, 0, 0, 16),
			LayoutOrder = i,
			RichText = true,
			Parent = slotsFrame,
		})
	end

	-- Bottom right, top to bottom: gun name, [check / reload text] [fire
	-- mode], clock box, [pips | count], health bar, stamina bar.
	weaponFrame = Theme.make("Frame", {
		Name = "Weapon",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -MARGIN, 1, -HudStyle.bottomInset()),
		Size = UDim2.fromOffset(360, 150),
		BackgroundTransparency = 1,
		Parent = gui,
	}) :: Frame
	Theme.make("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = weaponFrame,
	})
	weaponName = HudStyle.label("", 11, {
		Name = "Name",
		Size = UDim2.new(1, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextTransparency = HudStyle.Dim,
		LayoutOrder = 1,
		Parent = weaponFrame,
	})
	weaponLine = Theme.make("Frame", {
		Name = "Line",
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = weaponFrame,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = weaponLine,
	})
	magText = HudStyle.label("", 14, {
		Name = "Check",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		LayoutOrder = 1,
		Parent = weaponLine,
	})
	fireModeText = HudStyle.label("", 14, {
		Name = "FireMode",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = HudStyle.FontBold,
		LayoutOrder = 2,
		Parent = weaponLine,
	})

	-- Raid clock: time left, in a thin box.
	clockBox = Theme.make("Frame", {
		Name = "Clock",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = HudStyle.Back,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		LayoutOrder = 3,
		Visible = false,
		Parent = weaponFrame,
	}) :: Frame
	Theme.make("UIStroke", { Color = HudStyle.White, Transparency = 0.55, Parent = clockBox })
	Theme.make(
		"UIPadding",
		{ PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = clockBox }
	)
	clockText = HudStyle.label("", 12, {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTransparency = HudStyle.Active,
		Parent = clockBox,
	})

	-- Pips, a thin divider, then the big count.
	ammoRow = Theme.make("Frame", {
		Name = "Ammo",
		Size = UDim2.new(1, 0, 0, 30),
		BackgroundTransparency = 1,
		LayoutOrder = 4,
		Visible = false,
		Parent = weaponFrame,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = ammoRow,
	})
	overflowText = HudStyle.label("", 11, {
		Name = "More",
		Size = UDim2.fromOffset(0, 14),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTransparency = HudStyle.Dim,
		LayoutOrder = 1,
		Visible = false,
		Parent = ammoRow,
	})
	pipHolder = Theme.make("Frame", {
		Name = "Pips",
		Size = UDim2.fromOffset(0, PIP_SIZE.Y),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = ammoRow,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = pipHolder,
	})
	for i = 1, HudAmmo.MAX_PIPS do
		local frame = Theme.make("Frame", {
			Name = `Pip{i}`,
			Size = UDim2.fromOffset(PIP_SIZE.X, PIP_SIZE.Y),
			BackgroundColor3 = HudStyle.Back,
			BackgroundTransparency = 0.45,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			LayoutOrder = i,
			Visible = false,
			Parent = pipHolder,
		}) :: Frame
		Theme.corner(frame, 3)
		local stroke =
			Theme.make("UIStroke", { Color = HudStyle.White, Transparency = 0.55, Parent = frame }) :: UIStroke
		local fill = HudStyle.rect({
			Name = "Fill",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0),
			Parent = frame,
		})
		Theme.corner(fill, 3)
		pipFrames[i] = { frame = frame, fill = fill, stroke = stroke }
	end
	HudStyle.rect({
		Name = "Divider",
		Size = UDim2.fromOffset(1, 18),
		BackgroundTransparency = 0.6,
		LayoutOrder = 3,
		Parent = ammoRow,
	})
	countText = HudStyle.label("", 24, {
		Name = "Count",
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = HudStyle.FontBold,
		TextTransparency = HudStyle.Active,
		LayoutOrder = 4,
		Parent = ammoRow,
	})

	-- Thin vitals bars: total health (green), stamina (blue).
	local function bar(name: string, order: number, color: Color3): Frame
		local back = HudStyle.rect({
			Name = name,
			Size = UDim2.fromOffset(BAR_WIDTH, 3),
			BackgroundColor3 = HudStyle.Back,
			BackgroundTransparency = 0.5,
			LayoutOrder = order,
			Parent = weaponFrame,
		})
		return HudStyle.rect({
			Name = "Fill",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
			BackgroundTransparency = 0.15,
			Parent = back,
		})
	end
	healthFill = bar("Health", 5, HudStyle.Health)
	staminaFill = bar("Stamina", 6, HudStyle.Stamina)

	-- Keybind hints along the bottom edge: [KEY] LABEL in small caps.
	hintStrip = Theme.make("Frame", {
		Name = "KeyHints",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -MARGIN),
		Size = UDim2.new(1, -2 * MARGIN, 0, HudStyle.HintHeight),
		BackgroundTransparency = 1,
		Visible = Config.Hud.KeyHints,
		Parent = gui,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 16),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = hintStrip,
	})
	for i, hint in KEY_HINTS do
		local item = Theme.make("Frame", {
			Name = hint[2],
			Size = UDim2.fromOffset(0, HudStyle.HintHeight),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			LayoutOrder = i,
			Parent = hintStrip,
		}) :: Frame
		Theme.make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 5),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = item,
		})
		local box = Theme.make("Frame", {
			Name = "Key",
			Size = UDim2.fromOffset(0, 14),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = HudStyle.Back,
			BackgroundTransparency = 0.5,
			BorderSizePixel = 0,
			LayoutOrder = 1,
			Parent = item,
		}) :: Frame
		Theme.make("UIStroke", { Color = HudStyle.White, Transparency = 0.6, Parent = box })
		Theme.make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = box })
		Theme.make("UISizeConstraint", { MinSize = Vector2.new(14, 14), Parent = box })
		HudStyle.label(hint[1], 9, {
			Size = UDim2.fromOffset(0, 14),
			AutomaticSize = Enum.AutomaticSize.X,
			FontFace = HudStyle.FontBold,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = box,
		})
		HudStyle.label(hint[2], 10, {
			Size = UDim2.fromOffset(0, 14),
			AutomaticSize = Enum.AutomaticSize.X,
			TextTransparency = HudStyle.Dim,
			LayoutOrder = 2,
			Parent = item,
		})
	end

	extractBar = HudStyle.rect({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.62),
		Size = UDim2.fromOffset(240, 2),
		BackgroundTransparency = 0.7,
		Visible = false,
		Parent = gui,
	})
	extractFill = HudStyle.rect({
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = HudStyle.Active,
		Parent = extractBar,
	})
	extractLabel = HudStyle.label("", 13, {
		Position = UDim2.fromOffset(0, -20),
		Size = UDim2.new(1, 0, 0, 16),
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = extractBar,
	})

	resultFrame = Theme.make("Frame", {
		Name = "Result",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Background,
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 30,
		Parent = gui,
	}) :: Frame
	Hud.refreshSlots()
	Hud.refreshAmmo()
	clockConnection = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastClockUpdate >= 0.25 then
			lastClockUpdate = now
			Hud.refreshClock()
		end
	end)
	-- Every HUD block grows around its own anchor (edge-anchored, so it
	-- stays in its corner). The hurt vignette is full-screen and left alone.
	local function scale(child: Instance)
		-- Full-screen layers (sight pictures, screen effects) stay unscaled:
		-- a UIScale grows them from the top-left corner, which pushed the
		-- red-dot/holo reticle off the screen centre.
		if
			child:IsA("GuiObject")
			and child ~= vignette
			and child.Size ~= UDim2.fromScale(1, 1)
			and not child:FindFirstChildOfClass("UIScale")
		then
			Theme.make("UIScale", { Scale = Config.Hud.Scale, Parent = child })
		end
	end
	for _, child in gui:GetChildren() do
		scale(child)
	end
	-- Blocks other modules add later (StatusHud) scale the same way.
	gui.ChildAdded:Connect(scale)
	return gui
end

local function shortNameOf(defId: string?): string?
	local def = if defId then Items.get(defId) else nil
	return if def then string.upper(def.shortName) else nil
end

function Hud.refreshSlots()
	local view = inventoryView
	local slots = if view then view.slots else nil
	for _, entry in WEAPON_SLOTS do
		local label = slotLabels[entry.slot]
		local item = if slots then slots[entry.slot] else nil
		local name = shortNameOf(if item then item.defId else nil)
		local active = equipped == entry.slot and name ~= nil
		label.Text = `<b>{entry.key}</b>   {name or "-"}`
		label.FontFace = if active then HudStyle.FontBold else HudStyle.Font
		label.TextTransparency = if active then HudStyle.Active else HudStyle.Dim
	end
end

-- Readings for every magazine that fits the gun in hand: the one in it, then
-- those in the rig and pockets.
local function magReadings(state: WeaponView): { HudAmmo.MagReading }
	local exact = Config.Hud.ExactAmmo
	local readings: { HudAmmo.MagReading } = {}
	local capacity = state.magCapacity or 0
	if state.magDefId ~= nil then
		local count = if exact then state.magCount else tracker.estimate
		table.insert(readings, { capacity = capacity, count = count or 0, known = exact, inGun = true })
	end
	local weaponId = state.weaponId
	local view = inventoryView
	local containers = if view then view.containers else nil
	if weaponId == nil or containers == nil then
		return readings
	end
	for _, c in containers do
		if MAG_CONTAINERS[c.id] then
			for _, entry in c.grid.entries do
				local item = entry.item
				if Magazine.compatible(weaponId, item.defId) then
					table.insert(readings, {
						capacity = Magazine.capacity(item),
						count = Magazine.count(item),
						known = exact,
						inGun = false,
					})
				end
			end
		end
	end
	return readings
end

-- Pips and count, bottom right. Hidden without a gun in hand.
function Hud.refreshAmmo()
	local state = weaponState
	if state == nil or state.weaponId == nil then
		ammoRow.Visible = false
		return
	end
	ammoRow.Visible = true
	local row = HudAmmo.pips(magReadings(state))
	for i, pip in pipFrames do
		local p = row.pips[i]
		pip.frame.Visible = p ~= nil
		if p ~= nil then
			local color = if p.current then HudStyle.Accent else HudStyle.White
			pip.fill.Size = UDim2.fromScale(1, p.fill)
			pip.fill.BackgroundColor3 = color
			pip.fill.BackgroundTransparency = if p.current then 0.05 else 0.25
			pip.stroke.Color = color
			pip.stroke.Transparency = if p.current then 0.2 else 0.55
		end
	end
	overflowText.Visible = row.overflow > 0
	overflowText.Text = `+{row.overflow}`
	local exact = Config.Hud.ExactAmmo
	local count = if state.magDefId == nil then nil elseif exact then state.magCount else tracker.estimate
	countText.Text = HudAmmo.countText(count, not exact)
end

-- Inventory view from the server: equipment slots and carried magazines.
function Hud.setInventory(view: InventoryLike)
	inventoryView = view
	Hud.refreshSlots()
	Hud.refreshAmmo()
end

-- A mag check (T) answered with the magazine's rough band.
function Hud.setMagChecked(approx: string)
	if HudAmmo.APPROX_FRACTION[approx :: Magazine.Approx] == nil then
		return
	end
	tracker = HudAmmo.checked(tracker, approx :: Magazine.Approx)
	Hud.refreshAmmo()
end

-- Total health fraction (0..1) for the green bar.
function Hud.setHealth(fraction: number)
	local f = math.clamp(fraction, 0, 1)
	healthFill.Size = UDim2.fromScale(f, 1)
	healthFill.BackgroundColor3 = if f < 0.3 then HudStyle.Alert else HudStyle.Health
end

-- Stamina (0..1) for the blue bar.
function Hud.setStamina(stamina: number)
	local f = math.clamp(stamina, 0, 1)
	staminaFill.Size = UDim2.fromScale(f, 1)
	staminaFill.BackgroundColor3 = if f < 0.2 then HudStyle.Alert else HudStyle.Stamina
end

-- Weapon state from the server: which slot is in hand, its name, fire mode.
function Hud.setWeaponState(state: WeaponView)
	equipped = state.equipped
	local reloading = state.reloading == true
	tracker = HudAmmo.observe(
		tracker,
		state.magDefId,
		state.magCount,
		state.magCapacity or 0,
		wasReloading and not reloading
	)
	wasReloading = reloading
	weaponState = state
	local shown = state.weaponId or state.meleeId
	local def = if shown then Items.get(shown) else nil
	weaponName.Visible = def ~= nil
	weaponLine.Visible = def ~= nil
	weaponName.Text = if def then string.upper(def.name) else ""
	local mode = state.fireMode
	fireModeText.Text = if mode then FIRE_MODE_TEXT[mode] or string.upper(mode) else ""
	Hud.refreshSlots()
	Hud.refreshAmmo()
end

-- New fire mode picked (B): shown in amber for a moment, then back to white.
function Hud.flashFireMode(mode: Types.FireMode)
	fireModeText.Text = FIRE_MODE_TEXT[mode] or string.upper(mode)
	fireModeText.TextColor3 = HudStyle.North
	fireModeText.TextTransparency = HudStyle.Active
	fireModeToken += 1
	local token = fireModeToken
	task.delay(1.2, function()
		if token == fireModeToken then
			fireModeText.TextColor3 = HudStyle.White
			fireModeText.TextTransparency = HudStyle.Normal
		end
	end)
end

local formatTime = HudAmmo.clockText

-- Raid time left in the clock box; amber under five minutes, red under one.
function Hud.refreshClock()
	local info = raidInfo
	clockBox.Visible = info ~= nil
	if info == nil then
		return
	end
	local left = info.endsAt - Workspace:GetServerTimeNow()
	clockText.Text = formatTime(left)
	clockText.TextColor3 = if left < 60
		then HudStyle.Alert
		elseif left < 300 then HudStyle.North
		else HudStyle.White
end

function Hud.setRaidInfo(info: RaidInfo)
	raidInfo = info
	Hud.refreshClock()
end

-- X: time left and extract list, shown for a few seconds.
function Hud.showInfo()
	local info = raidInfo
	if info == nil then
		return
	end
	local lines = { `<b>TIME LEFT  {formatTime(info.endsAt - Workspace:GetServerTimeNow())}</b>`, "" }
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	for _, e in info.extracts do
		local distance = if root then ` · {math.floor((root.Position - e.position).Magnitude)} m` else ""
		local color = if e.open then "#8fbf8f" else "#b4b2aa"
		local status = if e.open
			then RULE_TEXT[e.rule] or "open"
			else (if e.rule == "random" then "closed this raid" else RULE_TEXT[e.rule] or "closed")
		table.insert(
			lines,
			`<font color="{color}">{string.upper(e.name)}</font>  <font color="#b4b2aa">{status}{if e.open
				then distance
				else ""}</font>`
		)
	end
	infoText.Text = table.concat(lines, "\n")
	infoPanel.Visible = true
	hideToken += 1
	local token = hideToken
	task.delay(6, function()
		if hideToken == token then
			infoPanel.Visible = false
		end
	end)
end

-- Short weapon line bottom-right, left of the fire mode (reloading, weapon
-- check). Holds for a moment, then fades out.
function Hud.showWeaponText(text: string)
	if magTween ~= nil then
		magTween:Cancel()
	end
	magText.Text = text
	magText.TextTransparency = HudStyle.Active
	magText.TextStrokeTransparency = 0.85
	local tween = TweenService:Create(
		magText,
		TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2.4),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	)
	magTween = tween
	tween:Play()
end

function Hud.setExtract(name: string?, fraction: number?)
	if name == nil or fraction == nil then
		extractBar.Visible = false
		return
	end
	extractBar.Visible = true
	extractLabel.Text = `EXTRACTING · {string.upper(name)}`
	extractFill.Size = UDim2.fromScale(fraction, 1)
end

function Hud.hurt(healthFraction: number)
	vignette.BackgroundTransparency = 0.35 + 0.65 * healthFraction
	TweenService:Create(
		vignette,
		TweenInfo.new(1.2),
		{ BackgroundTransparency = math.max(0.75, 0.45 + 0.55 * healthFraction) }
	):Play()
end

function Hud.showResult(result: string, detail: string?, onReturn: () -> ())
	for _, c in resultFrame:GetChildren() do
		c:Destroy()
	end
	local title = if result == "extracted"
		then "EXTRACTED"
		elseif result == "killed" then "KILLED IN ACTION"
		else "MISSING IN ACTION"
	local sub = if result == "extracted"
		then `You made it out at {detail or "the extract"}. Everything you carried is yours.`
		elseif result == "killed" then "Everything you carried is lost. Your secure container is safe."
		else "Time ran out. Everything you carried is lost. Your secure container is safe."
	Theme.label(title, 44, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(800, 56),
		FontFace = Theme.FontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = if result == "extracted" then Theme.Colors.Good else Theme.Colors.Bad,
		ZIndex = 31,
		Parent = resultFrame,
	})
	Theme.label(sub, 16, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(800, 24),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.TextDim,
		ZIndex = 31,
		Parent = resultFrame,
	})
	local button = Theme.make("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.58),
		Size = UDim2.fromOffset(240, 46),
		BackgroundColor3 = Theme.Colors.Accent,
		Text = "RETURN TO HIDEOUT",
		TextSize = 16,
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Background,
		Modal = true,
		ZIndex = 31,
		Parent = resultFrame,
	}) :: TextButton
	button.Activated:Connect(function()
		onReturn()
	end)
	resultFrame.Visible = true
	extractBar.Visible = false
	infoPanel.Visible = false
	slotsFrame.Visible = false
	weaponFrame.Visible = false
	hintStrip.Visible = false
	if clockConnection ~= nil then
		clockConnection:Disconnect()
		clockConnection = nil
	end
	Compass.destroy()
end

return Hud
