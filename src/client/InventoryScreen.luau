--!strict
-- Grid inventory screen used in the hideout (gear + stash) and in raids
-- (gear + searched container). It only draws and sends move requests; the
-- server decides and pushes back the new state.
--
-- Drag an item to move it, press R while dragging to rotate, double-click
-- to quick-move it to the other side.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local Theme = require(script.Parent.Theme)

local CELL = 46
local DOUBLE_CLICK = 0.3

type GridState = Types.GridState
type ItemInstance = Types.ItemInstance

export type ContainerView = { id: string, title: string, grid: GridState }
export type InventoryView = {
	marks: number,
	level: number,
	slots: { primary: ItemInstance?, holster: ItemInstance?, backpack: ItemInstance? },
	containers: { ContainerView },
}

type DropTarget = { id: string, frame: GuiObject, isGrid: boolean }

type Drag = {
	item: ItemInstance,
	fromId: string,
	rotated: boolean,
	ghost: Frame,
	grab: Vector2, -- mouse offset from the item's top-left, in pixels
}

export type InventoryScreen = {
	root: Frame,
	setInventory: (self: InventoryScreen, view: InventoryView) -> (),
	setSide: (self: InventoryScreen, view: ContainerView?) -> (),
	setVisible: (self: InventoryScreen, visible: boolean) -> (),
	isVisible: (self: InventoryScreen) -> boolean,
}

local InventoryScreen = {}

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

