--!strict
-- The gunsmith: opened with "Modify" on a weapon (inventory context menu or
-- a double-click), in the hideout and in a raid. Full screen on a dark
-- graphite background:
--   * the big 3D gun (GunsmithView) with a click point on every slot;
--   * the right column: the slot list, or, once a slot is picked, the parts
--     that fit it ("None" first, the fitted part, your own parts, then trader
--     parts with prices in the hideout). Clicking a part previews it;
--   * the bottom stats panel (GunsmithStats): damage-vs-distance graph and
--     stat rows, with A > B comparisons while a change is previewed or carted;
--   * the cart (hideout only): trader parts to buy, their total, and
--     "Buy & install".
-- Every change goes through the server: AttachMod / DetachMod for your own
-- parts (ModOps; a raid adds its own rules there) and BuyMod for trader parts
-- (Trading.buyMod). The client only previews; the server's answer wins.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local GunModel = require(script.Parent.GunModel)
local GunsmithStats = require(script.Parent.GunsmithStats)
local GunsmithView = require(script.Parent.GunsmithView)
local ItemInfo = require(script.Parent.ItemInfo)
local Theme = require(script.Parent.Theme)
local Toast = require(script.Parent.Toast)

type ItemInstance = Types.ItemInstance

-- A free place in one of the player's grids.
export type Spot = { id: string, x: number, y: number, rotated: boolean }

export type Hooks = {
	-- Weapon parts in the player's grids (stash in the hideout; rig, pockets,
	-- backpack and secure container in a raid).
	ownedParts: () -> { Gunsmith.Owned },
	-- A free place for an item of this kind (stash first), or nil.
	freeSpot: (defId: string) -> Spot?,
	-- Marks on hand, if known.
	marks: () -> number?,
	-- Traders are open here (the hideout): show trader parts and the cart.
	trading: boolean,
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
	-- Slot path of the click point under a screen position, if any.
	slotAt: (self: ModPanel, position: Vector2) -> string?,
	-- While dragging a part: tint the click points it can go in (nil = clear).
	highlight: (self: ModPanel, part: ItemInstance?) -> (),
	contains: (self: ModPanel, position: Vector2) -> boolean,
}

local ModPanel = {}

local Z = 20
local PAD = 16
local TOP = 104
local RIGHT_W = 340
local STATS_H = 240
local CART_H = 230
local OPTION_H = 46

local GRAPHITE = Color3.fromRGB(20, 22, 25)
local COLUMN = Color3.fromRGB(26, 28, 32)
local ROW = Color3.fromRGB(32, 35, 39)
local LINE = Color3.fromRGB(50, 54, 60)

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

local function marksText(n: number): string
	local s = tostring(math.floor(n))
	local out = string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return `{out} M`
end

local function shortName(defId: string): string
	local def = Items.get(defId)
	return if def then def.shortName else defId
end

