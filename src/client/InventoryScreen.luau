--!strict
-- Grid inventory screen used in the hideout (gear + stash) and in raids
-- (health + gear + searched container). It only draws and sends requests;
-- the server decides and pushes back the new state.
--
-- Drag an item to move it, press R while dragging to rotate, double-click to
-- quick-move it to the other side (a weapon opens the gunsmith instead).
-- Right-click an item for Use / Unload / Modify / Bind / Inspect. Drag ammo onto a magazine to load it, drag a medical item
-- onto a body part to apply it. Hover an item and press 4-9 to bind it to a
-- quick slot.
--
-- Searched crates and bodies arrive with hidden placeholders (footprint only)
-- for items not found yet; they draw as dark "?" tiles that can't be dragged,
-- and the panel shows "Searching… n/m" while the server reveals them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ArmorSlots = require(ReplicatedStorage.Shared.ArmorSlots)
local EquipSlots = require(ReplicatedStorage.Shared.EquipSlots)
local GearMods = require(ReplicatedStorage.Shared.GearMods)
local Grid = require(ReplicatedStorage.Shared.Grid)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local BodyFigure = require(script.Parent.BodyFigure)
local HealthView = require(script.Parent.HealthView)
local ItemInfo = require(script.Parent.ItemInfo)
local ModPanel = require(script.Parent.ModPanel)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)

local Keys = require(ReplicatedStorage.Shared.Keys)

local CELL = 46
local DOUBLE_CLICK = 0.3
local TOP = 100 -- columns start below the header row (clear of Roblox's top bar)
local HEALTH_WIDTH = 220
local SLOT_W, SLOT_H = 112, 64

type GridState = Types.GridState
type ItemInstance = Types.ItemInstance

-- An item in a searched container that the player hasn't found yet.
export type HiddenView = { hidden: boolean, x: number, y: number, w: number, h: number }
export type ContainerView = { id: string, title: string, grid: GridState, hidden: { HiddenView }? }
export type InventoryView = {
	marks: number,
	level: number,
	slots: { [string]: ItemInstance },
	quickSlots: { [string]: string }?,
	-- Open quick keys (GearMods.quickSlotCount: all of them).
	quickSlotCount: number?,
	containers: { ContainerView },
}
export type MovementView = {
	walkSpeed: number,
	sprintSpeed: number,
	canSprint: boolean,
	stamina: number,
	weight: number,
	weightLimit: number,
}

type DropTarget = { id: string, frame: GuiObject, isGrid: boolean }
type TileRef = { item: ItemInstance, fromId: string, frame: GuiObject }

type Drag = {
	item: ItemInstance,
	fromId: string,
	rotated: boolean,
	ghost: Frame,
	grab: Vector2, -- mouse offset from the item's top-left, in pixels
}

type MenuEntry = { text: string, run: () -> () }

export type InventoryScreen = {
	root: Frame,
	setInventory: (self: InventoryScreen, view: InventoryView) -> (),
	setSide: (self: InventoryScreen, view: ContainerView?) -> (),
	setHealth: (self: InventoryScreen, snap: HealthView.Snapshot?) -> (),
	setMovement: (self: InventoryScreen, movement: MovementView?) -> (),
	setVisible: (self: InventoryScreen, visible: boolean) -> (),
	-- Search progress for the open world container ("world:<id>").
	setSearch: (self: InventoryScreen, containerId: string, revealed: number, total: number) -> (),
	isVisible: (self: InventoryScreen) -> boolean,
}

-- Equipment cards, SLOT_COLS to a row (3 fits the gear column at 1366 px
-- with the health column open):
--   HELMET      HEADSET      EYEWEAR      head
--   FACE COVER  BODY ARMOR   ARMBAND      face under the helmet; armband by the armor
--   CHEST RIG   BACKPACK     MELEE        load-bearing; melee sits over the holster
--   BELT                                  pouches on the hips (GearMods)
--   PRIMARY     PRIMARY 2    HOLSTER      weapons
local SLOTS: { { string } } = {
	{ "helmet", "HELMET" },
	{ "headset", "HEADSET" },
	{ "eyewear", "EYEWEAR" },
	{ "faceCover", "FACE COVER" },
	{ "armor", "BODY ARMOR" },
	{ "armband", "ARMBAND" },
	{ "rig", "CHEST RIG" },
	{ "backpack", "BACKPACK" },
	{ "melee", "MELEE" },
	{ "belt", "BELT" },
	{ "primary", "PRIMARY" },
	{ "primary2", "PRIMARY 2" },
	{ "holster", "HOLSTER" },
}
local SLOT_COLS = 3
-- Card cell: title (16) + slot box + durability line, and the gap between cards.
local SLOT_CELL_H = SLOT_H + 32
local SLOT_GAP = 8

local QUICK_KEYS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.Four] = "4",
	[Enum.KeyCode.Five] = "5",
	[Enum.KeyCode.Six] = "6",
	[Enum.KeyCode.Seven] = "7",
	[Enum.KeyCode.Eight] = "8",
	[Enum.KeyCode.Nine] = "9",
}

local InventoryScreen = {}

InventoryScreen.QUICK_KEYS = QUICK_KEYS

local function sizeOf(item: ItemInstance, rotated: boolean): (number, number)
	local def = Items.get(item.defId)
	if def == nil then
		return 1, 1
	end
	if rotated then
		return def.height, def.width
	end
	return def.width, def.height
end

-- Send a request without blocking input; show the server's refusal if any.
local function request(name: string, ...: any)
	local args = table.pack(...)
	task.spawn(function()
		local ok, message = Net.request(name, table.unpack(args, 1, args.n))
		if ok ~= true and type(message) == "string" then
			Toast.show(message, 4)
		end
	end)
end

local function bar(parent: Instance, y: number, fraction: number, color: Color3, z: number)
	local back = Theme.make("Frame", {
		Name = "Bar",
		Position = UDim2.new(0, 3, 1, y),
		Size = UDim2.new(1, -6, 0, 3),
		BackgroundColor3 = Theme.Colors.Background,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = parent,
	})
	Theme.make("Frame", {
		Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = z,
		Parent = back,
	})
end