local function tile(item: ItemInstance, w: number, h: number): TextButton
	local def = Items.get(item.defId)
	local color = if def
		then Theme.Category[def.category] or Theme.Colors.PanelLight
		else Theme.Colors.PanelLight
	local button = Theme.make("TextButton", {
		Name = item.uid,
		Size = UDim2.fromOffset(w * CELL - 2, h * CELL - 2),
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
	if item.stack > 1 then
		Theme.label(tostring(item.stack), 12, {
			Size = UDim2.new(1, -6, 0, 14),
			Position = UDim2.new(0, 4, 1, -16),
			TextXAlignment = Enum.TextXAlignment.Right,
			FontFace = Theme.Mono,
			ZIndex = 4,
			Parent = button,
		})
	end
	if item.foundInRaid then
		Theme.make("Frame", {
			Size = UDim2.fromOffset(6, 6),
			Position = UDim2.new(0, 4, 1, -10),
			BackgroundColor3 = Theme.Colors.Accent,
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = button,
		})
	end
	if def then
		button:SetAttribute("Tooltip", def.name)
	end
	return button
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

function InventoryScreen.new(parent: Instance, sideTitle: string): InventoryScreen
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

	local function column(name: string, x: UDim): ScrollingFrame
		local col = Theme.make("ScrollingFrame", {
			Name = name,
			Position = UDim2.new(x.Scale, x.Offset, 0, 90),
			Size = UDim2.new(0.5, -60, 1, -130),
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
	local left = column("Gear", UDim.new(0, 40))
	local right = column("Side", UDim.new(0.5, 20))

	local header = Theme.label("", 14, {
		Position = UDim2.fromOffset(40, 40),
		Size = UDim2.new(1, -80, 0, 24),
		TextColor3 = Theme.Colors.TextDim,
		Parent = root,
	})
	local hint =
		Theme.label("Drag to move  ·  R while dragging to rotate  ·  Double-click to quick-move", 12, {
			Position = UDim2.new(0, 40, 1, -32),
			Size = UDim2.new(1, -80, 0, 16),
			TextColor3 = Theme.Colors.TextDim,
			Parent = root,
		})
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

	local targets: { DropTarget } = {}
	local drag: Drag? = nil
	local lastClick = { uid = "", time = 0 }
	local sideView: ContainerView? = nil
	local inventory: InventoryView? = nil
	local visible = false

	local function mouse(): Vector2
		return UserInputService:GetMouseLocation()
	end

	local function startDrag(item: ItemInstance, fromId: string, button: TextButton, rotated: boolean)
		local now = os.clock()
		if lastClick.uid == item.uid and now - lastClick.time < DOUBLE_CLICK then
			lastClick.uid = ""
			Net.request("QuickMove", item.uid, fromId)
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
		ghost.BackgroundTransparency = 0.25
		ghost.Position = UDim2.fromOffset(button.AbsolutePosition.X, button.AbsolutePosition.Y)
		ghost.Parent = root
		drag = {
			item = item,
			fromId = fromId,
			rotated = rotated,
			ghost = ghost :: any,
			grab = mouse() - button.AbsolutePosition,
		}
		button.BackgroundTransparency = 0.7
	end

	local function addTile(
		container: Frame,
		item: ItemInstance,
		fromId: string,
		x: number,
		y: number,
		rotated: boolean
	)
		local w, h = sizeOf(item, rotated)
		local t = tile(item, w, h)
		t.Position = UDim2.fromOffset(x * CELL + 1, y * CELL + 1)
		t.Parent = container
		t.MouseButton1Down:Connect(function()
			startDrag(item, fromId, t, rotated)
		end)
		t.MouseEnter:Connect(function()
			tooltip.Text = (t:GetAttribute("Tooltip") :: string?) or ""
			tooltip.Visible = drag == nil and tooltip.Text ~= ""
		end)
		t.MouseLeave:Connect(function()
			tooltip.Visible = false
		end)
	end

	local function gridFrame(parent: Instance, view: ContainerView, order: number)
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
			Theme.make(
				"Frame",
				{
					Size = UDim2.new(0, 1, 1, 0),
					Position = UDim2.fromOffset(cx * CELL, 0),
					BackgroundColor3 = Theme.Colors.CellLine,
					BorderSizePixel = 0,
					Parent = area,
				}
			)
		end
		for cy = 1, g.height - 1 do
			Theme.make(
				"Frame",
				{
					Size = UDim2.new(1, 0, 0, 1),
					Position = UDim2.fromOffset(0, cy * CELL),
					BackgroundColor3 = Theme.Colors.CellLine,
					BorderSizePixel = 0,
					Parent = area,
				}
			)
		end
		for _, entry in g.entries do
			addTile(area, entry.item, view.id, entry.placement.x, entry.placement.y, entry.placement.rotated)
		end
		table.insert(targets, { id = view.id, frame = area, isGrid = true })
	end

	local function slotFrame(
		parent: Instance,
		title: string,
		slotId: string,
		item: ItemInstance?,
		cw: number,
		ch: number,
		order: number
	)
		local p = panel(parent, title, order)
		local area = Theme.make("Frame", {
			Name = slotId,
			Size = UDim2.fromOffset(cw * CELL, ch * CELL),
			BackgroundColor3 = Theme.Colors.Cell,
			BorderSizePixel = 0,
			LayoutOrder = 1,
			Parent = p,
		}) :: Frame
		Theme.stroke(area, Theme.Colors.CellLine)
		if item ~= nil then
			local w, h = sizeOf(item, false)
			local t = tile(item, math.min(w, cw), math.min(h, ch))
			t.Position = UDim2.fromOffset(1, 1)
			t.Parent = area
			t.MouseButton1Down:Connect(function()
				startDrag(item, slotId, t, false)
			end)
		end
		table.insert(targets, { id = slotId, frame = area, isGrid = false })
	end

	local function render()
		table.clear(targets)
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
		slotFrame(left, "PRIMARY", "slot:primary", view.slots.primary, 5, 2, 1)
		slotFrame(left, "HOLSTER", "slot:holster", view.slots.holster, 2, 1, 2)
		slotFrame(left, "BACKPACK", "slot:backpack", view.slots.backpack, 4, 4, 3)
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
			gridFrame(right, side, 1)
		else
			Theme.label(
				sideTitle,
				13,
				{ Size = UDim2.fromOffset(300, 16), TextColor3 = Theme.Colors.TextDim, Parent = right }
			)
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
		local topLeft = m - d.grab
		for _, target in targets do
			local pos, size = target.frame.AbsolutePosition, target.frame.AbsoluteSize
			if m.X >= pos.X and m.X <= pos.X + size.X and m.Y >= pos.Y and m.Y <= pos.Y + size.Y then
				if target.isGrid then
					local x = math.round((topLeft.X - pos.X) / CELL)
					local y = math.round((topLeft.Y - pos.Y) / CELL)
					Net.request(
						"MoveItem",
						d.item.uid,
						d.fromId,
						target.id,
						math.max(0, x),
						math.max(0, y),
						d.rotated
					)
				else
					Net.request("MoveItem", d.item.uid, d.fromId, target.id)
				end
				return
			end
		end
		render() -- dropped nowhere: restore the tile
	end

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
		local d = drag
		if d ~= nil and input.KeyCode == Enum.KeyCode.R then
			d.rotated = not d.rotated
			local w, h = sizeOf(d.item, d.rotated)
			d.ghost.Size = UDim2.fromOffset(w * CELL - 2, h * CELL - 2)
			d.grab = Vector2.new(math.min(d.grab.X, w * CELL - 4), math.min(d.grab.Y, h * CELL - 4))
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
		sideView = view
		if drag == nil then
			render()
		end
	end

	function screen.setVisible(_self: InventoryScreen, v: boolean)
		visible = v
		root.Visible = v
		local d = drag
		if not v and d ~= nil then
			d.ghost:Destroy()
			drag = nil
		end
		tooltip.Visible = false
	end

	function screen.isVisible(_self: InventoryScreen): boolean
		return visible
	end

	return (screen :: any) :: InventoryScreen
end

return InventoryScreen
