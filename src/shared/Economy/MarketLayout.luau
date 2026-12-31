--!strict
-- The market page of the lobby. Browse: the kinds of things on the left, and
-- one wide table of what players offer. My offers: what you have up for sale.
-- Add offer: what can be sold from your stash, its price and what that brings.
local Inventory = require("../Inventory")
local InventoryLayout = require("../Menu/InventoryLayout")
local Items = require("../Items")
local Lately = require("./Lately")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local Market = require("./Market")
local Money = require("./Money")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")
local TraderShelf = require("./TraderShelf")

export type Tab = "browse" | "mine" | "add"

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	unix: number,
	me: number, -- user id
	level: number,
	fee: number?, -- what the hideout leaves of the fee
	stash: Items.Item?,
	news: { string },
	tab: Tab,

	shelf: string, -- the open one
	counts: { [string]: number }, -- offers on each shelf, as far as they are known
	found: Market.Found?, -- nil while it loads
	only: string?, -- one kind of thing from the shelf
	sort: Market.Sort,
	down: boolean, -- the most first
	afford: boolean, -- nothing dearer than what you have
	people: boolean, -- nothing from traders
	kindsFrom: number, -- how many kinds are scrolled away
	sure: string?, -- the offer whose Purchase button was clicked once

	mine: { Market.Mine },

	pick: string?, -- uid of what is about to be sold
	count: number, -- how much of the stack
	price: number, -- for all of that
	sellPage: number,
	lately: Lately.Seen?, -- what that sold for between players
	others: { Market.Row }?, -- the best offers of the same kind of thing
}

-- The part of the page where the wheel goes through the kinds of things.
export type Kinds = { x: number, y: number, w: number, h: number, most: number, step: number }

local MarketLayout = {}

local TREE, START = 320, 340 -- how wide the kinds are, and where the table starts
local TABLE, OFFERS = 1508, 1848 -- how wide both tables are at 1920; on a wide screen their columns move apart
local TITLES, FOOT = 40, 44 -- how high: the strip over a table, and what is under it
local SHELF, KIND = 46, 34 -- one line of the kinds
local LINES, TILE = 6, 193 -- lines of tiles, and how wide one is about
local SALE_W, BESIDE = 648, 40
local NUDGES = { -0.25, -0.05, 0.05, 0.25 }
local CHART = 74 -- how high the days are, under your price
local OTHERS = 5 -- shown under your price