local function tile(item: ItemInstance, px: number, py: number, quickKey: string?): TextButton
	local def = Items.get(item.defId)
	local color = if def
		then Theme.Category[def.category] or Theme.Colors.PanelLight
		else Theme.Colors.PanelLight
	local button = Theme.make("TextButton", {
		Name = item.uid,
		Size = UDim2.fromOffset(px, py),
		BackgroundColor3 = color,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 3,
	}) :: TextButton
	Theme.stroke(button, Theme.Colors.CellLine)
	Theme.label(if def then def.shortName else item.defId, 12, {
		Size = UDim2.new(1, -6, 0, 14),
		Position = UDim2.fromOffset(4, 2),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = 4,
		Parent = button,
	})
	local corner: string? = nil
	if item.stack > 1 then
		corner = tostring(item.stack)
	else
		local left, max = ItemInfo.resource(item)
		if left ~= nil and max ~= nil and max > 1 then
			corner = tostring(math.floor(left))
		elseif def ~= nil and def.keyUses ~= nil then
			corner = `{Keys.usesLeft(item) or def.keyUses}/{def.keyUses}`
		end
	end
	if corner ~= nil then
		Theme.label(corner, 12, {
			Size = UDim2.new(1, -6, 0, 14),
			Position = UDim2.new(0, 4, 1, -17),
			TextXAlignment = Enum.TextXAlignment.Right,
			FontFace = Theme.Mono,
			ZIndex = 4,
			Parent = button,
		})
	end
	if quickKey ~= nil then
		local badge = Theme.label(quickKey, 11, {
			Position = UDim2.new(0, 3, 1, -17),
			Size = UDim2.fromOffset(13, 13),
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.Colors.Accent,
			TextColor3 = Theme.Colors.Background,
			FontFace = Theme.FontBold,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 5,
			Parent = button,
		})
		badge.Name = "QuickKey"
	elseif item.foundInRaid then
		Theme.make("Frame", {
			Size = UDim2.fromOffset(6, 6),
			Position = UDim2.new(0, 4, 1, -10),
			BackgroundColor3 = Theme.Colors.Accent,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = button,
		})
	end
	local durLeft, durMax = ItemInfo.durability(item)
	if durLeft ~= nil and durMax ~= nil and durMax > 0 then
		bar(button, -5, durLeft / durMax, Theme.Colors.Text, 4)
	end
	if def then
		button:SetAttribute("Tooltip", def.name)
	end
	return button
end

-- A not-yet-found item: a dark tile with a faint "?" (animated by the screen).
local function hiddenTile(px: number, py: number): (Frame, TextLabel)
	local frame = Theme.make("Frame", {
		Name = "Hidden",
		Size = UDim2.fromOffset(px, py),
		BackgroundColor3 = Theme.Colors.Background,
		BorderSizePixel = 0,
		ZIndex = 3,
	}) :: Frame
	Theme.stroke(frame, Theme.Colors.CellLine)
	local mark = Theme.label("?", math.clamp(math.min(px, py) * 0.5, 14, 26), {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.TextDim,
		FontFace = Theme.FontBold,
		ZIndex = 4,
		Parent = frame,
	})
	return frame, mark
end

local function panel(parent: Instance, title: string, order: number): Frame
	local frame = Theme.make("Frame", {
		Name = title,
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.XY,
		LayoutOrder = order,
		Parent = parent,
	}) :: Frame
	Theme.make(
		"UIListLayout",
		{ Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame }
	)
	Theme.label(title, 13, {
		Size = UDim2.fromOffset(200, 16),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.TextDim,
		LayoutOrder = 0,
		Parent = frame,
	})
	return frame
end

local function statBar(parent: Instance, name: string, order: number): (TextLabel, Frame)
	local row = Theme.make("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	local text = Theme.label(string.upper(name), 11, {
		Size = UDim2.new(1, 0, 0, 14),
		TextColor3 = Theme.Colors.TextDim,
		FontFace = Theme.Mono,
		Parent = row,
	})
	local back = Theme.make("Frame", {
		Position = UDim2.fromOffset(0, 17),
		Size = UDim2.new(1, 0, 0, 4),
		BackgroundColor3 = Theme.Colors.Cell,
		BorderSizePixel = 0,
		Parent = row,
	})
	local fill = Theme.make("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		Parent = back,
	}) :: Frame
	return text, fill
end

export type Options = {
	-- Traders are open here (the hideout): the gunsmith shows trader parts and a cart.
	trading: boolean?,
}

