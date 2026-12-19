--!strict
-- Hideout traders screen (T). Same structure as the loadout screens:
--   header: breadcrumb, trader name, level + reputation bar + Marks
--   left:   numbered trader list with levels
--   middle: BUY / SELL tabs, category chips, a grid of item cards
--   right:  the selected item (image placeholder, four big numbers),
--           amount, total and one big action button (press twice to confirm)
--   footer: key hints
-- Prices shown here come from the shared Trading module; the server decides
-- every trade and answers with the updated trader view.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ItemInfo = require(ReplicatedStorage.Client.ItemInfo)
local Theme = require(ReplicatedStorage.Client.Theme)
local Toast = require(ReplicatedStorage.Client.Toast)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Trading = require(ReplicatedStorage.Shared.Trading)
local TraderStock = require(ReplicatedStorage.Shared.TraderStock)
local Types = require(ReplicatedStorage.Shared.Types)

type ItemInstance = Types.ItemInstance
type GridState = Types.GridState

export type InventoryLike = {
	marks: number,
	containers: { { id: string, title: string, grid: GridState } },
}

export type TradersScreen = {
	root: Frame,
	setVisible: (self: TradersScreen, visible: boolean) -> (),
	isVisible: (self: TradersScreen) -> boolean,
	setInventory: (self: TradersScreen, view: InventoryLike) -> (),
	refresh: (self: TradersScreen) -> (),
}

type Tab = "buy" | "sell"

local TOP = 150
local LEFT_W = 250
local RIGHT_W = 330
local CARD_W, CARD_H = 128, 150

local TradersScreen = {}

TradersScreen.TOGGLE_KEY = Enum.KeyCode.T

