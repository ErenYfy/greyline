--!strict
-- Weapon modding panel inside the inventory screen (hideout and raid).
-- Shows the weapon's picture and name, its part tree as an indented slot list
-- (slot name, installed part or "empty", * = required) where every slot is a
-- drop target, and the handling table with the change against the factory
-- build (green better, red worse). Dragging, attaching and detaching are run
-- by InventoryScreen (it owns drag and drop); this module draws and answers
-- "which slot path is under the mouse".

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Items)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local GunModel = require(script.Parent.GunModel)
local ItemInfo = require(script.Parent.ItemInfo)
local Theme = require(script.Parent.Theme)

type ItemInstance = Types.ItemInstance

export type Hooks = {
	-- Build an item tile (InventoryScreen's look) of the given pixel size.
	makeTile: (item: ItemInstance, width: number, height: number) -> TextButton,
	-- Make a tile draggable / right-clickable with the given source id.
	hookTile: (tile: TextButton, item: ItemInstance, fromId: string) -> (),
	onClose: () -> (),
}

export type ModPanel = {
	root: Frame,
	open: (self: ModPanel, weapon: ItemInstance) -> (),
	close: (self: ModPanel) -> (),
	isOpen: (self: ModPanel) -> boolean,
	weapon: (self: ModPanel) -> ItemInstance?,
	-- Redraw with the latest copy of the weapon (nil = it is gone: close).
	refresh: (self: ModPanel, weapon: ItemInstance?) -> (),
	-- Slot path under a screen position, if any ("handguard/rail_bottom").
	slotAt: (self: ModPanel, position: Vector2) -> string?,
	-- While dragging a part: tint the empty slots it can go in (nil = clear).
	highlight: (self: ModPanel, part: ItemInstance?) -> (),
	contains: (self: ModPanel, position: Vector2) -> boolean,
}

local ModPanel = {}

local ROW_H = 40
local LABEL_W = 118
local INDENT = 14
local Z = 8

-- Source id used for a part that sits on a weapon: "mod:<weaponUid>:<slot path>".
function ModPanel.sourceId(weaponUid: string, path: string): string
	return `mod:{weaponUid}:{path}`
end

-- Parse a "mod:" source id back into (weaponUid, slot path).
function ModPanel.parseSource(fromId: string): (string?, string?)
	if string.sub(fromId, 1, 4) ~= "mod:" then
		return nil, nil
	end
	local rest = string.sub(fromId, 5)
	local split = string.find(rest, ":[^:]*$")
	if split == nil then
		return nil, nil
	end
	return string.sub(rest, 1, split - 1), string.sub(rest, split + 1)
end

local function inside(frame: GuiObject, m: Vector2): boolean
	local pos, size = frame.AbsolutePosition, frame.AbsoluteSize
	return m.X >= pos.X and m.X <= pos.X + size.X and m.Y >= pos.Y and m.Y <= pos.Y + size.Y
end

function ModPanel.new(parent: Instance, hooks: Hooks): ModPanel
	local root = Theme.make("Frame", {
		Name = "ModPanel",
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.02,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = Z,
		Parent = parent,
	}) :: Frame
	Theme.stroke(root, Theme.Colors.CellLine)
	-- Swallows clicks so the grid underneath does not react.
	Theme.make("TextButton", {
		Name = "Blocker",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = Z,
		Parent = root,
	})
	local content = Theme.make("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.new(1, -28, 1, -24),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.CellLine,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = Z,
		Parent = root,
	}) :: ScrollingFrame
	Theme.make("UIListLayout", {
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = content,
	})
	local closeButton = Theme.make("TextButton", {
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(26, 22),
		BackgroundColor3 = Theme.Colors.PanelLight,
		Text = "X",
		TextSize = 13,
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Text,
		AutoButtonColor = true,
		ZIndex = Z + 2,
		Parent = root,
	}) :: TextButton

	local current: ItemInstance? = nil
	local slotFrames: { { path: string, frame: Frame } } = {}

	local function clear()
		table.clear(slotFrames)
		for _, child in content:GetChildren() do
			if not child:IsA("UIListLayout") then
				child:Destroy()
			end
		end
	end

	local function render()
		clear()
		local weapon = current
		if weapon == nil then
			return
		end
		local def = Items.get(weapon.defId)
		local mods = ItemInfo.modsOf(weapon)

		Theme.label("MODIFY", 11, {
			Size = UDim2.new(1, -40, 0, 14),
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.TextDim,
			LayoutOrder = 1,
			ZIndex = Z + 1,
			Parent = content,
		})
		Theme.label(if def then def.name else weapon.defId, 17, {
			Size = UDim2.new(1, -40, 0, 22),
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.Accent,
			TextTruncate = Enum.TextTruncate.AtEnd,
			LayoutOrder = 2,
			ZIndex = Z + 1,
			Parent = content,
		})

		-- Picture: the same model the raid viewmodel uses, from the side.
		local picture = Theme.make("Frame", {
			Name = "Picture",
			Size = UDim2.new(1, 0, 0, 150),
			BackgroundColor3 = Theme.Colors.Background,
			BorderSizePixel = 0,
			LayoutOrder = 3,
			ZIndex = Z + 1,
			Parent = content,
		}) :: Frame
		Theme.stroke(picture, Theme.Colors.CellLine)
		local ok, gun = pcall(GunModel.build, weapon.defId, mods)
		local complete, missing = WeaponMods.isComplete(weapon)
		if not complete and missing ~= nil then
			Theme.label(`Missing a required part ({missing}): it won't fire.`, 11, {
				Position = UDim2.fromOffset(6, 4),
				Size = UDim2.new(1, -12, 0, 14),
				TextColor3 = Theme.Colors.Bad,
				ZIndex = Z + 2,
				Parent = picture,
			})
		end
		if ok then
			local viewport = GunModel.viewport(gun, picture)
			viewport.Size = UDim2.fromScale(1, 1)
			viewport.ZIndex = Z + 1
		end

		-- Slots: the whole tree, parents above their children.
		local slotsHolder = Theme.make("Frame", {
			Name = "Slots",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = 4,
			ZIndex = Z + 1,
			Parent = content,
		})
		Theme.make("UIListLayout", {
			Padding = UDim.new(0, 3),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = slotsHolder,
		})
		for i, entry in WeaponMods.slotTree(weapon) do
			local indent = (entry.depth - 1) * INDENT
			local row = Theme.make("Frame", {
				Name = entry.path,
				Size = UDim2.new(1, 0, 0, ROW_H),
				BackgroundTransparency = 1,
				LayoutOrder = i,
				ZIndex = Z + 1,
				Parent = slotsHolder,
			})
			local name = string.upper(ItemInfo.slotText(entry.slot.name))
			Theme.label(if entry.slot.required then `{name} *` else name, 11, {
				Position = UDim2.fromOffset(indent, 0),
				Size = UDim2.fromOffset(LABEL_W, ROW_H),
				FontFace = Theme.FontBold,
				TextColor3 = if entry.slot.required and entry.part == nil
					then Theme.Colors.Bad
					else Theme.Colors.TextDim,
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = Z + 1,
				Parent = row,
			})
			local box = Theme.make("Frame", {
				Name = "Drop",
				Position = UDim2.fromOffset(indent + LABEL_W, 0),
				Size = UDim2.new(1, -(indent + LABEL_W), 0, ROW_H),
				BackgroundColor3 = Theme.Colors.Cell,
				BorderSizePixel = 0,
				ZIndex = Z + 1,
				Parent = row,
			}) :: Frame
			Theme.stroke(box, Theme.Colors.CellLine)
			local part = entry.part
			if part ~= nil then
				local t = hooks.makeTile(part, ROW_H - 2, ROW_H - 2)
				t.Position = UDim2.fromOffset(1, 1)
				t.ZIndex = Z + 2
				for _, d in t:GetDescendants() do
					if d:IsA("GuiObject") then
						d.ZIndex = Z + 3
					end
				end
				t.Parent = box
				hooks.hookTile(t, part, ModPanel.sourceId(weapon.uid, entry.path))
				Theme.label(ItemInfo.displayName(part.defId), 12, {
					Position = UDim2.fromOffset(ROW_H + 6, 0),
					Size = UDim2.new(1, -(ROW_H + 10), 1, 0),
					TextTruncate = Enum.TextTruncate.AtEnd,
					ZIndex = Z + 2,
					Parent = box,
				})
			else
				Theme.label("empty", 11, {
					Position = UDim2.fromOffset(8, 0),
					Size = UDim2.new(1, -16, 1, 0),
					TextColor3 = Theme.Colors.CellLine,
					ZIndex = Z + 1,
					Parent = box,
				})
			end
			table.insert(slotFrames, { path = entry.path, frame = box })
		end

		-- Handling table.
		Theme.label("HANDLING", 11, {
			Size = UDim2.new(1, 0, 0, 14),
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.TextDim,
			LayoutOrder = 5,
			ZIndex = Z + 1,
			Parent = content,
		})
		local ok2, rows = pcall(ItemInfo.handlingRows, weapon)
		if ok2 then
			local tableFrame = Theme.make("Frame", {
				Name = "Handling",
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				BackgroundTransparency = 1,
				LayoutOrder = 6,
				ZIndex = Z + 1,
				Parent = content,
			})
			Theme.make("UIListLayout", {
				Padding = UDim.new(0, 2),
				SortOrder = Enum.SortOrder.LayoutOrder,
				Parent = tableFrame,
			})
			for i, r in rows do
				local line = Theme.make("Frame", {
					Size = UDim2.new(1, 0, 0, 20),
					BackgroundColor3 = Theme.Colors.PanelLight,
					BackgroundTransparency = if i % 2 == 0 then 1 else 0.6,
					BorderSizePixel = 0,
					LayoutOrder = i,
					ZIndex = Z + 1,
					Parent = tableFrame,
				})
				Theme.label(r.label, 12, {
					Position = UDim2.fromOffset(6, 0),
					Size = UDim2.fromScale(0.45, 1),
					TextColor3 = Theme.Colors.TextDim,
					ZIndex = Z + 1,
					Parent = line,
				})
				Theme.label(r.text, 12, {
					Position = UDim2.fromScale(0.45, 0),
					Size = UDim2.fromScale(0.3, 1),
					FontFace = Theme.Mono,
					TextXAlignment = Enum.TextXAlignment.Right,
					ZIndex = Z + 1,
					Parent = line,
				})
				local good = r.good
				Theme.label(r.deltaText, 12, {
					Position = UDim2.fromScale(0.75, 0),
					Size = UDim2.new(0.25, -6, 1, 0),
					FontFace = Theme.Mono,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = if good == nil
						then Theme.Colors.TextDim
						elseif good then Theme.Colors.Good
						else Theme.Colors.Bad,
					ZIndex = Z + 1,
					Parent = line,
				})
			end
		end

		local hint = Theme.label(
			"Drag a part onto a slot to fit it (parts add their own slots). Drag it out, double-click or right-click → Remove to take it off, with everything mounted on it.",
			11,
			{
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextColor3 = Theme.Colors.TextDim,
				LayoutOrder = 7,
				ZIndex = Z + 1,
				Parent = content,
			}
		)
		hint.TextTransparency = 0.3
	end

	local panel = {} :: any
	panel.root = root

	function panel.open(_self: ModPanel, weapon: ItemInstance)
		current = weapon
		root.Visible = true
		render()
	end

	function panel.close(_self: ModPanel)
		if current == nil and not root.Visible then
			return
		end
		current = nil
		root.Visible = false
		clear()
		hooks.onClose()
	end

	function panel.isOpen(_self: ModPanel): boolean
		return current ~= nil
	end

	function panel.weapon(_self: ModPanel): ItemInstance?
		return current
	end

	function panel.refresh(self: ModPanel, weapon: ItemInstance?)
		if current == nil then
			return
		end
		if weapon == nil then
			self:close()
			return
		end
		current = weapon
		render()
	end

	function panel.slotAt(_self: ModPanel, position: Vector2): string?
		if current == nil then
			return nil
		end
		for _, s in slotFrames do
			if inside(s.frame, position) then
				return s.path
			end
		end
		return nil
	end

	function panel.highlight(_self: ModPanel, part: ItemInstance?)
		local weapon = current
		for _, s in slotFrames do
			local fits = weapon ~= nil
				and part ~= nil
				and WeaponMods.partAt(weapon, s.path) == nil
				and WeaponMods.canAttachItem(weapon, s.path, part)
			s.frame.BackgroundColor3 = if fits
				then Theme.Colors.Good:Lerp(Theme.Colors.Cell, 0.7)
				else Theme.Colors.Cell
		end
	end

	function panel.contains(_self: ModPanel, position: Vector2): boolean
		return current ~= nil and inside(root, position)
	end

	closeButton.Activated:Connect(function()
		local self: ModPanel = panel
		self:close()
	end)

	return panel :: ModPanel
end

return ModPanel