local function slotLabel(path: string): string
	local segments = string.split(path, "/")
	return string.upper(ItemInfo.slotText(segments[#segments]))
end

local function button(text: string, props: Theme.Props): TextButton
	local p: Theme.Props = {
		BackgroundColor3 = ROW,
		Text = text,
		TextSize = 13,
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Text,
		AutoButtonColor = true,
	}
	for k, v in props do
		p[k] = v
	end
	local b = Theme.make("TextButton", p) :: TextButton
	Theme.stroke(b, LINE)
	return b
end

local function clearChildren(frame: Instance)
	for _, child in frame:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
end

function ModPanel.new(parent: Instance, hooks: Hooks): ModPanel
	local root = Theme.make("Frame", {
		Name = "Gunsmith",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = GRAPHITE,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = Z,
		Parent = parent,
	}) :: Frame
	Theme.make("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 200, 205)),
		Parent = root,
	})
	-- Swallows clicks so nothing underneath reacts.
	Theme.make("TextButton", {
		Name = "Blocker",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = Z,
		Parent = root,
	})

	-- Header ------------------------------------------------------------------
	Theme.label("GUNSMITH", 12, {
		Position = UDim2.fromOffset(PAD + 8, TOP - 52),
		Size = UDim2.fromOffset(300, 14),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.TextDim,
		ZIndex = Z + 1,
		Parent = root,
	})
	local title = Theme.label("", 22, {
		Position = UDim2.fromOffset(PAD + 8, TOP - 38),
		Size = UDim2.new(1, -(RIGHT_W + 80), 0, 26),
		FontFace = Theme.FontBold,
		TextColor3 = Theme.Colors.Accent,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = Z + 1,
		Parent = root,
	})
	local warning = Theme.label("", 12, {
		Position = UDim2.fromOffset(PAD + 8, TOP - 10),
		Size = UDim2.new(1, -(RIGHT_W + 80), 0, 14),
		TextColor3 = Theme.Colors.Bad,
		ZIndex = Z + 1,
		Parent = root,
	})
	local closeButton = button("CLOSE", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, TOP - 48),
		Size = UDim2.fromOffset(90, 30),
		ZIndex = Z + 2,
		Parent = root,
	})
	local marksLabel = Theme.label("", 14, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -(PAD + 100), 0, TOP - 44),
		Size = UDim2.fromOffset(200, 22),
		FontFace = Theme.Mono,
		TextXAlignment = Enum.TextXAlignment.Right,
		ZIndex = Z + 1,
		Parent = root,
	})

	-- Gun, stats -----------------------------------------------------------------
	local selected: string? = nil
	local onPick: (path: string) -> () = function(_path: string) end
	local view = GunsmithView.new(root, Z + 1, function(path: string)
		onPick(path)
	end)
	view.root.Position = UDim2.fromOffset(PAD, TOP)
	view.root.Size = UDim2.new(1, -(PAD * 3 + RIGHT_W), 1, -(TOP + STATS_H + PAD * 2))
	local hint = Theme.label("Drag to turn  ·  wheel to zoom  ·  click a point to change that part", 11, {
		Position = UDim2.new(0, PAD + 8, 1, -(STATS_H + PAD * 2 + 16)),
		Size = UDim2.fromOffset(500, 14),
		TextColor3 = Theme.Colors.TextDim,
		ZIndex = Z + 3,
		Parent = root,
	})
	hint.TextTransparency = 0.3
	if not hooks.trading then
		-- In a raid ModOps adds its own rules (alive, weapon not firing or reloading).
		hint.Text ..= "  ·  in a raid: your own parts only, not while firing or reloading"
		hint.Size = UDim2.fromOffset(820, 14)
	end

	local stats = GunsmithStats.new(root, Z + 1)
	stats.root.Position = UDim2.new(0, PAD, 1, -(STATS_H + PAD))
	stats.root.Size = UDim2.new(1, -(PAD * 3 + RIGHT_W), 0, STATS_H)

	-- Right column: list, action, cart ----------------------------------------
	local column = Theme.make("Frame", {
		Name = "Column",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -PAD, 0, TOP),
		Size = UDim2.new(0, RIGHT_W, 1, -(TOP + PAD)),
		BackgroundColor3 = COLUMN,
		BorderSizePixel = 0,
		ZIndex = Z + 1,
		Parent = root,
	}) :: Frame
	Theme.stroke(column, LINE)
	local listTop = 44
	local cartSpace = if hooks.trading then CART_H else 0
	local heading = Theme.label("", 13, {
		Position = UDim2.fromOffset(44, 0),
		Size = UDim2.new(1, -52, 0, 40),
		FontFace = Theme.FontBold,
		TextTruncate = Enum.TextTruncate.AtEnd,
		ZIndex = Z + 2,
		Parent = column,
	})
	local back = button("‹", {
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.fromOffset(30, 28),
		TextSize = 20,
		ZIndex = Z + 3,
		Parent = column,
	})
	local list = Theme.make("ScrollingFrame", {
		Name = "List",
		Position = UDim2.fromOffset(6, listTop),
		Size = UDim2.new(1, -12, 1, -(listTop + 56 + cartSpace)),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = LINE,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ZIndex = Z + 2,
		Parent = column,
	}) :: ScrollingFrame
	Theme.make("UIListLayout", {
		Padding = UDim.new(0, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = list,
	})
	local action = button("", {
		Position = UDim2.new(0, 6, 1, -(50 + cartSpace)),
		Size = UDim2.new(1, -12, 0, 42),
		BackgroundColor3 = Theme.Colors.Accent,
		TextColor3 = Theme.Colors.Background,
		TextSize = 15,
		Visible = false,
		ZIndex = Z + 2,
		Parent = column,
	})

	local cartList: ScrollingFrame? = nil
	local cartTotal: TextLabel? = nil
	local buyButton: TextButton? = nil
	if hooks.trading then
		local box = Theme.make("Frame", {
			Name = "Cart",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 6, 1, -6),
			Size = UDim2.new(1, -12, 0, CART_H - 12),
			BackgroundColor3 = Color3.fromRGB(21, 23, 26),
			BorderSizePixel = 0,
			ZIndex = Z + 2,
			Parent = column,
		}) :: Frame
		Theme.stroke(box, LINE)
		Theme.label("CART", 12, {
			Position = UDim2.fromOffset(10, 6),
			Size = UDim2.fromOffset(100, 16),
			FontFace = Theme.FontBold,
			TextColor3 = Theme.Colors.TextDim,
			ZIndex = Z + 3,
			Parent = box,
		})
		local entries = Theme.make("ScrollingFrame", {
			Name = "Entries",
			Position = UDim2.fromOffset(6, 26),
			Size = UDim2.new(1, -12, 1, -(26 + 76)),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 3,
			ScrollBarImageColor3 = LINE,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ZIndex = Z + 3,
			Parent = box,
		}) :: ScrollingFrame
		Theme.make("UIListLayout", {
			Padding = UDim.new(0, 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = entries,
		})
		cartList = entries
		cartTotal = Theme.label("", 13, {
			Position = UDim2.new(0, 10, 1, -74),
			Size = UDim2.new(1, -20, 0, 18),
			FontFace = Theme.Mono,
			RichText = true,
			ZIndex = Z + 3,
			Parent = box,
		})
		buyButton = button("BUY & INSTALL", {
			Position = UDim2.new(0, 6, 1, -50),
			Size = UDim2.new(1, -12, 0, 42),
			BackgroundColor3 = Theme.Colors.Accent,
			TextColor3 = Theme.Colors.Background,
			TextSize = 15,
			ZIndex = Z + 3,
			Parent = box,
		})
	end

	-- State ------------------------------------------------------------------------
	local current: ItemInstance? = nil
	local preview: Gunsmith.Option? = nil
	local cart: { Gunsmith.CartEntry } = {}
	local offers: { Gunsmith.Offer } = {}
	local traderNames: { [string]: string } = {}
	local busy = false
	local shownKey = ""
	local render: () -> () = function() end

	local function ammoName(id: string?): string
		if id == nil then
			return "-"
		end
		return ItemInfo.displayName(id)
	end

	local function fetchOffers()
		if not hooks.trading then
			return
		end
		task.spawn(function()
			local view = Net.request("GetTraders")
			if type(view) ~= "table" then
				return
			end
			local fresh: { Gunsmith.Offer } = {}
			for _, t in (view :: any).traders do
				traderNames[t.id] = t.name
				for _, o in t.offers do
					local def = Items.get(o.id)
					if
						def ~= nil
						and def.category == "Mod"
						and not o.locked
						and (o.left == nil or o.left > 0)
					then
						table.insert(fresh, { traderId = t.id, id = o.id, price = o.price })
					end
				end
			end
			offers = fresh
			render()
		end)
	end

	-- The build after the cart (and the entries that still fit).
	local function planned(): ItemInstance
		local weapon = current :: ItemInstance
		local build, kept = Gunsmith.applyCart(weapon, cart)
		cart = kept
		return build
	end

	-- What the gun looks like right now: the planned build plus the previewed pick.
	local function shown(base: ItemInstance): ItemInstance
		local p = preview
		local path = selected
		if p == nil or path == nil then
			return base
		end
		if p.kind == "none" then
			return Gunsmith.preview(base, path, nil) or base
		elseif p.kind == "installed" then
			return base
		elseif p.kind == "owned" then
			local item = p.item :: ItemInstance
			local without = WeaponMods.detach(base, path)
			if WeaponMods.canAttachItem(without, path, item) then
				return WeaponMods.attach(without, path, item)
			end
			return base
		end
		return Gunsmith.preview(base, path, p.defId) or base
	end

	local function sameOption(a: Gunsmith.Option?, b: Gunsmith.Option): boolean
		if a == nil or a.kind ~= b.kind then
			return false
		end
		if a.kind == "owned" then
			return (a.item :: ItemInstance).uid == (b.item :: ItemInstance).uid
		end
		return a.defId == b.defId and a.traderId == b.traderId
	end

	local function runAsync(job: () -> ())
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, err = pcall(job)
			if not ok then
				warn(`[Gunsmith] {err}`)
			end
			busy = false
			render()
		end)
	end

	local function report(ok: unknown, message: unknown): boolean
		if ok ~= true then
			Toast.show(if type(message) == "string" then message else "Couldn't do that.", 4)
			return false
		end
		return true
	end

	-- Take the real part at `path` off into a free place. True when the slot is empty after.
	local function takeOff(weapon: ItemInstance, path: string): boolean
		local part = WeaponMods.partAt(weapon, path)
		if part == nil then
			return true
		end
		local spot = hooks.freeSpot(part.defId)
		if spot == nil then
			Toast.show("No free space for the part that comes off.", 4)
			return false
		end
		return report(Net.request("DetachMod", weapon.uid, path, spot.id, spot.x, spot.y, spot.rotated))
	end

	local function apply()
		local weapon = current
		local path = selected
		local p = preview
		if weapon == nil or path == nil or p == nil then
			return
		end
		if p.kind == "trader" then
			cart = Gunsmith.addToCart(cart, {
				path = path,
				defId = p.defId :: string,
				traderId = p.traderId :: string,
				price = p.price :: number,
			})
			preview = nil
			render()
			return
		end
		if p.kind == "none" then
			local inCart = false
			for _, e in cart do
				if e.path == path then
					inCart = true
				end
			end
			if inCart then
				cart = Gunsmith.removeFromCart(cart, path)
				preview = nil
				render()
				return
			end
			runAsync(function()
				if takeOff(weapon, path) then
					preview = nil
				end
			end)
			return
		end
		if p.kind == "owned" then
			local item = p.item :: ItemInstance
			local without = WeaponMods.detach(weapon, path)
			if not WeaponMods.canAttachItem(without, path, item) then
				Toast.show("Buy the parts in the cart first: this one goes on one of them.", 4)
				return
			end
			cart = Gunsmith.removeFromCart(cart, path)
			runAsync(function()
				if takeOff(weapon, path) then
					if report(Net.request("AttachMod", item.uid, p.fromId, weapon.uid, path)) then
						preview = nil
					end
				end
			end)
		end
	end

	local function checkout()
		local weapon = current
		if weapon == nil or #cart == 0 then
			return
		end
		local _, _, affordable = Gunsmith.cartTotal(cart, hooks.marks())
		if not affordable then
			Toast.show("Not enough Marks for the cart.", 4)
			return
		end
		runAsync(function()
			local bought, spent = 0, 0
			for _, e in Gunsmith.cartOrder(cart) do
				local ok, message = Net.request("BuyMod", e.traderId, e.defId, weapon.uid, e.path)
				if not report(ok, message) then
					break
				end
				bought += 1
				spent += e.price
				local left: { Gunsmith.CartEntry } = {}
				for _, other in cart do
					if other.path ~= e.path then
						table.insert(left, other)
					end
				end
				cart = left
			end
			if bought > 0 then
				Toast.show(
					`Bought and fitted {bought} part{if bought == 1 then "" else "s"} for {marksText(spent)}.`,
					4
				)
				preview = nil
			end
			fetchOffers()
		end)
	end

	-- Rows ---------------------------------------------------------------------------
	local function optionRow(option: Gunsmith.Option, order: number)
		local isPreview = sameOption(preview, option)
		local row = Theme.make("TextButton", {
			Name = option.kind,
			Size = UDim2.new(1, -6, 0, OPTION_H),
			BackgroundColor3 = ROW,
			AutoButtonColor = true,
			Text = "",
			LayoutOrder = order,
			ZIndex = Z + 3,
			Parent = list,
		}) :: TextButton
		Theme.stroke(row, if isPreview then Theme.Colors.Accent else LINE, if isPreview then 2 else 1)
		local defId = option.defId
		local def = if defId then Items.get(defId) else nil
		-- Swatch: the item's category colour with its short name, or an X for None.
		local swatch = Theme.make("Frame", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.fromOffset(OPTION_H - 8, OPTION_H - 8),
			BackgroundColor3 = if def
				then Theme.Category[def.category] or ROW
				else Color3.fromRGB(24, 26, 29),
			BorderSizePixel = 0,
			ZIndex = Z + 4,
			Parent = row,
		})
		Theme.label(if def then def.shortName else "✕", if def then 9 else 18, {
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = true,
			TextColor3 = if def then Theme.Colors.Text else Theme.Colors.TextDim,
			ZIndex = Z + 5,
			Parent = swatch,
		})
		local name = if option.kind == "none" then "None" else ItemInfo.displayName(defId)
		Theme.label(name, 13, {
			Position = UDim2.fromOffset(OPTION_H + 4, 5),
			Size = UDim2.new(1, -(OPTION_H + 100), 0, 18),
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = Z + 4,
			Parent = row,
		})
		local sub, tag, tagColor = "", "", Theme.Colors.TextDim
		if option.kind == "none" then
			sub = "Leave the slot empty"
		elseif option.kind == "installed" then
			local inCart = false
			for _, e in cart do
				if e.path == selected then
					inCart = true
				end
			end
			sub = if inCart then "In the cart" else "Fitted now"
			tag, tagColor = if inCart then "CART" else "FITTED", Theme.Colors.Accent
		elseif option.kind == "owned" then
			local where = option.fromId or ""
			sub = `Yours · {where}`
			tag, tagColor = "OWNED", Theme.Colors.Good
		else
			sub = traderNames[option.traderId or ""] or option.traderId or ""
			tag = marksText(option.price or 0)
			tagColor = Theme.Colors.Text
		end
		Theme.label(sub, 11, {
			Position = UDim2.fromOffset(OPTION_H + 4, 24),
			Size = UDim2.new(1, -(OPTION_H + 100), 0, 14),
			TextColor3 = Theme.Colors.TextDim,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = Z + 4,
			Parent = row,
		})
		Theme.label(tag, 11, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -8, 0.5, 0),
			Size = UDim2.fromOffset(90, 16),
			FontFace = if option.kind == "trader" then Theme.Mono else Theme.FontBold,
			TextColor3 = tagColor,
			TextXAlignment = Enum.TextXAlignment.Right,
			ZIndex = Z + 4,
			Parent = row,
		})
		if option.kind == "owned" or option.kind == "installed" then
			-- Owned corner mark.
			Theme.make("Frame", {
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(4, OPTION_H),
				BackgroundColor3 = tagColor,
				BorderSizePixel = 0,
				ZIndex = Z + 5,
				Parent = row,
			})
		end
		row.Activated:Connect(function()
			preview = if isPreview then nil else option
			render()
		end)
	end

	local function slotRow(entry: WeaponMods.SlotEntry, order: number)
		local part = entry.part
		local row = Theme.make("TextButton", {
			Name = entry.path,
			Size = UDim2.new(1, -6, 0, 40),
			BackgroundColor3 = ROW,
			AutoButtonColor = true,
			Text = "",
			LayoutOrder = order,
			ZIndex = Z + 3,
			Parent = list,
		}) :: TextButton
		Theme.stroke(row, LINE)
		local indent = (entry.depth - 1) * 10
		local missing = entry.slot.required and part == nil
		Theme.label(slotLabel(entry.path) .. (if entry.slot.required then " *" else ""), 10, {
			Position = UDim2.fromOffset(10 + indent, 4),
			Size = UDim2.new(1, -(20 + indent), 0, 12),
			FontFace = Theme.FontBold,
			TextColor3 = if missing then Theme.Colors.Bad else Theme.Colors.TextDim,
			ZIndex = Z + 4,
			Parent = row,
		})
		Theme.label(if part then ItemInfo.displayName(part.defId) else "Empty", 13, {
			Position = UDim2.fromOffset(10 + indent, 18),
			Size = UDim2.new(1, -(20 + indent), 0, 18),
			TextColor3 = if part then Theme.Colors.Text else LINE:Lerp(Theme.Colors.TextDim, 0.5),
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = Z + 4,
			Parent = row,
		})
		row.Activated:Connect(function()
			onPick(entry.path)
		end)
	end

	local function renderCart()
		local entries = cartList
		local totalLabel = cartTotal
		local buy = buyButton
		if entries == nil or totalLabel == nil or buy == nil then
			return
		end
		clearChildren(entries)
		for i, e in Gunsmith.cartOrder(cart) do
			local line = Theme.make("Frame", {
				Size = UDim2.new(1, -4, 0, 24),
				BackgroundTransparency = 1,
				LayoutOrder = i,
				ZIndex = Z + 3,
				Parent = entries,
			})
			Theme.label(`{shortName(e.defId)}  ·  {slotLabel(e.path)}`, 12, {
				Position = UDim2.fromOffset(4, 0),
				Size = UDim2.new(1, -120, 1, 0),
				TextTruncate = Enum.TextTruncate.AtEnd,
				ZIndex = Z + 4,
				Parent = line,
			})
			Theme.label(marksText(e.price), 12, {
				Position = UDim2.new(1, -112, 0, 0),
				Size = UDim2.fromOffset(84, 24),
				FontFace = Theme.Mono,
				TextXAlignment = Enum.TextXAlignment.Right,
				ZIndex = Z + 4,
				Parent = line,
			})
			local remove = button("✕", {
				Position = UDim2.new(1, -24, 0, 2),
				Size = UDim2.fromOffset(20, 20),
				TextSize = 11,
				ZIndex = Z + 5,
				Parent = line,
			})
			local path = e.path
			remove.Activated:Connect(function()
				cart = Gunsmith.removeFromCart(cart, path)
				render()
			end)
		end
		if #cart == 0 then
			Theme.label("Trader parts you pick land here.", 11, {
				Size = UDim2.new(1, 0, 0, 20),
				TextColor3 = Theme.Colors.TextDim,
				ZIndex = Z + 4,
				Parent = entries,
			})
		end
		local total, count, affordable = Gunsmith.cartTotal(cart, hooks.marks())
		local color = if affordable then Theme.Colors.Text else Theme.Colors.Bad
		totalLabel.Text =
			`TOTAL  {count} part{if count == 1 then "" else "s"}  <font color="#{color:ToHex()}">{marksText(
				total
			)}</font>`
		local usable = count > 0 and affordable and not busy
		buy.AutoButtonColor = usable
		buy.BackgroundColor3 = if usable then Theme.Colors.Accent else ROW
		buy.TextColor3 = if usable then Theme.Colors.Background else Theme.Colors.TextDim
		buy.Text = if busy then "WORKING..." else "BUY & INSTALL"
	end

	render = function()
		local weapon = current
		if weapon == nil then
			return
		end
		local def = Items.get(weapon.defId)
		title.Text = if def then def.name else weapon.defId
		local marks = hooks.marks()
		marksLabel.Text = if marks ~= nil then marksText(marks) else ""

		local base = planned()
		local build = shown(base)
		local complete, missing = WeaponMods.isComplete(build)
		warning.Text = if not complete and missing ~= nil
			then `Missing a required part ({slotLabel(missing)}): it won't fire.`
			else ""

		-- 3D gun: rebuilt only when the build changes.
		local flat = WeaponMods.flatten(build)
		local keys: { string } = {}
		for path, id in flat do
			table.insert(keys, `{path}={id}`)
		end
		table.sort(keys)
		local key = `{weapon.uid}|{table.concat(keys, ";")}`
		if key ~= shownKey then
			local reframe = string.split(shownKey, "|")[1] ~= weapon.uid
			shownKey = key
			local ok, gun = pcall(GunModel.build, weapon.defId, flat)
			local markers: { GunsmithView.Marker } = {}
			for _, s in WeaponMods.slotTree(build) do
				table.insert(markers, {
					path = s.path,
					filled = s.part ~= nil,
					label = `{slotLabel(s.path)}  ·  {if s.part then shortName(s.part.defId) else "empty"}`,
				})
			end
			view:show(if ok then gun else nil, markers, reframe)
		end
		view:setSelected(selected)

		-- Stats: A (fitted now) > B (planned + preview) when they differ.
		local sheetNow = Gunsmith.sheet(build)
		local changed = build ~= weapon
		local rows = Gunsmith.rows(sheetNow, if changed then Gunsmith.sheet(weapon) else nil, ammoName)
		stats:set(rows, Gunsmith.curves(sheetNow.ammoId, sheetNow.range))

		-- Right column.
		clearChildren(list)
		local path = selected
		if path ~= nil and WeaponMods.partAt(base, path) == nil then
			-- The slot must still exist on the planned build.
			local found = false
			for _, s in WeaponMods.slotTree(base) do
				if s.path == path then
					found = true
				end
			end
			if not found then
				selected, preview, path = nil, nil, nil
				view:setSelected(nil)
			end
		end
		back.Visible = path ~= nil
		if path == nil then
			heading.Position = UDim2.fromOffset(12, 0)
			heading.Text = "PARTS"
			for i, s in WeaponMods.slotTree(base) do
				slotRow(s, i)
			end
			action.Visible = false
		else
			heading.Position = UDim2.fromOffset(44, 0)
			heading.Text = slotLabel(path)
			local options =
				Gunsmith.options(base, path, hooks.ownedParts(), if hooks.trading then offers else {})
			for i, option in options do
				optionRow(option, i)
			end
			local p = preview
			local nothingToRemove = p ~= nil and p.kind == "none" and WeaponMods.partAt(base, path) == nil
			if p == nil or p.kind == "installed" or nothingToRemove then
				action.Visible = false
			else
				action.Visible = true
				local label = if p.kind == "trader"
					then "ADD TO CART"
					elseif p.kind == "none" then "REMOVE PART"
					else "INSTALL"
				if p.kind == "none" then
					for _, e in cart do
						if e.path == path then
							label = "TAKE OUT OF CART"
						end
					end
				end
				action.Text = if busy then "WORKING..." else label
			end
		end
		renderCart()
	end

	onPick = function(path: string)
		if selected == path then
			return
		end
		selected = path
		preview = nil
		render()
	end

	back.Activated:Connect(function()
		selected = nil
		preview = nil
		render()
	end)
	action.Activated:Connect(function()
		if not busy then
			apply()
		end
	end)
	local buy = buyButton
	if buy ~= nil then
		buy.Activated:Connect(function()
			if not busy then
				checkout()
			end
		end)
	end

	local panel = {} :: any
	panel.root = root

	function panel.open(_self: ModPanel, weapon: ItemInstance)
		local sameWeapon = current ~= nil and (current :: ItemInstance).uid == weapon.uid
		current = weapon
		if not sameWeapon then
			selected, preview, cart, shownKey = nil, nil, {}, ""
		end
		root.Visible = true
		view:setActive(true)
		fetchOffers()
		render()
	end

	function panel.close(_self: ModPanel)
		if current == nil and not root.Visible then
			return
		end
		current = nil
		selected, preview, cart, shownKey = nil, nil, {}, ""
		root.Visible = false
		view:setActive(false)
		view:show(nil, {}, true)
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
		return view:markerAt(position)
	end

	function panel.highlight(_self: ModPanel, part: ItemInstance?)
		local weapon = current
		if weapon == nil or part == nil then
			view:setHighlight(nil)
			return
		end
		local fits: { [string]: boolean } = {}
		for _, s in WeaponMods.openSlots(weapon) do
			if WeaponMods.canAttachItem(weapon, s.path, part) then
				fits[s.path] = true
			end
		end
		view:setHighlight(fits)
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