function InventoryScreen.new(parent: Instance, sideTitle: string, options: Options?): InventoryScreen
	local root = Theme.make("Frame", {
		Name = "Inventory",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Background,
		BackgroundTransparency = 0.08,
		Visible = false,
		Parent = parent,
	}) :: Frame
	-- A visible modal button frees the mouse while in first person.
	Theme.make("TextButton", {
		Name = "MouseUnlock",
		Modal = true,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		Parent = root,
	})

	local function column(name: string): ScrollingFrame
		local col = Theme.make("ScrollingFrame", {
			Name = name,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.Colors.CellLine,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			Parent = root,
		}) :: ScrollingFrame
		Theme.make(
			"UIListLayout",
			{ Padding = UDim.new(0, 14), SortOrder = Enum.SortOrder.LayoutOrder, Parent = col }
		)
		return col
	end
	local left = column("Gear")
	local right = column("Side")
	right.Position = UDim2.new(0.5, 16, 0, TOP)
	right.Size = UDim2.new(0.5, -40, 1, -TOP - 90)

	-- Header sits on the right half so the left side stays clear of Roblox's
	-- top-left buttons.
	local header = Theme.label("", 14, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 66),
		Size = UDim2.new(0.5, -24, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.Colors.TextDim,
		FontFace = Theme.Mono,
		Parent = root,
	})
	local hint = Theme.label(
		"Drag to move  ·  R rotate  ·  Double-click quick-move (weapon: modify)  ·  Right-click actions  ·  Hover + 4-9 bind  ·  Drag ammo onto a mag to load, a mod onto a weapon to fit it",
		12,
		{
			Position = UDim2.new(0, 24, 1, -32),
			Size = UDim2.new(1, -300, 0, 16),
			TextColor3 = Theme.Colors.TextDim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = root,
		}
	)
	hint.TextTransparency = 0.3
	local tooltip = Theme.label("", 13, {
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0,
		BackgroundColor3 = Theme.Colors.PanelLight,
		Visible = false,
		ZIndex = 20,
		Parent = root,
	})
	Theme.make("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = tooltip })

	-- Health column --------------------------------------------------------
	local healthCol = Theme.make("Frame", {
		Name = "Health",
		Position = UDim2.fromOffset(24, TOP),
		Size = UDim2.new(0, HEALTH_WIDTH, 1, -TOP - 60),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = root,
	}) :: Frame
	Theme.make("UIListLayout", {
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = healthCol,
	})
	local healthTitle = Theme.label("HEALTH", 13, {
		Size = UDim2.new(1, 0, 0, 16),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.TextDim,
		LayoutOrder = 1,
		Parent = healthCol,
	})
	healthTitle.RichText = true
	local figure = BodyFigure.new(healthCol, 1, true)
	figure.root.LayoutOrder = 2
	local legend = Theme.label("", 11, {
		Size = UDim2.new(1, 0, 0, 14),
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextColor3 = Theme.Colors.TextDim,
		LayoutOrder = 3,
		Parent = healthCol,
	})
	legend.Text =
		'<font color="#963c32">b</font> light bleed  <font color="#d22824">B</font> heavy  <font color="#beb9aa">F</font> fracture  X lost'
	local status = Theme.label("", 12, {
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		RichText = true,
		TextColor3 = Theme.Colors.TextDim,
		LayoutOrder = 4,
		Parent = healthCol,
	})
	local energyText, energyFill = statBar(healthCol, "Energy", 5)
	local hydrationText, hydrationFill = statBar(healthCol, "Hydration", 6)
	local weightText = Theme.label("", 11, {
		Size = UDim2.new(1, 0, 0, 14),
		FontFace = Theme.Mono,
		TextColor3 = Theme.Colors.TextDim,
		LayoutOrder = 7,
		Parent = healthCol,
	})
	-- Shown while a medical item waits for a body part.
	local pickBox = Theme.make("Frame", {
		Name = "Pick",
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = Theme.Colors.Panel,
		BorderSizePixel = 0,
		Visible = false,
		LayoutOrder = 8,
		Parent = healthCol,
	}) :: Frame
	Theme.stroke(pickBox, Theme.Colors.Accent)
	local pickText = Theme.label("", 12, {
		Position = UDim2.fromOffset(8, 4),
		Size = UDim2.new(1, -16, 0, 18),
		TextTruncate = Enum.TextTruncate.AtEnd,
		Parent = pickBox,
	})
	local function smallButton(text: string, x: UDim2, parentFrame: Instance): TextButton
		local b = Theme.make("TextButton", {
			Position = x,
			Size = UDim2.new(0.5, -12, 0, 24),
			BackgroundColor3 = Theme.Colors.PanelLight,
			AutoButtonColor = true,
			Text = text,
			TextSize = 12,
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.Text,
			Parent = parentFrame,
		}) :: TextButton
		Theme.stroke(b, Theme.Colors.CellLine)
		return b
	end
	local pickAny = smallButton("ANY PART", UDim2.fromOffset(8, 28), pickBox)
	local pickCancel = smallButton("CANCEL", UDim2.new(0.5, 4, 0, 28), pickBox)

	-- State ----------------------------------------------------------------
	local targets: { DropTarget } = {}
	local tiles: { TileRef } = {}
	local drag: Drag? = nil
	local lastClick = { uid = "", time = 0 }
	local sideView: ContainerView? = nil
	local inventory: InventoryView? = nil
	local health: HealthView.Snapshot? = nil
	local visible = false
	local hovered: TileRef? = nil
	local popup: Frame? = nil
	local pendingMed: ItemInstance? = nil
	-- Search progress for the side container, and the "?" labels that shimmer.
	local search: { id: string, revealed: number, total: number }? = nil
	local searchLabel: TextLabel? = nil
	local shimmers: { TextLabel } = {}
	-- Set once the mod panel exists (it needs the tile helpers below).
	local modPanel: ModPanel.ModPanel? = nil

	local function isModSource(fromId: string): boolean
		return string.sub(fromId, 1, 4) == "mod:"
	end

	local function mouse(): Vector2
		return UserInputService:GetMouseLocation()
	end

	local function inside(frame: GuiObject, m: Vector2): boolean
		local pos, size = frame.AbsolutePosition, frame.AbsoluteSize
		return m.X >= pos.X and m.X <= pos.X + size.X and m.Y >= pos.Y and m.Y <= pos.Y + size.Y
	end

	local function quickKeyOf(uid: string): string?
		local view = inventory
		local quick = if view then view.quickSlots else nil
		if quick == nil then
			return nil
		end
		for key, bound in quick do
			if bound == uid then
				return key
			end
		end
		return nil
	end

	local function layoutColumns()
		local x = if healthCol.Visible then 24 + HEALTH_WIDTH + 16 else 24
		left.Position = UDim2.fromOffset(x, TOP)
		left.Size = UDim2.new(0.5, -x - 16, 1, -TOP - 90)
	end
	layoutColumns()

	local function closePopup()
		local p = popup
		if p ~= nil then
			p:Destroy()
			popup = nil
		end
	end

	-- The first free place for an item of this kind (stash first, then gear).
	local function freeSpot(defId: string): ModPanel.Spot?
		local view = inventory
		if view == nil then
			return nil
		end
		local ordered: { ContainerView } = {}
		for _, c in view.containers do
			if c.id == "stash" then
				table.insert(ordered, 1, c)
			else
				table.insert(ordered, c)
			end
		end
		for _, c in ordered do
			local place = Grid.findSpace(c.grid, defId)
			if place ~= nil then
				return { id = c.id, x = place.x, y = place.y, rotated = place.rotated }
			end
		end
		return nil
	end

	-- Take a fitted mod off into the first free place (stash first, then gear).
	local function detachToFree(weaponUid: string, slot: string, mod: ItemInstance)
		local spot = freeSpot(mod.defId)
		if spot == nil then
			Toast.show("No free space for that mod.", 3)
			return
		end
		request("DetachMod", weaponUid, slot, spot.id, spot.x, spot.y, spot.rotated)
	end

	-- Take a fitted gear part off into the first free place (stash first).
	-- A pouch never goes into its own grid.
	local function detachGearToFree(shellUid: string, gearSlot: string, part: ItemInstance)
		local view = inventory
		if view == nil then
			return
		end
		local ordered: { ContainerView } = {}
		for _, c in view.containers do
			local _, gridSlot = GearMods.parseGridId(c.id)
			if c.id == "stash" then
				table.insert(ordered, 1, c)
			elseif gridSlot ~= gearSlot then
				table.insert(ordered, c)
			end
		end
		for _, c in ordered do
			local place = Grid.findSpace(c.grid, part.defId)
			if place ~= nil then
				request("DetachGearPart", shellUid, gearSlot, c.id, place.x, place.y, place.rotated)
				return
			end
		end
		Toast.show("No free space for that part.", 3)
	end

	local function openModPanel(item: ItemInstance)
		local panel = modPanel
		if panel ~= nil then
			closePopup()
			tooltip.Visible = false
			panel:open(item)
		end
	end

	local function setPending(item: ItemInstance?)
		pendingMed = item
		pickBox.Visible = item ~= nil
		figure:setHighlight(item ~= nil)
		if item ~= nil then
			pickText.Text = `Apply {ItemInfo.displayName(item.defId)}: click a body part`
		end
	end

	local function useMedOn(item: ItemInstance, part: string?)
		setPending(nil)
		if part ~= nil then
			request("UseItem", item.uid, part)
		else
			request("UseItem", item.uid)
		end
	end

	for _, name in HealthView.PARTS do
		local button = figure.parts[name]
		button.Activated:Connect(function()
			local item = pendingMed
			if item ~= nil then
				useMedOn(item, name)
			end
		end)
		button.MouseEnter:Connect(function()
			local snap = health
			local p = if snap then snap.parts[name] else nil
			if p ~= nil then
				tooltip.Text = `{HealthView.LABELS[name]}  {math.floor(math.max(0, p.hp) + 0.5)} / {p.max}`
				tooltip.Visible = drag == nil
			end
		end)
		button.MouseLeave:Connect(function()
			tooltip.Visible = false
		end)
	end
	pickAny.Activated:Connect(function()
		local item = pendingMed
		if item ~= nil then
			useMedOn(item, nil)
		end
	end)
	pickCancel.Activated:Connect(function()
		setPending(nil)
	end)

	local function renderHealth()
		local snap = health
		healthCol.Visible = snap ~= nil
		layoutColumns()
		if snap == nil then
			setPending(nil)
			return
		end
		figure:set(snap)
		local hp, max = HealthView.total(snap)
		healthTitle.Text = `HEALTH  <font color="#d6d2c4">{math.floor(hp + 0.5)} / {max}</font>`
		local f = HealthView.flags(snap)
		local notes = {}
		if snap.dead then
			table.insert(notes, '<font color="#b4463c">Dead</font>')
		end
		if f.heavyBleed then
			table.insert(notes, '<font color="#d22824">Heavy bleeding</font>')
		end
		if f.lightBleed then
			table.insert(notes, '<font color="#b4463c">Bleeding</font>')
		end
		if f.fracture then
			table.insert(notes, "Fracture")
		end
		if f.pain then
			table.insert(notes, "In pain")
		elseif snap.painkiller then
			table.insert(notes, "Painkillers active")
		end
		status.Text = table.concat(notes, "  ·  ")
		status.Visible = #notes > 0
		energyText.Text = `ENERGY  {math.floor(snap.energy)}`
		energyFill.Size = UDim2.fromScale(math.clamp(snap.energy / 100, 0, 1), 1)
		energyFill.BackgroundColor3 = if f.lowEnergy then Theme.Colors.Bad else Theme.Colors.Accent
		hydrationText.Text = `HYDRATION  {math.floor(snap.hydration)}`
		hydrationFill.Size = UDim2.fromScale(math.clamp(snap.hydration / 100, 0, 1), 1)
		hydrationFill.BackgroundColor3 = if f.lowHydration
			then Theme.Colors.Bad
			else Color3.fromRGB(96, 132, 150)
	end

	-- Popups (context menu and inspect) ------------------------------------
	local function openPopup(width: number): Frame
		closePopup()
		local m = mouse()
		local frame = Theme.make("Frame", {
			Name = "Popup",
			Position = UDim2.fromOffset(m.X + 4, m.Y + 4),
			Size = UDim2.fromOffset(width, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = Theme.Colors.Panel,
			BorderSizePixel = 0,
			ZIndex = 30,
			Parent = root,
		}) :: Frame
		Theme.stroke(frame, Theme.Colors.CellLine)
		Theme.make("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
		Theme.make("UIPadding", {
			PaddingTop = UDim.new(0, 4),
			PaddingBottom = UDim.new(0, 4),
			Parent = frame,
		})
		popup = frame
		-- Keep it on screen once its height is known.
		task.defer(function()
			if frame.Parent == nil then
				return
			end
			local screen = root.AbsoluteSize
			local size = frame.AbsoluteSize
			local px = math.min(m.X + 4, screen.X - size.X - 8)
			local py = math.min(m.Y + 4, screen.Y - size.Y - 8)
			frame.Position = UDim2.fromOffset(px, math.max(64, py))
		end)
		return frame
	end

	local function menuButton(frame: Frame, text: string, order: number, run: () -> ())
		local b = Theme.make("TextButton", {
			Size = UDim2.new(1, 0, 0, 26),
			BackgroundColor3 = Theme.Colors.Panel,
			AutoButtonColor = true,
			Text = "",
			LayoutOrder = order,
			ZIndex = 31,
			Parent = frame,
		}) :: TextButton
		Theme.label(text, 13, {
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -16, 1, 0),
			ZIndex = 32,
			Parent = b,
		})
		b.Activated:Connect(function()
			closePopup()
			run()
		end)
	end

	local function openInspect(item: ItemInstance)
		local frame = openPopup(260)
		Theme.make("UIPadding", {
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
			PaddingTop = UDim.new(0, 6),
			PaddingBottom = UDim.new(0, 8),
			Parent = frame,
		})
		for i, line in ItemInfo.inspectLines(item) do
			Theme.label(line, if i == 1 then 14 else 12, {
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				FontFace = if i == 1 then Theme.FontBold else Theme.Font,
				TextColor3 = if i == 1 then Theme.Colors.Accent else Theme.Colors.Text,
				LayoutOrder = i,
				ZIndex = 31,
				Parent = frame,
			})
		end
		local quick = quickKeyOf(item.uid)
		if quick ~= nil then
			Theme.label(`Quick slot {quick}`, 12, {
				Size = UDim2.new(1, 0, 0, 16),
				TextColor3 = Theme.Colors.TextDim,
				LayoutOrder = 100,
				ZIndex = 31,
				Parent = frame,
			})
		end
	end

	local function openMenu(item: ItemInstance, fromId: string)
		local def = Items.get(item.defId)
		if def == nil then
			return
		end
		local entries: { MenuEntry } = {}
		local fitted = isModSource(fromId)
		local carried = fromId ~= "stash" and string.sub(fromId, 1, 6) ~= "world:" and not fitted
		if fitted then
			local weaponUid, slot = ModPanel.parseSource(fromId)
			if weaponUid ~= nil and slot ~= nil then
				table.insert(entries, {
					text = "Remove",
					run = function()
						detachToFree(weaponUid, slot, item)
					end,
				})
			end
		end
		-- Fitted helmet parts and pouches: switches, then removal.
		if GearMods.isShell(item.defId) and string.sub(fromId, 1, 6) ~= "world:" then
			for _, f in GearMods.fitted(item) do
				local partDef = Items.get(f.part.defId)
				local short = if partDef then partDef.shortName else f.part.defId
				if f.def.toggle then
					local on = f.part.active == true
					local label = if f.def.kind == "nvg"
						then (if on then "Flip up" else "Flip down")
						else (if on then "Switch off" else "Switch on")
					table.insert(entries, {
						text = `{label} {short}`,
						run = function()
							request("ToggleGearPart", item.uid, f.slot)
						end,
					})
				end
				table.insert(entries, {
					text = `Remove {short}`,
					run = function()
						detachGearToFree(item.uid, f.slot, f.part)
					end,
				})
			end
		end
		if def.category == "Weapon" and string.sub(fromId, 1, 6) ~= "world:" then
			table.insert(entries, {
				text = "Modify",
				run = function()
					openModPanel(item)
				end,
			})
		end
		if health ~= nil and carried then
			if def.category == "Food" or def.category == "Drink" then
				table.insert(entries, {
					text = if def.category == "Food" then "Eat" else "Drink",
					run = function()
						request("UseItem", item.uid)
					end,
				})
			elseif def.med ~= nil then
				local med = def.med :: Types.MedDef
				local kind = med.kind
				table.insert(entries, {
					text = "Use",
					run = function()
						if kind == "painkiller" then
							request("UseItem", item.uid)
						else
							setPending(item)
						end
					end,
				})
			end
		end
		if def.category == "Magazine" then
			local rounds = item.rounds
			if rounds ~= nil and #rounds > 0 then
				table.insert(entries, {
					text = "Unload",
					run = function()
						request("UnloadMag", item.uid)
					end,
				})
			end
		end
		table.insert(entries, {
			text = "Inspect",
			run = function()
				openInspect(item)
			end,
		})
		local bound = quickKeyOf(item.uid)
		if bound ~= nil then
			table.insert(entries, {
				text = `Unbind from {bound}`,
				run = function()
					request("SetQuickSlot", bound, nil)
				end,
			})
		end

		local frame = openPopup(170)
		Theme.label(string.upper(def.shortName), 11, {
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.fromOffset(12, 0),
			TextColor3 = Theme.Colors.TextDim,
			FontFace = Theme.Mono,
			LayoutOrder = 0,
			ZIndex = 31,
			Parent = frame,
		})
		for i, entry in entries do
			menuButton(frame, entry.text, i, entry.run)
		end
		if carried then
			-- One row of quick slot keys instead of a submenu.
			local row = Theme.make("Frame", {
				Name = "Bind",
				Size = UDim2.new(1, 0, 0, 28),
				BackgroundTransparency = 1,
				LayoutOrder = 50,
				ZIndex = 31,
				Parent = frame,
			})
			Theme.label("Bind", 13, {
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(40, 28),
				ZIndex = 32,
				Parent = row,
			})
			local open = if inventory ~= nil and inventory.quickSlotCount ~= nil
				then inventory.quickSlotCount
				else #GearMods.QUICK_KEYS
			for i = 4, 3 + open do
				local key = tostring(i)
				local b = Theme.make("TextButton", {
					Position = UDim2.fromOffset(52 + (i - 4) * 19, 5),
					Size = UDim2.fromOffset(17, 18),
					BackgroundColor3 = if key == bound then Theme.Colors.Accent else Theme.Colors.PanelLight,
					AutoButtonColor = true,
					Text = key,
					TextSize = 12,
					FontFace = Theme.FontBold,
					TextColor3 = if key == bound then Theme.Colors.Background else Theme.Colors.Text,
					ZIndex = 32,
					Parent = row,
				}) :: TextButton
				b.Activated:Connect(function()
					closePopup()
					request("SetQuickSlot", key, item.uid)
				end)
			end
		end
	end

	-- Drag and drop ----------------------------------------------------------
	local function startDrag(item: ItemInstance, fromId: string, button: TextButton, rotated: boolean)
		closePopup()
		local now = os.clock()
		if lastClick.uid == item.uid and now - lastClick.time < DOUBLE_CLICK then
			lastClick.uid = ""
			local def = Items.get(item.defId)
			if isModSource(fromId) then
				local weaponUid, slot = ModPanel.parseSource(fromId)
				if weaponUid ~= nil and slot ~= nil then
					detachToFree(weaponUid, slot, item)
				end
			elseif def ~= nil and def.category == "Weapon" and string.sub(fromId, 1, 6) ~= "world:" then
				openModPanel(item)
			else
				-- A refusal with a reason (e.g. the armor/rig slot rule) shows as a toast.
				request("QuickMove", item.uid, fromId)
			end
			return
		end
		lastClick.uid = item.uid
		lastClick.time = now
		local ghost = button:Clone()
		ghost.Name = "DragGhost"
		ghost.ZIndex = 10
		for _, d in ghost:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex = 11
			end
		end
		-- Slot tiles are drawn at slot size; the ghost shows the real footprint.
		local w, h = sizeOf(item, rotated)
		ghost.Size = UDim2.fromOffset(w * CELL - 2, h * CELL - 2)
		ghost.BackgroundTransparency = 0.25
		ghost.Position = UDim2.fromOffset(button.AbsolutePosition.X, button.AbsolutePosition.Y)
		ghost.Parent = root
		local grab = mouse() - button.AbsolutePosition
		drag = {
			item = item,
			fromId = fromId,
			rotated = rotated,
			ghost = ghost :: any,
			grab = Vector2.new(math.min(grab.X, w * CELL - 4), math.min(grab.Y, h * CELL - 4)),
		}
		button.BackgroundTransparency = 0.7
		tooltip.Visible = false
		-- Show which slots of the open weapon this part could go in.
		local panel = modPanel
		local itemDef = Items.get(item.defId)
		if panel ~= nil and panel:isOpen() and itemDef ~= nil and itemDef.category == "Mod" then
			panel:highlight(item)
		end
	end

	local function hookTile(t: TextButton, item: ItemInstance, fromId: string, rotated: boolean)
		local ref: TileRef = { item = item, fromId = fromId, frame = t }
		table.insert(tiles, ref)
		t.MouseButton1Down:Connect(function()
			startDrag(item, fromId, t, rotated)
		end)
		t.MouseButton2Click:Connect(function()
			if drag == nil then
				tooltip.Visible = false
				openMenu(item, fromId)
			end
		end)
		t.MouseEnter:Connect(function()
			hovered = ref
			tooltip.Text = (t:GetAttribute("Tooltip") :: string?) or ""
			tooltip.Visible = drag == nil and tooltip.Text ~= ""
		end)
		t.MouseLeave:Connect(function()
			if hovered == ref then
				hovered = nil
			end
			tooltip.Visible = false
		end)
	end

	local function gridFrame(parent: Instance, view: ContainerView, order: number): Frame
		local p = panel(parent, view.title, order)
		local g = view.grid
		local area = Theme.make("Frame", {
			Name = view.id,
			Size = UDim2.fromOffset(g.width * CELL, g.height * CELL),
			BackgroundColor3 = Theme.Colors.Cell,
			BorderSizePixel = 0,
			LayoutOrder = 1,
			Parent = p,
		}) :: Frame
		Theme.stroke(area, Theme.Colors.CellLine)
		-- Cell lines drawn with thin frames (cheaper than one frame per cell).
		for cx = 1, g.width - 1 do
			Theme.make("Frame", {
				Size = UDim2.new(0, 1, 1, 0),
				Position = UDim2.fromOffset(cx * CELL, 0),
				BackgroundColor3 = Theme.Colors.CellLine,
				BorderSizePixel = 0,
				Parent = area,
			})
		end
		for cy = 1, g.height - 1 do
			Theme.make("Frame", {
				Size = UDim2.new(1, 0, 0, 1),
				Position = UDim2.fromOffset(0, cy * CELL),
				BackgroundColor3 = Theme.Colors.CellLine,
				BorderSizePixel = 0,
				Parent = area,
			})
		end
		for _, entry in g.entries do
			local item = entry.item
			local rotated = entry.placement.rotated
			local w, h = sizeOf(item, rotated)
			local t = tile(item, w * CELL - 2, h * CELL - 2, quickKeyOf(item.uid))
			t.Position = UDim2.fromOffset(entry.placement.x * CELL + 1, entry.placement.y * CELL + 1)
			t.Parent = area
			hookTile(t, item, view.id, rotated)
		end
		for i, h in view.hidden or {} do
			local frame, mark = hiddenTile(h.w * CELL - 2, h.h * CELL - 2)
			frame.Position = UDim2.fromOffset(h.x * CELL + 1, h.y * CELL + 1)
			frame.Parent = area
			mark:SetAttribute("Phase", i * 0.7)
			table.insert(shimmers, mark)
		end
		table.insert(targets, { id = view.id, frame = area, isGrid = true })
		return p
	end

	local function updateSearchLabel()
		local label = searchLabel
		if label == nil then
			return
		end
		local s = search
		local side = sideView
		local active = s ~= nil and side ~= nil and side.id == `world:{s.id}` and s.revealed < s.total
		label.Visible = active
		if s ~= nil and active then
			label.Text = `Searching… {s.revealed}/{s.total}`
		end
	end

	local function slotCard(
		parent: Instance,
		slot: string,
		title: string,
		item: ItemInstance?,
		order: number,
		blocked: string? -- why the slot can't be filled (shown on the empty box)
	)
		local card = Theme.make("Frame", {
			Name = slot,
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = parent,
		})
		Theme.label(title, 11, {
			Size = UDim2.new(1, 0, 0, 14),
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.TextDim,
			Parent = card,
		})
		local slotId = `slot:{slot}`
		local box = Theme.make("Frame", {
			Name = slotId,
			Position = UDim2.fromOffset(0, 16),
			Size = UDim2.fromOffset(SLOT_W, SLOT_H),
			BackgroundColor3 = Theme.Colors.Cell,
			BorderSizePixel = 0,
			Parent = card,
		}) :: Frame
		Theme.stroke(box, Theme.Colors.CellLine)
		if blocked ~= nil and item == nil then
			-- An armored rig fills this slot too (ArmorSlots), or the helmet's face
			-- piece closes it (EquipSlots): greyed out, no drop target.
			box.BackgroundColor3 = Theme.Colors.Background
			box.BackgroundTransparency = 0.4
			Theme.label(blocked, 10, {
				Size = UDim2.fromScale(1, 1),
				TextWrapped = true,
				FontFace = Theme.FontBold,
				TextColor3 = Theme.Colors.TextDim,
				Parent = box,
			})
			return
		end
		if item ~= nil then
			local t = tile(item, SLOT_W - 2, SLOT_H - 2, quickKeyOf(item.uid))
			t.Position = UDim2.fromOffset(1, 1)
			t.Parent = box
			-- Long names wrap inside the slot instead of the short tag only.
			local def = Items.get(item.defId)
			if def ~= nil then
				Theme.label(def.name, 11, {
					Position = UDim2.fromOffset(5, 20),
					Size = UDim2.new(1, -10, 1, -28),
					TextWrapped = true,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextColor3 = Theme.Colors.TextDim,
					ZIndex = 4,
					Parent = t,
				})
			end
			hookTile(t, item, slotId, false)
			local left, max = ItemInfo.durability(item)
			if left ~= nil and max ~= nil then
				Theme.label(`{math.floor(left + 0.5)} / {max}`, 10, {
					Position = UDim2.fromOffset(0, 16 + SLOT_H + 2),
					Size = UDim2.fromOffset(SLOT_W, 12),
					FontFace = Theme.Mono,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = if max > 0 and left / max < 0.3
						then Theme.Colors.Bad
						else Theme.Colors.TextDim,
					Parent = card,
				})
			end
		end
		table.insert(targets, { id = slotId, frame = box, isGrid = false })
	end

	-- The gunsmith covers the whole screen (it sits beside the inventory, above it).
	modPanel = ModPanel.new(parent, {
		ownedParts = function(): { Gunsmith.Owned }
			local out: { Gunsmith.Owned } = {}
			local view = inventory
			if view == nil then
				return out
			end
			for _, c in view.containers do
				for _, entry in c.grid.entries do
					local def = Items.get(entry.item.defId)
					if def ~= nil and def.category == "Mod" then
						table.insert(out, { item = entry.item, fromId = c.id })
					end
				end
			end
			return out
		end,
		freeSpot = freeSpot,
		marks = function(): number?
			local view = inventory
			return if view then view.marks else nil
		end,
		trading = options ~= nil and options.trading == true,
		onClose = function() end,
	})

	-- The latest copy of an item by uid (equipment slots, own grids, side grid).
	local function findItem(uid: string): ItemInstance?
		local view = inventory
		if view ~= nil then
			for _, item in view.slots do
				if item.uid == uid then
					return item
				end
			end
			for _, c in view.containers do
				local entry = c.grid.entries[uid]
				if entry ~= nil then
					return entry.item
				end
			end
		end
		local side = sideView
		if side ~= nil then
			local entry = side.grid.entries[uid]
			if entry ~= nil then
				return entry.item
			end
		end
		return nil
	end

	local function render()
		table.clear(targets)
		table.clear(tiles)
		table.clear(shimmers)
		searchLabel = nil
		hovered = nil
		for _, col in { left, right } do
			for _, child in col:GetChildren() do
				if not child:IsA("UIListLayout") then
					child:Destroy()
				end
			end
		end
		local view = inventory
		if view == nil then
			return
		end
		header.Text = `MARKS {view.marks}    LEVEL {view.level}`

		local equipment = panel(left, "EQUIPMENT", 1)
		local slotsFrame = Theme.make("Frame", {
			Name = "Slots",
			Size = UDim2.fromOffset(
				SLOT_COLS * SLOT_W + (SLOT_COLS - 1) * SLOT_GAP,
				math.ceil(#SLOTS / SLOT_COLS) * (SLOT_CELL_H + SLOT_GAP) - SLOT_GAP
			),
			BackgroundTransparency = 1,
			LayoutOrder = 1,
			Parent = equipment,
		})
		Theme.make("UIGridLayout", {
			CellSize = UDim2.fromOffset(SLOT_W, SLOT_CELL_H),
			CellPadding = UDim2.fromOffset(SLOT_GAP, SLOT_GAP),
			FillDirectionMaxCells = SLOT_COLS,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = slotsFrame,
		})
		local worn = view.slots.rig
		local armorBlocked = worn ~= nil and ArmorSlots.armorBlockedBy(worn.defId)
		local helmet = view.slots.helmet
		local helmetDef = if helmet ~= nil then Items.get(helmet.defId) else nil
		for i, s in SLOTS do
			local slot = s[1]
			local blocked: string? = nil
			if slot == "armor" and armorBlocked then
				blocked = "FILLED BY ARMORED RIG"
			elseif EquipSlots.blockedBy(slot, helmetDef) then
				blocked = "BLOCKED BY HELMET"
			elseif EquipSlots.blockedByItem(slot, helmet, Items.get) then
				blocked = "HELMET EAR PRO"
			end
			slotCard(slotsFrame, slot, s[2], view.slots[slot], i, blocked)
		end

		local order = 10
		local side: ContainerView? = sideView
		for _, c in view.containers do
			order += 1
			if c.id == "stash" then
				side = c
			else
				gridFrame(left, c, order)
			end
		end
		if side ~= nil then
			local p = gridFrame(right, side, 1)
			if string.sub(side.id, 1, 6) == "world:" then
				searchLabel = Theme.label("", 12, {
					Name = "Searching",
					Size = UDim2.fromOffset(200, 16),
					FontFace = Theme.Mono,
					TextColor3 = Theme.Colors.Accent,
					LayoutOrder = 2,
					Visible = false,
					Parent = p,
				})
				updateSearchLabel()
			end
		else
			Theme.label(
				sideTitle,
				13,
				{ Size = UDim2.fromOffset(300, 16), TextColor3 = Theme.Colors.TextDim, Parent = right }
			)
		end

		-- Redraw the mod panel with the weapon's latest state (its tiles were cleared).
		local panel = modPanel
		local open = if panel then panel:weapon() else nil
		if panel ~= nil and open ~= nil then
			panel:refresh(findItem(open.uid))
		end
	end

	local function endDrag()
		local d = drag
		if d == nil then
			return
		end
		drag = nil
		d.ghost:Destroy()
		local m = mouse()
		local def = Items.get(d.item.defId)
		local panel = modPanel
		if panel ~= nil then
			panel:highlight(nil)
		end
		local topLeft = m - d.grab

		-- A fitted mod dragged off its weapon: into a grid spot, else the first free place.
		if isModSource(d.fromId) then
			local weaponUid, slot = ModPanel.parseSource(d.fromId)
			if weaponUid == nil or slot == nil then
				render()
				return
			end
			if panel ~= nil and panel:contains(m) then
				render()
				return
			end
			for _, target in targets do
				if target.isGrid and inside(target.frame, m) then
					local pos = target.frame.AbsolutePosition
					request(
						"DetachMod",
						weaponUid,
						slot,
						target.id,
						math.max(0, math.round((topLeft.X - pos.X) / CELL)),
						math.max(0, math.round((topLeft.Y - pos.Y) / CELL)),
						d.rotated
					)
					return
				end
			end
			detachToFree(weaponUid, slot, d.item)
			render()
			return
		end

		-- A part dropped on the mod panel (on a slot, or anywhere: the first slot
		-- that takes it) or on a weapon tile (the first slot that takes it).
		if def ~= nil and def.category == "Mod" then
			local weapon: ItemInstance? = nil
			local path: string? = nil
			if panel ~= nil and panel:contains(m) then
				weapon = panel:weapon()
				path = panel:slotAt(m)
			else
				for _, ref in tiles do
					if ref.item.uid ~= d.item.uid and inside(ref.frame, m) then
						local targetDef = Items.get(ref.item.defId)
						if targetDef ~= nil and targetDef.category == "Weapon" then
							weapon = ref.item
						end
						break
					end
				end
			end
			if weapon ~= nil then
				path = path or WeaponMods.findSlotFor(weapon, d.item)
				if path == nil then
					Toast.show("That part has no free slot on this weapon.", 3)
				else
					local ok, reason = WeaponMods.canAttachItem(weapon, path, d.item)
					if not ok then
						Toast.show(`Doesn't fit: {reason or "wrong slot"}.`, 3)
					else
						request("AttachMod", d.item.uid, d.fromId, weapon.uid, path)
					end
				end
				render()
				return
			end
		end
		-- A gear part dropped on a worn helmet/rig/armour/belt card or on a
		-- shell's tile: the server picks the first free slot that takes it.
		if def ~= nil and def.category == "GearPart" then
			local shell: ItemInstance? = nil
			local view = inventory
			for _, target in targets do
				if not target.isGrid and inside(target.frame, m) and view ~= nil then
					local slotName = string.sub(target.id, 6)
					if
						string.sub(target.id, 1, 5) == "slot:" and table.find(GearMods.EQUIP_SLOTS, slotName)
					then
						shell = view.slots[slotName]
					end
					break
				end
			end
			if shell == nil then
				for _, ref in tiles do
					if ref.item.uid ~= d.item.uid and inside(ref.frame, m) then
						if GearMods.isShell(ref.item.defId) then
							shell = ref.item
						end
						break
					end
				end
			end
			if shell ~= nil then
				if GearMods.findSlotFor(shell, d.item.defId, nil) == nil then
					Toast.show("No free slot on that for this part.", 3)
				else
					request("AttachGearPart", d.item.uid, d.fromId, shell.uid, "")
				end
				render()
				return
			end
		end
		-- Anything else dropped on the open panel stays where it was.
		if panel ~= nil and panel:contains(m) then
			render()
			return
		end

		-- Medical, food or drink dropped on the body figure.
		if def ~= nil and healthCol.Visible then
			for _, name in HealthView.PARTS do
				if inside(figure.parts[name], m) then
					local med = def.med
					if med ~= nil then
						useMedOn(d.item, if med.kind == "painkiller" then nil else name)
						render()
						return
					elseif def.category == "Food" or def.category == "Drink" then
						request("UseItem", d.item.uid)
						render()
						return
					end
				end
			end
		end

		-- Ammo dropped on a magazine loads it.
		if def ~= nil and def.category == "Ammo" then
			for _, ref in tiles do
				if ref.item.uid ~= d.item.uid and inside(ref.frame, m) then
					local targetDef = Items.get(ref.item.defId)
					if targetDef ~= nil and targetDef.category == "Magazine" then
						if targetDef.caliber ~= def.caliber then
							Toast.show("That ammo does not fit this magazine.", 3)
						else
							request("LoadMag", d.item.uid, ref.item.uid)
						end
						render()
						return
					end
				end
			end
		end

		for _, target in targets do
			if inside(target.frame, m) then
				if target.isGrid then
					local pos = target.frame.AbsolutePosition
					local x = math.round((topLeft.X - pos.X) / CELL)
					local y = math.round((topLeft.Y - pos.Y) / CELL)
					request(
						"MoveItem",
						d.item.uid,
						d.fromId,
						target.id,
						math.max(0, x),
						math.max(0, y),
						d.rotated
					)
				else
					request("MoveItem", d.item.uid, d.fromId, target.id)
				end
				return
			end
		end
		render() -- dropped nowhere: restore the tile
	end

	-- The "?" on hidden items pulses slowly while the screen is open.
	RunService.Heartbeat:Connect(function()
		if not visible or #shimmers == 0 then
			return
		end
		local t = os.clock()
		for _, mark in shimmers do
			local phase = (mark:GetAttribute("Phase") :: number?) or 0
			mark.TextTransparency = 0.45 + 0.4 * math.sin(t * 2.4 + phase)
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		local m = mouse()
		local d = drag
		if d ~= nil then
			local p = m - d.grab
			d.ghost.Position = UDim2.fromOffset(p.X, p.Y)
		elseif tooltip.Visible then
			tooltip.Position = UDim2.fromOffset(m.X + 14, m.Y + 10)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			endDrag()
		end
	end)
	UserInputService.InputBegan:Connect(function(input)
		if not visible then
			return
		end
		local p = popup
		if
			p ~= nil
			and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.MouseButton2)
			and not inside(p, mouse())
		then
			closePopup()
		end
		if input.UserInputType == Enum.UserInputType.MouseButton2 and pendingMed ~= nil then
			setPending(nil)
		end
		local d = drag
		if d ~= nil and input.KeyCode == Enum.KeyCode.R then
			d.rotated = not d.rotated
			local w, h = sizeOf(d.item, d.rotated)
			d.ghost.Size = UDim2.fromOffset(w * CELL - 2, h * CELL - 2)
			d.grab = Vector2.new(math.min(d.grab.X, w * CELL - 4), math.min(d.grab.Y, h * CELL - 4))
			return
		end
		local key = QUICK_KEYS[input.KeyCode]
		local h = hovered
		if key ~= nil and d == nil and h ~= nil then
			local fromId = h.fromId
			if fromId ~= "stash" and string.sub(fromId, 1, 6) ~= "world:" and not isModSource(fromId) then
				request("SetQuickSlot", key, h.item.uid)
			end
		end
	end)

	local screen = {}
	screen.root = root

	function screen.setInventory(_self: InventoryScreen, view: InventoryView)
		inventory = view
		if drag == nil then
			render()
		end
	end

	function screen.setSide(_self: InventoryScreen, view: ContainerView?)
		local s = search
		if view == nil or (s ~= nil and view.id ~= `world:{s.id}`) then
			search = nil
		end
		sideView = view
		if drag == nil then
			render()
		end
	end

	function screen.setHealth(_self: InventoryScreen, snap: HealthView.Snapshot?)
		health = snap
		renderHealth()
	end

	function screen.setMovement(_self: InventoryScreen, movement: MovementView?)
		if movement == nil then
			weightText.Text = ""
			return
		end
		weightText.Text = `WEIGHT  {string.format("%.1f", movement.weight)} / {movement.weightLimit} kg`
		weightText.TextColor3 = if movement.weight > movement.weightLimit
			then Theme.Colors.Bad
			else Theme.Colors.TextDim
	end

	function screen.setVisible(_self: InventoryScreen, v: boolean)
		visible = v
		root.Visible = v
		-- The camera scripts re-lock the mouse to the centre every frame in first
		-- person; a modal button alone does not always win, so free it after them.
		RunService:UnbindFromRenderStep("GreylineInventoryMouse")
		if v then
			RunService:BindToRenderStep(
				"GreylineInventoryMouse",
				Enum.RenderPriority.Camera.Value + 2,
				function()
					UserInputService.MouseBehavior = Enum.MouseBehavior.Default
					UserInputService.MouseIconEnabled = true
				end
			)
		end
		local d = drag
		if not v and d ~= nil then
			d.ghost:Destroy()
			drag = nil
			render()
		end
		if not v then
			closePopup()
			setPending(nil)
			hovered = nil
			local panel = modPanel
			if panel ~= nil then
				panel:close()
			end
		end
		tooltip.Visible = false
	end

	function screen.setSearch(_self: InventoryScreen, containerId: string, revealed: number, total: number)
		search = { id = containerId, revealed = revealed, total = total }
		updateSearchLabel()
	end

	function screen.isVisible(_self: InventoryScreen): boolean
		return visible
	end

	return (screen :: any) :: InventoryScreen
end

return InventoryScreen