-- 1234567 -> "1,234,567"
local function fmt(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local out = s
	while true do
		local nextText, k = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
		out = nextText
		if k == 0 then
			break
		end
	end
	return if n < 0 then "-" .. out else out
end

local function categoryColor(defId: string): Color3
	local def = Items.get(defId)
	return if def then Theme.Category[def.category] or Theme.Colors.PanelLight else Theme.Colors.PanelLight
end

-- Icon placeholder: the category colour with the short name across it.
local function icon(parent: Instance, defId: string, size: UDim2, position: UDim2, textSize: number): Frame
	local def = Items.get(defId)
	local frame = Theme.make("Frame", {
		Name = "Icon",
		Size = size,
		Position = position,
		BackgroundColor3 = categoryColor(defId),
		BorderSizePixel = 0,
		Parent = parent,
	}) :: Frame
	Theme.stroke(frame, Theme.Colors.CellLine)
	Theme.label(if def then string.upper(def.shortName) else defId, textSize, {
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Text,
		TextTransparency = 0.15,
		Parent = frame,
	})
	return frame
end

local function chip(parent: Instance, text: string, order: number, selected: boolean): TextButton
	local button = Theme.make("TextButton", {
		Name = text,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = if selected then Theme.Colors.Accent else Theme.Colors.PanelLight,
		Text = text,
		TextSize = 12,
		FontFace = Theme.FontBold,
		TextColor3 = if selected then Theme.Colors.Background else Theme.Colors.TextDim,
		AutoButtonColor = true,
		LayoutOrder = order,
		Parent = parent,
	}) :: TextButton
	Theme.make(
		"UIPadding",
		{ PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = button }
	)
	Theme.corner(button, 2)
	return button
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIGridLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

function TradersScreen.new(parent: Instance): TradersScreen
	local root = Theme.make("Frame", {
		Name = "Traders",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Colors.Background,
		BackgroundTransparency = 0.02,
		Visible = false,
		ZIndex = 30,
		Parent = parent,
	}) :: Frame
	-- Frees the mouse and swallows clicks meant for the screen below.
	Theme.make("TextButton", {
		Name = "Blocker",
		Modal = true,
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		Parent = root,
	})
	-- Faint warm glow behind the centre, like a lit counter.
	local glow = Theme.make("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.fromScale(0.8, 0.9),
		BackgroundColor3 = Theme.Colors.Accent,
		BackgroundTransparency = 0.9,
		BorderSizePixel = 0,
		Parent = root,
	})
	Theme.make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = glow,
	})

	-- Header ---------------------------------------------------------------
	local crumb = Theme.label("", 12, {
		Position = UDim2.fromOffset(24, 58),
		Size = UDim2.new(1, -48, 0, 14),
		FontFace = Theme.Mono,
		TextColor3 = Theme.Colors.TextDim,
		Parent = root,
	})
	local title = Theme.label("", 30, {
		Position = UDim2.fromOffset(24, 74),
		Size = UDim2.new(0.5, 0, 0, 36),
		FontFace = Theme.FontBold,
		Parent = root,
	})
	local blurb = Theme.label("", 13, {
		Position = UDim2.fromOffset(24, 110),
		Size = UDim2.new(0.5, 0, 0, 16),
		TextColor3 = Theme.Colors.TextDim,
		Parent = root,
	})
	local statusRow = Theme.make("Frame", {
		Name = "Status",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 84),
		Size = UDim2.fromOffset(560, 24),
		BackgroundTransparency = 1,
		Parent = root,
	})
	local levelText = Theme.label("", 15, {
		Size = UDim2.fromOffset(70, 24),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Accent,
		Parent = statusRow,
	})
	local repBack = Theme.make("Frame", {
		Position = UDim2.fromOffset(74, 9),
		Size = UDim2.fromOffset(180, 6),
		BackgroundColor3 = Theme.Colors.Cell,
		BorderSizePixel = 0,
		Parent = statusRow,
	})
	local repFill = Theme.make("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Colors.Accent,
		BorderSizePixel = 0,
		Parent = repBack,
	}) :: Frame
	local repText = Theme.label("", 11, {
		Position = UDim2.fromOffset(264, 0),
		Size = UDim2.fromOffset(150, 24),
		FontFace = Theme.Mono,
		TextColor3 = Theme.Colors.TextDim,
		Parent = statusRow,
	})
	local marksText = Theme.label("", 16, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(160, 24),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Accent,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = statusRow,
	})
	local restockText = Theme.label("", 11, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, 112),
		Size = UDim2.fromOffset(300, 14),
		FontFace = Theme.Mono,
		TextColor3 = Theme.Colors.TextDim,
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = root,
	})
	Theme.make("Frame", {
		Name = "Rule",
		Position = UDim2.fromOffset(24, TOP - 14),
		Size = UDim2.new(1, -48, 0, 1),
		BackgroundColor3 = Theme.Colors.CellLine,
		BorderSizePixel = 0,
		Parent = root,
	})

	-- Left: trader list ----------------------------------------------------
	local list = Theme.make("Frame", {
		Name = "TraderList",
		Position = UDim2.fromOffset(24, TOP),
		Size = UDim2.new(0, LEFT_W, 1, -TOP - 60),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Theme.make(
		"UIListLayout",
		{ Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list }
	)

	-- Middle: tabs, filters, cards ----------------------------------------
	local middle = Theme.make("Frame", {
		Name = "Middle",
		Position = UDim2.fromOffset(24 + LEFT_W + 20, TOP),
		Size = UDim2.new(1, -(24 + LEFT_W + 20) - (RIGHT_W + 44), 1, -TOP - 60),
		BackgroundTransparency = 1,
		Parent = root,
	})
	local tabs = Theme.make("Frame", {
		Name = "Tabs",
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		Parent = middle,
	})
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tabs,
	})
	local filters = Theme.make("Frame", {
		Name = "Filters",
		Position = UDim2.fromOffset(0, 34),
		Size = UDim2.new(1, 0, 0, 26),
		BackgroundTransparency = 1,
		Parent = middle,
	})
	Theme.make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = filters,
	})
	local cards = Theme.make("ScrollingFrame", {
		Name = "Cards",
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.new(1, 0, 1, -70),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Colors.CellLine,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = middle,
	}) :: ScrollingFrame
	Theme.make("UIGridLayout", {
		CellSize = UDim2.fromOffset(CARD_W, CARD_H),
		CellPadding = UDim2.fromOffset(8, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = cards,
	})
	local emptyText = Theme.label("", 14, {
		Position = UDim2.fromOffset(0, 80),
		Size = UDim2.new(1, 0, 0, 20),
		TextColor3 = Theme.Colors.TextDim,
		Visible = false,
		Parent = middle,
	})

	-- Right: selected item --------------------------------------------------
	local detail = Theme.make("Frame", {
		Name = "Detail",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -24, 0, TOP),
		Size = UDim2.new(0, RIGHT_W, 1, -TOP - 60),
		BackgroundColor3 = Theme.Colors.Panel,
		BackgroundTransparency = 0.1,
		BorderSizePixel = 0,
		Parent = root,
	}) :: Frame
	Theme.stroke(detail, Theme.Colors.CellLine)
	Theme.make("UIPadding", {
		PaddingLeft = UDim.new(0, 14),
		PaddingRight = UDim.new(0, 14),
		PaddingTop = UDim.new(0, 14),
		PaddingBottom = UDim.new(0, 14),
		Parent = detail,
	})
	local detailBody = Theme.make("Frame", {
		Name = "Body",
		Size = UDim2.new(1, 0, 1, -150),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	local priceBox = Theme.make("Frame", {
		Name = "PriceBox",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -64),
		Size = UDim2.new(1, 0, 0, 76),
		BackgroundColor3 = Theme.Colors.Background,
		BorderSizePixel = 0,
		Parent = detail,
	})
	Theme.stroke(priceBox, Theme.Colors.CellLine)
	local amountRow = Theme.make("Frame", {
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 0, 24),
		BackgroundTransparency = 1,
		Parent = priceBox,
	}) :: Frame
	local function stepButton(text: string, x: number): TextButton
		local b = Theme.make("TextButton", {
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(if #text > 1 then 44 else 24, 24),
			BackgroundColor3 = Theme.Colors.PanelLight,
			Text = text,
			TextSize = 13,
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.Text,
			Parent = amountRow,
		}) :: TextButton
		Theme.corner(b, 2)
		return b
	end
	local amountLabel = Theme.label("AMOUNT", 11, {
		Size = UDim2.fromOffset(60, 24),
		FontFace = Theme.Mono,
		TextColor3 = Theme.Colors.TextDim,
		Parent = amountRow,
	})
	local minus = stepButton("-", 70)
	local amountText = Theme.label("1", 14, {
		Position = UDim2.fromOffset(98, 0),
		Size = UDim2.fromOffset(50, 24),
		FontFace = Theme.Mono,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = amountRow,
	})
	local plus = stepButton("+", 152)
	local maxButton = stepButton("MAX", 182)
	local totalText = Theme.label("", 20, {
		Position = UDim2.fromOffset(10, 40),
		Size = UDim2.new(1, -20, 0, 28),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Accent,
		Parent = priceBox,
	})
	local action = Theme.make("TextButton", {
		Name = "Action",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = Theme.Colors.Accent,
		Text = "",
		TextSize = 18,
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Background,
		AutoButtonColor = true,
		Parent = detail,
	}) :: TextButton
	Theme.corner(action, 2)

	-- Footer ----------------------------------------------------------------
	local footer = Theme.label(
		"Q / E  trader   ·   B  buy   ·   N  sell   ·   Click a card to select   ·   Enter  confirm   ·   T / Esc  close",
		12,
		{
			Position = UDim2.new(0, 24, 1, -32),
			Size = UDim2.new(1, -48, 0, 16),
			TextColor3 = Theme.Colors.TextDim,
			FontFace = Theme.Mono,
			Parent = root,
		}
	)
	footer.TextTransparency = 0.2

	-- State -----------------------------------------------------------------
	local visible = false
	local view: Trading.View? = nil
	local inventory: InventoryLike? = nil
	local traderIndex = 1
	local tab: Tab = "buy"
	local filter: string? = nil -- category, nil = all
	local selectedOffer: string? = nil -- item id (buy tab)
	local selectedUid: string? = nil -- stash uid (sell tab)
	local amount = 1
	local confirming = false
	local busy = false
	local actionEnabled = false

	local render: () -> ()

	local function currentTrader(): Trading.TraderView?
		local v = view
		if v == nil then
			return nil
		end
		return v.traders[traderIndex]
	end

	local function traderId(): TraderStock.TraderId
		return TraderStock.IDS[traderIndex]
	end

	local function marks(): number
		local v = view
		if v ~= nil then
			return v.marks
		end
		local inv = inventory
		return if inv then inv.marks else 0
	end

	local function stashItems(): { ItemInstance }
		local items: { ItemInstance } = {}
		local inv = inventory
		if inv == nil then
			return items
		end
		for _, c in inv.containers do
			if c.id == "stash" then
				local entries: { Types.GridEntry } = {}
				for _, entry in c.grid.entries do
					table.insert(entries, entry)
				end
				-- Top-left first, the way the stash reads.
				table.sort(entries, function(a: Types.GridEntry, b: Types.GridEntry)
					if a.placement.y ~= b.placement.y then
						return a.placement.y < b.placement.y
					end
					return a.placement.x < b.placement.x
				end)
				for _, entry in entries do
					table.insert(items, entry.item)
				end
			end
		end
		return items
	end

	local function findOffer(id: string?): Trading.OfferView?
		local t = currentTrader()
		if t == nil or id == nil then
			return nil
		end
		for _, o in t.offers do
			if o.id == id then
				return o
			end
		end
		return nil
	end

	local function findStashItem(uid: string?): ItemInstance?
		if uid == nil then
			return nil
		end
		for _, item in stashItems() do
			if item.uid == uid then
				return item
			end
		end
		return nil
	end

	-- Most units of the selected offer the player can take right now.
	local function maxAmount(o: Trading.OfferView): number
		local n = o.maxCount
		if o.left ~= nil then
			n = math.min(n, o.left)
		end
		if o.price > 0 then
			n = math.min(n, math.floor(marks() / o.price))
		end
		return math.max(1, n)
	end

	local function stepOf(o: Trading.OfferView): number
		local def = Items.get(o.id)
		return if def and def.maxStack >= 20 then 10 else 1
	end

	local function setConfirming(v: boolean)
		confirming = v
	end

	local function select(kind: Tab, key: string)
		if kind == "buy" then
			selectedOffer = key
		else
			selectedUid = key
		end
		amount = 1
		setConfirming(false)
		render()
	end

	local function applyResult(ok: unknown, message: unknown, newView: unknown)
		if type(newView) == "table" then
			view = newView :: Trading.View
		end
		if type(message) == "string" then
			Toast.show(message, if ok == true then 3 else 4)
		elseif ok ~= true then
			Toast.show("The trader didn't answer. Try again.", 4)
		end
	end

	local function doAction()
		if busy or not actionEnabled then
			return
		end
		local id = traderId()
		if tab == "buy" then
			local o = findOffer(selectedOffer)
			if o == nil or o.locked then
				return
			end
			if not confirming then
				setConfirming(true)
				render()
				return
			end
			busy = true
			local count = amount
			task.spawn(function()
				local ok, message, newView = Net.request("TraderBuy", id, o.id, count)
				busy = false
				setConfirming(false)
				if ok == true and message == nil then
					Toast.show(`Bought {count} × {ItemInfo.displayName(o.id)}.`, 3)
				end
				applyResult(ok, message, newView)
				amount = 1
				render()
			end)
		else
			local item = findStashItem(selectedUid)
			if item == nil then
				return
			end
			if not confirming then
				setConfirming(true)
				render()
				return
			end
			busy = true
			local uid = item.uid
			task.spawn(function()
				local ok, message, newView = Net.request("TraderSell", id, uid)
				busy = false
				setConfirming(false)
				if ok == true then
					selectedUid = nil
				end
				applyResult(ok, message, newView)
				render()
			end)
		end
		render()
	end

	-- Rendering -------------------------------------------------------------

	local function renderHeader(t: Trading.TraderView)
		crumb.Text = `HIDEOUT  //  TRADERS  //  {string.upper(t.name)}`
		title.Text = string.upper(t.name)
		blurb.Text = t.blurb
		levelText.Text = `LV {t.level}`
		local nextAt = t.nextLevelAt
		if nextAt ~= nil then
			local base = Trading.REP_THRESHOLDS[t.level] or 0
			local fraction = math.clamp((t.spent - base) / math.max(1, nextAt - base), 0, 1)
			repFill.Size = UDim2.fromScale(fraction, 1)
			repText.Text = `{fmt(t.spent)} / {fmt(nextAt)}`
		else
			repFill.Size = UDim2.fromScale(1, 1)
			repText.Text = "MAX LEVEL"
		end
		marksText.Text = `{fmt(marks())} MARKS`
		local minutes = math.ceil(t.restockIn / 60)
		restockText.Text = `RESTOCK IN {minutes} MIN`
	end

	local function renderList()
		clear(list)
		local v = view
		if v == nil then
			return
		end
		for i, t in v.traders do
			local selected = i == traderIndex
			local row = Theme.make("TextButton", {
				Name = t.id,
				Size = UDim2.new(1, 0, 0, 56),
				BackgroundColor3 = if selected then Theme.Colors.PanelLight else Theme.Colors.Panel,
				BackgroundTransparency = if selected then 0 else 0.2,
				Text = "",
				AutoButtonColor = true,
				LayoutOrder = i,
				Parent = list,
			}) :: TextButton
			Theme.stroke(row, if selected then Theme.Colors.Accent else Theme.Colors.CellLine)
			if selected then
				Theme.make("Frame", {
					Size = UDim2.new(0, 3, 1, 0),
					BackgroundColor3 = Theme.Colors.Accent,
					BorderSizePixel = 0,
					Parent = row,
				})
			end
			Theme.label(tostring(i), 20, {
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(20, 56),
				FontFace = Theme.FontBold,
				TextColor3 = if selected then Theme.Colors.Accent else Theme.Colors.TextDim,
				Parent = row,
			})
			Theme.label(string.upper(t.name), 15, {
				Position = UDim2.fromOffset(40, 9),
				Size = UDim2.new(1, -90, 0, 20),
				FontFace = Theme.FontBold,
				Parent = row,
			})
			Theme.label(t.blurb, 11, {
				Position = UDim2.fromOffset(40, 30),
				Size = UDim2.new(1, -90, 0, 16),
				TextColor3 = Theme.Colors.TextDim,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Parent = row,
			})
			Theme.label(`LV {t.level}`, 13, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -10, 0, 9),
				Size = UDim2.fromOffset(44, 20),
				FontFace = Theme.FontBold,
				TextColor3 = Theme.Colors.Accent,
				TextXAlignment = Enum.TextXAlignment.Right,
				Parent = row,
			})
			row.Activated:Connect(function()
				if traderIndex ~= i then
					traderIndex = i
					filter = nil
					selectedOffer = nil
					selectedUid = nil
					setConfirming(false)
					render()
				end
			end)
		end
	end

	local function renderTabs()
		clear(tabs)
		chip(tabs, "BUY", 1, tab == "buy").Activated:Connect(function()
			if tab ~= "buy" then
				tab = "buy"
				filter = nil
				setConfirming(false)
				render()
			end
		end)
		chip(tabs, "SELL", 2, tab == "sell").Activated:Connect(function()
			if tab ~= "sell" then
				tab = "sell"
				filter = nil
				setConfirming(false)
				render()
			end
		end)
	end

	local function renderFilters(categories: { string })
		clear(filters)
		local allChip = chip(filters, "ALL", 0, filter == nil)
		allChip.Size = UDim2.fromOffset(0, 22)
		allChip.Activated:Connect(function()
			filter = nil
			render()
		end)
		for i, category in categories do
			local c = chip(filters, string.upper(category), i, filter == category)
			c.Size = UDim2.fromOffset(0, 22)
			c.Activated:Connect(function()
				filter = category
				render()
			end)
		end
	end

	local function card(order: number, defId: string, selected: boolean, dim: boolean): TextButton
		local def = Items.get(defId)
		local button = Theme.make("TextButton", {
			Name = defId,
			BackgroundColor3 = Theme.Colors.Panel,
			Text = "",
			AutoButtonColor = true,
			LayoutOrder = order,
			Parent = cards,
		}) :: TextButton
		Theme.stroke(
			button,
			if selected then Theme.Colors.Accent else Theme.Colors.CellLine,
			if selected then 2 else 1
		)
		local pic = icon(button, defId, UDim2.new(1, -12, 0, 78), UDim2.fromOffset(6, 6), 14)
		if dim then
			pic.BackgroundTransparency = 0.6
		end
		Theme.label(if def then def.name else defId, 11, {
			Position = UDim2.fromOffset(6, 88),
			Size = UDim2.new(1, -12, 0, 28),
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextTruncate = Enum.TextTruncate.AtEnd,
			TextColor3 = if dim then Theme.Colors.TextDim else Theme.Colors.Text,
			Parent = button,
		})
		return button
	end

	local function priceLine(button: TextButton, text: string, color: Color3)
		Theme.label(text, 13, {
			Position = UDim2.new(0, 6, 1, -24),
			Size = UDim2.new(1, -12, 0, 18),
			FontFace = Theme.FontBold,
			TextColor3 = color,
			Parent = button,
		})
	end

	local function badge(button: TextButton, text: string, color: Color3)
		local b = Theme.label(text, 11, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -9, 0, 9),
			Size = UDim2.fromOffset(0, 16),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 0,
			BackgroundColor3 = color,
			TextColor3 = Theme.Colors.Background,
			FontFace = Theme.FontBold,
			Parent = button,
		})
		Theme.make("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = b })
	end

	local function categoriesOf(ids: { string }): { string }
		local seen: { [string]: boolean } = {}
		local out: { string } = {}
		for _, id in ids do
			local def = Items.get(id)
			if def ~= nil and not seen[def.category] then
				seen[def.category] = true
				table.insert(out, def.category)
			end
		end
		return out
	end

	local function passes(defId: string): boolean
		if filter == nil then
			return true
		end
		local def = Items.get(defId)
		return def ~= nil and def.category == filter
	end

	local function renderBuyCards(t: Trading.TraderView)
		local ids: { string } = {}
		for _, o in t.offers do
			table.insert(ids, o.id)
		end
		renderFilters(categoriesOf(ids))
		local shown = 0
		for i, o in t.offers do
			if passes(o.id) then
				shown += 1
				local soldOut = o.left == 0
				local button = card(i, o.id, selectedOffer == o.id, o.locked or soldOut)
				if o.locked then
					badge(button, `LV {o.level}`, Theme.Colors.Bad)
					priceLine(button, `{fmt(o.price)} Mk`, Theme.Colors.TextDim)
				else
					if soldOut then
						badge(button, "SOLD OUT", Theme.Colors.TextDim)
					elseif o.left ~= nil then
						badge(button, `×{o.left}`, Theme.Colors.Text)
					end
					local afford = o.price <= marks()
					priceLine(
						button,
						`{fmt(o.price)} Mk`,
						if afford then Theme.Colors.Accent else Theme.Colors.Bad
					)
				end
				button.Activated:Connect(function()
					select("buy", o.id)
				end)
			end
		end
		emptyText.Visible = shown == 0
		emptyText.Text = "Nothing on the shelf."
	end

	local function renderSellCards(_t: Trading.TraderView)
		local items = stashItems()
		local ids: { string } = {}
		for _, item in items do
			table.insert(ids, item.defId)
		end
		renderFilters(categoriesOf(ids))
		local id = traderId()
		local shown = 0
		for i, item in items do
			if passes(item.defId) then
				shown += 1
				local price = Trading.sellPrice(id, item)
				local button = card(i, item.defId, selectedUid == item.uid, price == nil)
				if item.stack > 1 then
					badge(button, `×{item.stack}`, Theme.Colors.Text)
				end
				if price ~= nil then
					priceLine(button, `{fmt(price)} Mk`, Theme.Colors.Good)
				else
					priceLine(button, "NOT BUYING", Theme.Colors.TextDim)
				end
				button.Activated:Connect(function()
					select("sell", item.uid)
				end)
			end
		end
		emptyText.Visible = shown == 0
		emptyText.Text = if #items == 0 then "Your stash is empty." else "Nothing in this category."
	end

	local function bigNumber(order: number, label: string, value: string, color: Color3?)
		local cell = Theme.make("Frame", {
			Size = UDim2.new(0.5, -4, 0, 46),
			BackgroundColor3 = Theme.Colors.Background,
			BorderSizePixel = 0,
			LayoutOrder = order,
		})
		Theme.label(value, 18, {
			Position = UDim2.fromOffset(8, 4),
			Size = UDim2.new(1, -16, 0, 22),
			FontFace = Theme.FontBold,
			TextColor3 = color or Theme.Colors.Text,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = cell,
		})
		Theme.label(label, 10, {
			Position = UDim2.fromOffset(8, 27),
			Size = UDim2.new(1, -16, 0, 14),
			FontFace = Theme.Mono,
			TextColor3 = Theme.Colors.TextDim,
			Parent = cell,
		})
		return cell
	end

	local function renderDetail(
		defId: string?,
		numbers: { { string } },
		colors: { Color3? },
		lines: { string }
	)
		clear(detailBody)
		if defId == nil then
			Theme.label("Select an item.", 14, {
				Size = UDim2.new(1, 0, 0, 20),
				TextColor3 = Theme.Colors.TextDim,
				Parent = detailBody,
			})
			return
		end
		local def = Items.get(defId)
		icon(detailBody, defId, UDim2.new(1, 0, 0, 130), UDim2.new(), 26)
		Theme.label(if def then def.name else defId, 16, {
			Position = UDim2.fromOffset(0, 140),
			Size = UDim2.new(1, 0, 0, 22),
			FontFace = Theme.FontBold,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = detailBody,
		})
		Theme.label(if def then string.upper(def.category) else "", 11, {
			Position = UDim2.fromOffset(0, 162),
			Size = UDim2.new(1, 0, 0, 14),
			FontFace = Theme.Mono,
			TextColor3 = Theme.Colors.TextDim,
			Parent = detailBody,
		})
		local grid = Theme.make("Frame", {
			Position = UDim2.fromOffset(0, 184),
			Size = UDim2.new(1, 0, 0, 100),
			BackgroundTransparency = 1,
			Parent = detailBody,
		})
		Theme.make("UIGridLayout", {
			CellSize = UDim2.new(0.5, -4, 0, 46),
			CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = grid,
		})
		for i, pair in numbers do
			bigNumber(i, pair[1], pair[2], colors[i]).Parent = grid
		end
		Theme.label(table.concat(lines, "\n"), 12, {
			Position = UDim2.fromOffset(0, 292),
			Size = UDim2.new(1, 0, 1, -292),
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			TextColor3 = Theme.Colors.TextDim,
			Parent = detailBody,
		})
	end

	local function setAction(text: string, enabled: boolean, warn: boolean)
		actionEnabled = enabled
		action.Text = text
		action.Active = enabled
		action.AutoButtonColor = enabled
		action.BackgroundColor3 = if not enabled
			then Theme.Colors.PanelLight
			elseif warn then Theme.Colors.Bad
			else Theme.Colors.Accent
		action.TextColor3 = if enabled then Theme.Colors.Background else Theme.Colors.TextDim
	end

	local function renderBuyDetail(t: Trading.TraderView)
		local o = findOffer(selectedOffer)
		amountRow.Visible = o ~= nil
		if o == nil then
			renderDetail(nil, {}, {}, {})
			totalText.Text = ""
			setAction("BUY", false, false)
			return
		end
		local def = Items.getOrError(o.id)
		local maxN = maxAmount(o)
		amount = math.clamp(amount, 1, maxN)
		amountText.Text = tostring(amount)
		local stock = if o.left == nil then "NO LIMIT" else tostring(o.left)
		renderDetail(o.id, {
			{ "PRICE / UNIT", fmt(o.price) },
			{ "IN STOCK", stock },
			{ "LEVEL", tostring(o.level) },
			{ "WEIGHT", `{def.weight} kg` },
		}, { Theme.Colors.Accent, nil, if o.locked then Theme.Colors.Bad else nil, nil }, {
			`Size {def.width}×{def.height}`
				.. (if def.maxStack > 1 then `  ·  stacks to {def.maxStack}` else ""),
			if o.locked
				then `Needs {t.name} level {o.level}. Spend Marks here to raise it.`
				else "Goes into the first free spot in your stash.",
		})
		local total = o.price * amount
		totalText.Text = `TOTAL  {fmt(total)} Mk`
		totalText.TextColor3 = if total <= marks() then Theme.Colors.Accent else Theme.Colors.Bad
		if o.locked then
			setAction(`LOCKED · LV {o.level}`, false, false)
		elseif o.left == 0 then
			setAction("SOLD OUT", false, false)
		elseif total > marks() then
			setAction("NOT ENOUGH MARKS", false, false)
		elseif busy then
			setAction("...", false, false)
		elseif confirming then
			setAction(`CONFIRM · {fmt(total)} Mk`, true, true)
		else
			setAction(if amount > 1 then `BUY ×{amount}` else "BUY", true, false)
		end
	end

	local function renderSellDetail(_t: Trading.TraderView)
		amountRow.Visible = false
		local item = findStashItem(selectedUid)
		if item == nil then
			selectedUid = nil
			renderDetail(nil, {}, {}, {})
			totalText.Text = ""
			setAction("SELL", false, false)
			return
		end
		local def = Items.get(item.defId)
		local price, reason = Trading.sellPrice(traderId(), item)
		local condition = math.floor(Trading.condition(item) * 100 + 0.5)
		local lines: { string } = {}
		if item.mods ~= nil and next(item.mods) ~= nil then
			table.insert(lines, "Installed parts are sold with it.")
		end
		if item.foundInRaid then
			table.insert(lines, "Found in raid.")
		end
		if price == nil and reason ~= nil then
			table.insert(lines, reason)
		end
		renderDetail(item.defId, {
			{ "OFFER", if price then fmt(price) else "-" },
			{ "CONDITION", `{condition}%` },
			{ "AMOUNT", tostring(item.stack) },
			{ "WEIGHT", if def then `{def.weight * item.stack} kg` else "-" },
		}, { if price then Theme.Colors.Good else Theme.Colors.Bad, nil, nil, nil }, lines)
		totalText.Text = if price then `YOU GET  {fmt(price)} Mk` else "NOT BUYING"
		totalText.TextColor3 = if price then Theme.Colors.Good else Theme.Colors.TextDim
		if price == nil then
			setAction("NOT BUYING", false, false)
		elseif busy then
			setAction("...", false, false)
		elseif confirming then
			setAction(`CONFIRM SALE · {fmt(price)} Mk`, true, true)
		else
			setAction("SELL", true, false)
		end
	end

	function render()
		if not visible then
			return
		end
		local t = currentTrader()
		clear(cards)
		if t == nil then
			crumb.Text = "HIDEOUT  //  TRADERS"
			title.Text = "TRADERS"
			blurb.Text = "Loading..."
			return
		end
		renderHeader(t)
		renderList()
		renderTabs()
		if tab == "buy" then
			renderBuyCards(t)
			renderBuyDetail(t)
		else
			renderSellCards(t)
			renderSellDetail(t)
		end
	end

	-- Input -------------------------------------------------------------------

	action.Activated:Connect(doAction)
	minus.Activated:Connect(function()
		local o = findOffer(selectedOffer)
		if o ~= nil then
			amount = math.max(1, amount - stepOf(o))
			setConfirming(false)
			render()
		end
	end)
	plus.Activated:Connect(function()
		local o = findOffer(selectedOffer)
		if o ~= nil then
			amount = math.min(
				maxAmount(o),
				if amount == 1 and stepOf(o) > 1 then stepOf(o) else amount + stepOf(o)
			)
			setConfirming(false)
			render()
		end
	end)
	maxButton.Activated:Connect(function()
		local o = findOffer(selectedOffer)
		if o ~= nil then
			amount = maxAmount(o)
			setConfirming(false)
			render()
		end
	end)
	amountLabel.Text = "AMOUNT"

	local function cycleTrader(delta: number)
		local n = #TraderStock.IDS
		traderIndex = ((traderIndex - 1 + delta) % n) + 1
		filter = nil
		selectedOffer = nil
		selectedUid = nil
		setConfirming(false)
		render()
	end

	local screen = {}
	screen.root = root

	function screen.refresh(_self: TradersScreen)
		task.spawn(function()
			local v = Net.request("GetTraders")
			if type(v) == "table" then
				view = v :: Trading.View
				render()
			end
		end)
	end

	function screen.setVisible(self: TradersScreen, v: boolean)
		visible = v
		root.Visible = v
		setConfirming(false)
		if v then
			render()
			self:refresh()
		end
	end

	function screen.isVisible(_self: TradersScreen): boolean
		return visible
	end

	function screen.setInventory(_self: TradersScreen, inv: InventoryLike)
		inventory = inv
		local v = view
		if v ~= nil then
			v.marks = inv.marks
		end
		render()
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if not visible or processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Q then
			cycleTrader(-1)
		elseif key == Enum.KeyCode.E then
			cycleTrader(1)
		elseif key == Enum.KeyCode.B and tab ~= "buy" then
			tab = "buy"
			filter = nil
			setConfirming(false)
			render()
		elseif key == Enum.KeyCode.N and tab ~= "sell" then
			tab = "sell"
			filter = nil
			setConfirming(false)
			render()
		elseif key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
			doAction()
		end
	end)

	return (screen :: any) :: TradersScreen
end

return TradersScreen
