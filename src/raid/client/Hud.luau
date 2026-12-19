--!strict
-- Minimal raid HUD. Always on screen, small and at the edges: the compass
-- (top centre), weapon slots (bottom left) and the equipped gun's name and
-- fire mode (bottom right). Everything else appears when asked for (X: time
-- and extracts, T: check magazine) or when it matters (extracting,
-- reloading, hurt). The magazine is never counted on screen: a check shows
-- the same rough text the server gives, and fades.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Items = require(ReplicatedStorage.Shared.Items)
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
}
type InventoryLike = { slots: { [string]: Types.ItemInstance }? }

local Hud = {}

local MARGIN = HudStyle.Margin
local WEAPON_SLOTS: { { key: string, slot: Types.EquipSlot } } = {
	{ key = "1", slot = "primary" },
	{ key = "2", slot = "primary2" },
	{ key = "3", slot = "holster" },
	{ key = "G", slot = "melee" },
}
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

	-- X panel, top right under the stamina line. Text only, no box.
	infoPanel = Theme.make("Frame", {
		Name = "Info",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -MARGIN, 0, MARGIN + 14),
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
		Position = UDim2.new(0, MARGIN, 1, -MARGIN),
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

	-- Equipped gun, bottom right: name, then [check / reload text] [fire mode].
	weaponFrame = Theme.make("Frame", {
		Name = "Weapon",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -MARGIN, 1, -MARGIN),
		Size = UDim2.fromOffset(360, 34),
		BackgroundTransparency = 1,
		Parent = gui,
	}) :: Frame
	weaponName = HudStyle.label("", 11, {
		Name = "Name",
		Size = UDim2.new(1, 0, 0, 14),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextTransparency = HudStyle.Dim,
		Parent = weaponFrame,
	})
	local line = Theme.make("Frame", {
		Name = "Line",
		Position = UDim2.fromOffset(0, 16),
		Size = UDim2.new(1, 0, 0, 18),
		BackgroundTransparency = 1,
		Parent = weaponFrame,
	}) :: Frame
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = line,
	})
	magText = HudStyle.label("", 14, {
		Name = "Check",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		LayoutOrder = 1,
		Parent = line,
	})
	fireModeText = HudStyle.label("", 14, {
		Name = "FireMode",
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = HudStyle.FontBold,
		LayoutOrder = 2,
		Parent = line,
	})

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

-- Inventory view from the server (only the equipment slots are read here).
function Hud.setInventory(view: InventoryLike)
	inventoryView = view
	Hud.refreshSlots()
end

-- Weapon state from the server: which slot is in hand, its name, fire mode.
function Hud.setWeaponState(state: WeaponView)
	equipped = state.equipped
	local shown = state.weaponId or state.meleeId
	local def = if shown then Items.get(shown) else nil
	weaponFrame.Visible = def ~= nil
	weaponName.Text = if def then string.upper(def.name) else ""
	local mode = state.fireMode
	fireModeText.Text = if mode then FIRE_MODE_TEXT[mode] or string.upper(mode) else ""
	Hud.refreshSlots()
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

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%02d:%02d", seconds // 60, seconds % 60)
end

function Hud.setRaidInfo(info: RaidInfo)
	raidInfo = info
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
	Compass.destroy()
end

return Hud