local function nameOf(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

-- How many there are, or how good it still is.
local function state(item: Items.Item): string
	local def = Items.get(item.id)
	if def and def.gun then
		return `{math.floor(item.durability or 100)} %`
	elseif def and def.stack > 1 then
		return `× {Sheet.number(Inventory.count(item))}`
	end
	return InventoryLayout.note(item)
end

local function shareOf(price: number, value: number): (string, Look.Words)
	local by = math.floor((price / value - 1) * 100 + 0.5)
	return if by > 0 then `+{Sheet.number(by)} %` elseif by < 0 then `−{-by} %` else "Same",
		{ colour = if by < 0 then Look.good elseif by > 0 then Look.amber else Look.dim, align = "right" }
end

-- A picture and a name at the start of a row.
local function thing(
	sheet: Sheet.Sheet,
	area: Page.Area,
	x: number,
	y: number,
	w: number,
	h: number,
	item: Items.Item
)
	local px = area.px
	local pictureW, pad = px(98), px(4)
	Page.thing(sheet, area, x, y + pad, pictureW, h - pad * 2 - 1, item.id, nil, Shown.of(item))
	Look.lookup(sheet, x, y + pad, pictureW, h - pad * 2 - 1, item.id)
	Page.fit(
		sheet,
		x + pictureW + px(16),
		y,
		w - pictureW - px(16),
		h,
		area.s,
		nameOf(item.id),
		{ bold = true }
	)
end

-- Too low a level: they may look, and see what they will be able to buy.
local function locked(view: View): boolean
	return view.level < Market.LEVEL
end

-- In the strip along the top.
local function tabs(sheet: Sheet.Sheet, area: Page.Area, view: View)
	if locked(view) then
		Page.chips(
			sheet,
			area.x,
			area.s,
			"Market",
			{ { text = "Browse", action = { name = "tab", arg = "browse" } } },
			1
		)
		local x = area.x + math.ceil(Look.width("Market", 34, area.s)) + area.px(210)
		local y = math.floor((Look.NAV - Look.body * 1.2) / 2 * area.s)
		local says = `You are level {view.level}. Buying and selling opens at level {Market.LEVEL}`
		Look.words(sheet, x, y, area.px(900), area.s, says, { colour = Look.amber })
		return
	end
	local names: { Tab } = { "browse", "mine", "add" }
	Page.chips(sheet, area.x, area.s, "Market", {
		{ text = "Browse", action = { name = "tab", arg = "browse" } },
		{
			text = `My offers  {#view.mine} / {Market.places(view.level)}`,
			action = { name = "tab", arg = "mine" },
		},
		{ text = "Add offer", action = { name = "tab", arg = "add" } },
	}, table.find(names, view.tab) or 1)
end

-- Where columns start on a table of this width, and where they start when they end
-- at their right side. Both are given as at 1920.
local function spread(
	area: Page.Area,
	w: number,
	usual: number
): ((number) -> number, (number, number) -> number)
	local px = area.px
	local k = w / px(usual)
	return function(from: number): number
		return math.floor(px(from) * k)
	end, function(from: number, wide: number): number
		return math.floor(px(from + wide) * k) - px(wide)
	end
end

-- Every sort of thing with how many offers there are, and the kinds of things
-- of the open one under it.
local function tree(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number): Kinds?
	local s, px = area.s, area.px
	local x, w = area.x, px(TREE)
	local counts = if view.found then view.found.kinds else {}
	local ids: { string } = {}
	for id in counts do
		table.insert(ids, id)
	end
	if view.only and counts[view.only] == nil then
		table.insert(ids, view.only) -- the last one was just sold
	end
	table.sort(ids, function(a: string, b: string): boolean
		return nameOf(a) < nameOf(b)
	end)
	local shelfH, kindH = px(SHELF), px(KIND)
	local room = area.bottom - y - #Market.SHELVES * (shelfH + px(4)) - px(6)
	local fits = math.max(1, room // kindH)
	local from = math.clamp(view.kindsFrom, 0, math.max(0, #ids - fits))
	local kinds: Kinds? = nil
	for _, shelf in Market.SHELVES do
		local open = shelf.id == view.shelf
		local count = view.counts[shelf.id]
		if open and view.found then
			count = 0
			for _, each in counts do
				count += each
			end
		end
		Look.choice(sheet, x, y, w, shelfH, s, open and view.only == nil, { name = "shelf", arg = shelf.id })
		Page.word(sheet, x + px(20), y, w - px(100), shelfH, s, shelf.name, { bold = open })
		if count then
			Page.word(sheet, x + w - px(90), y, px(74), shelfH, s, Sheet.number(count), {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		end
		y += shelfH + px(4)
		if not open or #ids == 0 then
			continue
		end
		local shown = math.min(#ids, fits)
		if #ids > fits then
			kinds = { x = x, y = y, w = w, h = shown * kindH, most = #ids - fits, step = kindH }
			Look.scroll(sheet, x + px(6), y, shown * kindH, s, #ids * kindH, from * kindH)
		end
		for i = from + 1, from + shown do
			local id = ids[i]
			local on = id == view.only
			local def = Items.get(id)
			local left, wide = x + px(34), w - px(100)
			local text = nameOf(id)
			if def and Look.width(text, Look.small, s) > wide then
				text = def.short
			end
			table.insert(
				sheet,
				{
					x = x + px(20),
					y = y,
					w = w - px(20),
					h = kindH,
					fill = if on then Look.line else Look.cell,
					fade = if on then 0.25 else 1,
					over = if on then nil else Look.cell,
					action = { name = "only", arg = if on then nil else id },
				} :: Sheet.Element
			)
			Page.fit(sheet, left, y, wide, kindH, s, text, {
				size = Look.small,
				bold = on,
				colour = if on then Look.text else Look.dim,
			})
			Page.word(sheet, x + w - px(70), y, px(54), kindH, s, Sheet.number(counts[id] or 0), {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
			y += kindH
		end
		y += px(6)
	end
	return kinds
end

local function browse(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number): Kinds?
	local s, px = area.s, area.px
	local kinds = tree(sheet, area, view, y)
	local x = area.x + px(START)
	local w = area.x + area.w - x
	local money = Money.has(view.stash :: Items.Item)

	local from, ends = spread(area, w, TABLE)
	local function title(
		at: number,
		wide: number,
		text: string,
		align: "left" | "right",
		sort: Market.Sort?
	): Page.Title
		local on = sort ~= nil and sort == view.sort
		return {
			at = if align == "right" then ends(at, wide) else from(at),
			w = px(wide),
			text = text,
			align = align,
			order = if on then (if view.down then "down" else "up") else nil,
			action = if sort then { name = "sort", arg = sort } else nil,
		}
	end
	local titles = px(TITLES)
	Page.titles(sheet, area, x, y, w, titles, {
		title(16, 180, "Seller", "left"),
		title(206, 460, "Item", "left"),
		title(690, 120, "State", "left"),
		title(800, 150, "Price", "right", "price"),
		title(980, 110, "Costs new", "right"),
		title(1106, 104, "Against new", "right", "worth"),
		title(1240, 86, "Time left", "right", "till"),
	})
	y += titles
	local foot = area.bottom - px(FOOT)
	local h = (foot - px(8) - y) // Market.ROWS
	for i = 1, Market.ROWS do
		Page.row(sheet, x, y + (i - 1) * h, w, h, i % 2 == 1)
	end
	-- Beside how many there are.
	local box, tick = px(26), x + px(170)
	for _, each in
		{
			{ name = "afford", on = view.afford, text = "Only what I can afford" },
			{ name = "people", on = view.people, text = "Only from players" },
		}
	do
		local wide = px(70) + math.ceil(Look.width(each.text, Look.body, s))
		table.insert(
			sheet,
			{
				x = tick,
				y = foot,
				w = wide,
				h = px(FOOT),
				fill = Look.cell,
				fade = 1,
				over = Look.cell,
				action = { name = each.name, arg = not each.on },
			} :: Sheet.Element
		)
		Page.tick(sheet, area, tick + px(12), foot + (px(FOOT) - box) // 2, box, each.on)
		Page.word(sheet, tick + px(52), foot, wide - px(52), px(FOOT), s, each.text)
		tick += wide + px(20)
	end
	local found = view.found
	if found == nil or #found.rows == 0 then
		local why = if found == nil
			then "Looking"
			elseif view.afford and next(found.kinds) then "There is nothing here that you can afford"
			elseif view.only then "Nobody sells this right now"
			else "Nobody sells any of these right now"
		-- On a row of its own, so no line goes through it.
		local middle = y + (Market.ROWS // 2 - 1) * h
		Page.word(sheet, x, middle, w, h, s, why, { size = Look.head, colour = Look.dim, align = "middle" })
		return kinds
	end
	for i, each in found.rows do
		local top = y + (i - 1) * h
		local count = Inventory.count(each.item)
		local own, can = each.seller == view.me, money >= each.price
		local value = Market.value(each.item)
		if own then
			Sheet.box(sheet, x, top, px(5), h - 1, Look.bone)
		end
		Page.fit(sheet, x + px(16), top, px(180), h, s, if own then "You" else each.name, {
			colour = if own or each.seller == TraderShelf.SELLER then Look.text else Look.dim,
			bold = own,
		})
		thing(sheet, area, x + from(206), top, from(676) - from(206), h, each.item)
		Page.word(sheet, x + from(690), top, px(120), h, s, state(each.item))
		local price: Look.Words = {
			size = Look.head,
			bold = true,
			align = "right",
			colour = if can or own then Look.text else Look.bad,
		}
		if count > 1 then
			local up = (h - px(56)) // 2
			Look.words(sheet, x + ends(800, 150), top + up, px(150), s, Sheet.number(each.price), price)
			local one = each.price / count
			local text = if one < 10
				then string.format("%.1f each", one)
				else `{Sheet.number(one + 0.5)} each`
			Look.words(sheet, x + ends(800, 150), top + up + px(31), px(150), s, text, {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		else
			Page.word(sheet, x + ends(800, 150), top, px(150), h, s, Sheet.number(each.price), price)
		end
		Page.word(sheet, x + ends(960, 130), top, px(130), h, s, Sheet.number(value), {
			colour = Look.dim,
			align = "right",
		})
		local share, how = shareOf(each.price, value)
		Page.word(sheet, x + ends(1106, 104), top, px(104), h, s, share, how)
		Page.word(sheet, x + ends(1210, 116), top, px(116), h, s, Page.time(each.till - view.unix), {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
		local sure = view.sure == each.id
		local buttonW, buttonH = px(150), math.min(h - px(12), px(48))
		local left = x + w - buttonW - px(10)
		if own then
			Page.word(sheet, left, top, buttonW, h, s, "Your offer", { colour = Look.dim, align = "middle" })
		else
			Look.button(sheet, left, top + (h - buttonH) // 2, buttonW, buttonH, s, {
				text = if locked(view)
					then `Level {Market.LEVEL}`
					elseif sure then "Yes, buy it"
					else "Purchase",
				main = sure,
				middle = true,
				action = if can and not locked(view)
					then { name = "buy", arg = { id = each.id, price = each.price } }
					else nil,
			})
		end
	end
	Page.word(
		sheet,
		x,
		foot,
		px(160),
		px(FOOT),
		s,
		`{Sheet.number(found.count)} {if found.count == 1 then "offer" else "offers"}`,
		{
			size = Look.small,
			colour = Look.dim,
		}
	)
	Page.pager(sheet, area, x + w, foot, found.page, found.pages, "page")
	return kinds
end

local function mine(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number)
	local s, px = area.s, area.px
	local x, w = area.x, area.w
	local from, ends = spread(area, w, OFFERS)
	local function title(at: number, wide: number, text: string, align: "left" | "right"): Page.Title
		return {
			at = if align == "right" then ends(at, wide) else from(at),
			w = px(wide),
			text = text,
			align = align,
		}
	end
	Page.titles(sheet, area, x, y, w, px(TITLES), {
		title(16, 500, "Item", "left"),
		title(690, 140, "State", "left"),
		title(850, 170, "Price", "right"),
		title(1030, 150, "Costs new", "right"),
		title(1190, 150, "Against new", "right"),
		title(1350, 130, "Fee paid", "right"),
		title(1490, 160, "Time left", "right"),
	})
	y += px(TITLES)
	local places = Market.places(view.level)
	local all = Market.PLACES[1].places
	local notes = px(130)
	local h = math.min(px(80), (area.bottom - notes - y) // math.max(all, #view.mine))
	local buttonW, buttonH = px(170), math.min(h - px(12), px(50))
	local total = 0
	for i = 1, math.max(all, #view.mine) do
		local own = view.mine[i]
		Page.row(sheet, x, y, w, h, i % 2 == 1)
		local left, top = x + w - buttonW - px(10), y + (h - buttonH) // 2
		if own then
			local value = Market.value(own.item)
			total += own.price
			thing(sheet, area, x + px(16), y, from(666), h, own.item)
			Page.word(sheet, x + from(690), y, px(140), h, s, state(own.item))
			Page.word(sheet, x + ends(850, 170), y, px(170), h, s, Sheet.number(own.price), {
				size = Look.head,
				bold = true,
				align = "right",
			})
			Page.word(sheet, x + ends(1030, 150), y, px(150), h, s, Sheet.number(value), {
				colour = Look.dim,
				align = "right",
			})
			local share, how = shareOf(own.price, value)
			Page.word(sheet, x + ends(1190, 150), y, px(150), h, s, share, how)
			if own.fee then
				Page.word(sheet, x + ends(1350, 130), y, px(130), h, s, Sheet.number(own.fee), {
					colour = Look.dim,
					align = "right",
				})
			end
			Page.word(sheet, x + ends(1490, 160), y, px(160), h, s, Page.time(own.till - view.unix), {
				align = "right",
			})
			Look.button(sheet, left, top, buttonW, buttonH, s, {
				text = "Take back",
				middle = true,
				action = { name = "close", arg = own.id },
			})
		elseif i <= places then
			Page.word(sheet, x + px(16), y, px(600), h, s, "Free place", { colour = Look.dim })
			if i == #view.mine + 1 then
				Look.button(sheet, left, top, buttonW, buttonH, s, {
					text = "Add offer",
					middle = true,
					action = { name = "tab", arg = "add" },
				})
			end
		else
			local level = 0
			for _, step in Market.PLACES do
				level = if step.places >= i then step.level else level
			end
			Page.word(sheet, x + px(16), y, px(600), h, s, `Opens at level {level}`, {
				colour = Look.dim,
				fade = 0.35,
			})
		end
		y += h
	end
	y += px(16)
	if #view.mine > 0 then
		Look.words(sheet, x + w - px(700), y, px(700), s, `{Sheet.number(total)} Marks if everything sells`, {
			size = Look.head,
			bold = true,
			align = "right",
		})
	end
	for _, text in
		{
			"What was sold brings its Marks into your stash by itself, also while you're away.",
			`An offer stays for {Market.LASTS // 3600} hours. If nobody wants it, the thing comes back to you.`,
			"The fee is not paid back.",
		}
	do
		y = Look.words(sheet, x, y, px(1100), s, text, { size = Look.small, colour = Look.dim }) + px(4)
	end
end

local function tiles(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number)
	local s, px = area.s, area.px
	local x, w = area.x, area.w - px(SALE_W + BESIDE)
	local columns = math.max(1, math.floor(w / px(TILE)))
	local list = Market.sellable(view.stash :: Items.Item)
	y = Look.heading(sheet, x, y, w, s, "What you can sell", "Found in a raid and now in your stash")
	local each = columns * LINES
	local pages = math.max(1, math.ceil(#list / each))
	local page = math.clamp(view.sellPage, 1, pages)
	local foot = area.bottom - px(FOOT)
	local cellW, cellH = w // columns, (foot - px(10) - y) // LINES
	for i = 1, each do
		local item = list[(page - 1) * each + i]
		local left, top = x + (i - 1) % columns * cellW, y + (i - 1) // columns * cellH
		table.insert(
			sheet,
			{
				x = left,
				y = top,
				w = cellW,
				h = cellH,
				fill = if item and item.uid == view.pick then Look.bone else Look.panel,
				fade = if item and item.uid == view.pick then nil else 0.12,
				line = Look.line,
				over = if item then Look.bone else nil,
				action = if item then { name = "pick", arg = item.uid } else nil,
			} :: Sheet.Element
		)
		local def = item and Items.get(item.id)
		if item and def then
			local edge = math.max(2, px(4))
			Look.tile(sheet, left + edge, top + edge, cellW - edge * 2, cellH - edge * 2, s, {
				picture = item.id,
				gun = Shown.of(item),
				sort = LootRoll.sort(def),
				name = def.short,
				apart = true,
				note = state(item),
			})
		end
	end
	if #list == 0 then
		local top = y + cellH * (LINES // 2 - 1)
		-- Over the empty cells, so no line goes through it.
		Look.surface(sheet, x + cellW, top + px(20), cellW * (columns - 2), cellH - px(40))
		Page.word(
			sheet,
			x + cellW,
			top,
			cellW * (columns - 2),
			cellH,
			s,
			"Nothing in your stash was found in a raid",
			{
				colour = Look.dim,
				align = "middle",
			}
		)
	end
	Page.pager(sheet, area, x + w, foot, page, pages, "sellPage")
end

-- What the same thing sold for, day by day. `value` is what one like it costs new.
local function sold(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	x: number,
	y: number,
	w: number,
	value: number
): number
	local s, px = area.s, area.px
	local lately = view.lately
	y = Look.heading(
		sheet,
		x,
		y,
		w,
		s,
		"Sold lately",
		if lately then `{lately.count} in {Lately.DAYS} days, for one` else nil
	)
	if lately == nil then
		return Look.words(sheet, x, y, w, s, "Nobody bought one in the last days", { colour = Look.dim })
	end
	local function marks(share: number): string
		return Sheet.number(math.max(1, math.floor(share * value + 0.5)))
	end
	local h = px(CHART)
	Look.surface(sheet, x, y, w, h)
	local side = px(210)
	local gap, pad = px(4), px(10)
	local wide = (w - side - pad * 2 + gap) // Lately.DAYS - gap
	for i, share in lately.days do
		local tall = math.max(px(3), math.floor((h - pad * 2) * share / lately.high))
		local today = i == Lately.DAYS
		Sheet.box(
			sheet,
			x + pad + (i - 1) * (wide + gap),
			y + h - pad - tall,
			wide,
			tall,
			if share == 0 then Look.line elseif today then Look.bone else Look.dim
		)
	end
	local left = x + w - side
	Look.words(sheet, left, y + px(8), side - px(14), s, marks(lately.mean), {
		size = 30,
		bold = true,
		align = "right",
	})
	Look.words(sheet, left, y + px(43), side - px(14), s, `{marks(lately.low)} to {marks(lately.high)}`, {
		size = Look.small,
		colour = Look.dim,
		align = "right",
	})
	return y + h
end

-- The best offers of the same thing, to know what to ask.
local function others(sheet: Sheet.Sheet, area: Page.Area, view: View, x: number, y: number, w: number)
	local s, px = area.s, area.px
	y = Look.heading(sheet, x, y, w, s, "On sale now", "For one")
	local list = view.others
	if list == nil or #list == 0 then
		Look.words(sheet, x, y, w, s, if list then "Nobody else sells this right now" else "Looking", {
			colour = Look.dim,
		})
		return
	end
	local h = px(40)
	for i, row in list do
		if i > OTHERS or y + h > area.bottom then
			break
		end
		Page.row(sheet, x, y, w, h, i % 2 == 1)
		Page.fit(sheet, x + px(14), y, px(230), h, s, if row.seller == view.me then "You" else row.name, {
			colour = Look.dim,
		})
		Page.word(sheet, x + px(260), y, px(140), h, s, state(row.item))
		Page.word(
			sheet,
			x + w - px(214),
			y,
			px(200),
			h,
			s,
			Sheet.number(row.price / Inventory.count(row.item) + 0.5),
			{
				bold = true,
				align = "right",
			}
		)
		y += h
	end
end

local function sale(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number)
	local s, px = area.s, area.px
	local w = px(SALE_W)
	local x = area.x + area.w - w
	local stash = view.stash :: Items.Item
	local spot = if view.pick then Inventory.find(stash, view.pick) else nil
	local full = #view.mine >= Market.places(view.level)
	y = Look.heading(
		sheet,
		x,
		y,
		w,
		s,
		"Your offer",
		`{#view.mine} of {Market.places(view.level)} places taken`
	)
	if spot == nil then
		local h = area.bottom - px(FOOT + 10) - y
		Look.surface(sheet, x, y, w, h)
		Page.word(sheet, x, y, w, h, s, "Pick something on the left to sell it", {
			colour = Look.dim,
			align = "middle",
		})
		return
	end
	local item = spot.item
	local all = Inventory.count(item)
	local count = math.clamp(view.count, 1, all)
	local value = math.max(1, math.floor(Market.value(item) * count / all))
	local fee = Market.fee(view.price, value, view.fee)
	local pad = px(18)
	local inner = w - pad * 2
	local h = px(if all > 1 then 574 else 456)
	Look.surface(sheet, x, y, w, h)
	local under = y + h
	local left, gap = x + pad, px(8)
	y += pad

	Page.thing(sheet, area, left, y, px(230), px(126), item.id, nil, Shown.of(item))
	local textX, room = left + px(250), inner - px(250)
	local lines, letters = Look.name(nameOf(item.id), room, Look.head * s)
	local at = y
	for _, line in lines do
		at = Look.words(sheet, textX, at, room, s, line, { size = letters / s, bold = true })
	end
	at = Look.words(sheet, textX, at + px(4), room, s, state(item), { colour = Look.dim })
	y += px(126) + px(18)

	-- A number between buttons that change it.
	local buttonW, buttonH = px(92), px(54)
	local function stepper(
		text: string,
		name: string,
		steps: { { text: string, arg: number, off: boolean? } }
	)
		for i, step in steps do
			local right = i > #steps // 2
			local bx = if right
				then left + inner - (#steps - i + 1) * buttonW - (#steps - i) * gap
				else left + (i - 1) * (buttonW + gap)
			Look.button(sheet, bx, y, buttonW, buttonH, s, {
				text = step.text,
				middle = true,
				action = if step.off then nil else { name = name, arg = step.arg },
			})
		end
		local side = (#steps // 2) * (buttonW + gap)
		Page.fit(sheet, left + side, y, inner - side * 2, buttonH, s, text, {
			size = 34,
			bold = true,
			align = "middle",
		})
		y += buttonH
	end
	if all > 1 then
		stepper(`{count} of {all}`, "count", {
			{ text = "−10", arg = count - 10, off = count <= 10 },
			{ text = "−1", arg = count - 1, off = count <= 1 },
			{ text = "+1", arg = count + 1, off = count >= all },
			{ text = "All", arg = all, off = count >= all },
		})
		y += px(30)
	end
	local nudges: { { text: string, arg: number, off: boolean? } } = {}
	for _, by in NUDGES do
		table.insert(nudges, { text = if by > 0 then `+{by * 100} %` else `−{-by * 100} %`, arg = by })
	end
	stepper(`{Sheet.number(view.price)} Marks`, "nudge", nudges)
	y += px(18)

	local function fact(text: string, fill: string, how: Look.Words?)
		local look: Look.Words = how or {}
		look.align = "right"
		Look.words(sheet, left, y, inner, s, text, { colour = Look.dim })
		y = Look.words(sheet, left, y, inner, s, fill, look) + px(6)
	end
	if all > 1 then
		fact("For one", Sheet.number(view.price / count + 0.5))
	end
	fact("Costs new", Sheet.number(value))
	fact("Fee, paid now", Sheet.number(fee), {
		colour = if Money.has(stash) >= fee then Look.text else Look.bad,
	})
	fact(
		"Left for you when it sells",
		Sheet.number(math.max(0, view.price - fee)),
		{ bold = true, size = Look.head }
	)
	local mainH = px(66)
	Look.button(sheet, left, under - pad - mainH, inner, mainH, s, {
		text = if full then "All your places are taken" else "Put it up for sale",
		size = 30,
		main = true,
		middle = true,
		action = if not full and Money.has(stash) >= fee
			then { name = "sell", arg = { uid = item.uid, price = view.price, count = count } }
			else nil,
	})
	under = sold(sheet, area, view, x, under + px(24), w, value / count)
	others(sheet, area, view, x, under + px(20), w)
end

function MarketLayout.solve(view: View): (Sheet.Sheet, Kinds?)
	local sheet, area = Page.start(view.width, view.height, nil, Page.VEIL)
	local stash = view.stash
	local kinds: Kinds? = nil
	if stash == nil then
		Page.loading(sheet, area)
	else
		local y = area.y
		local tab: Tab = if locked(view) then "browse" else view.tab
		if tab == "mine" then
			mine(sheet, area, view, y)
		elseif tab == "add" then
			tiles(sheet, area, view, y)
			sale(sheet, area, view, y)
		else
			kinds = browse(sheet, area, view, y)
		end
	end
	Page.finish(sheet, view.width, view.height, {
		page = "market",
		title = "Market",
		notes = view.notes,
		marks = if stash then Money.has(stash) else nil,
		news = view.news,
	})
	if stash then
		tabs(sheet, area, view)
	end
	return sheet, kinds
end

return MarketLayout
