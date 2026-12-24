--!strict
-- The market page of the lobby: a row of shelves, then what is for sale, or
-- what you sell yourself.
local Inventory = require("../Inventory")
local InventoryLayout = require("../Menu/InventoryLayout")
local Items = require("../Items")
local Market = require("./Market")
local Money = require("./Money")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	unix: number,
	me: number, -- user id
	level: number,
	fee: number?, -- what the hideout leaves of the fee
	stash: Items.Item?,
	tab: string, -- a shelf, or "sell"
	rows: { Market.Row }?, -- nil while it loads
	page: number,
	pages: number,
	only: string?,
	sure: string?, -- the offer whose Buy button was clicked once
	mine: { Market.Mine },
	pick: string?, -- uid of what is about to be sold
	price: number,
	sellPage: number,
	news: { string },
}

local MarketLayout = {}

local ROW, GAP = 78, 9
local LEFT, RIGHT = 1080, 1130 -- selling: how wide the left side is, where the right one starts
local NUDGES = { -0.25, -0.05, 0.05, 0.25 }

local function name(item: Items.Item): string
	local def = Items.get(item.id)
	local count = Inventory.count(item)
	local text = if def then def.name else item.id
	return if count > 1 then `{count} × {text}` else text
end

-- Rounds or condition; the count is already in the name.
local function state(item: Items.Item): string
	return if Inventory.count(item) > 1 then "" else string.lower(InventoryLayout.note(item))
end

local function pager(
	sheet: Sheet.Sheet,
	area: Page.Area,
	right: number,
	y: number,
	page: number,
	pages: number,
	action: string
)
	if pages <= 1 then
		return
	end
	local s, px = area.s, area.px
	local function go(to: number): Sheet.Action?
		return if to >= 1 and to <= pages then { name = action, arg = to } else nil
	end
	local w, h = px(100), px(34)
	Sheet.button(sheet, right - w * 3, y, w, h, "Before", go(page - 1), { size = 13 * s })
	Sheet.text(sheet, right - w * 2, y + px(7), w, `{page} of {pages}`, { size = 13 * s, align = "middle" })
	Sheet.button(sheet, right - w, y, w, h, "Next", go(page + 1), { size = 13 * s })
end

-- The surface of one line in a list, with the item's picture and name on it.
local function row(
	sheet: Sheet.Sheet,
	area: Page.Area,
	x: number,
	y: number,
	w: number,
	item: Items.Item,
	look: { action: Sheet.Action?, chosen: boolean? }
)
	local s, px = area.s, area.px
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = w,
			h = px(ROW),
			fill = if look.chosen then Style.cell else Style.panel,
			low = if look.chosen then Style.cellLow else Style.back,
			line = if look.chosen then Style.accent else Style.line,
			action = look.action,
		} :: Sheet.Element
	)
	Page.thing(sheet, area, x + px(8), y + px(8), px(130), px(ROW - 16), item.id)
	local more = state(item)
	Sheet.text(sheet, x + px(156), y + px(if more == "" then 26 else 14), px(560), name(item), {
		size = 16 * s,
		bold = true,
	})
	if more ~= "" then
		Sheet.text(sheet, x + px(156), y + px(41), px(560), more, { size = 13 * s, colour = Style.dim })
	end
end

local function buying(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number)
	local s, px = area.s, area.px
	local x, w = area.x, area.w
	local money = Money.has(view.stash :: Items.Item)
	local rows = view.rows
	if rows == nil or #rows == 0 then
		Sheet.text(sheet, x, y, w, if rows then "Nobody sells anything here now" else "Looking", {
			size = 15 * s,
			colour = Style.dim,
		})
		return
	end
	for _, each in rows do
		local count = Inventory.count(each.item)
		local own = each.seller == view.me
		-- A click on the row shows only this kind of thing, or everything again.
		row(sheet, area, x, y, w, each.item, {
			action = { name = "only", arg = if view.only then nil else each.item.id },
			chosen = own,
		})
		Sheet.text(sheet, x + px(780), y + px(28), px(330), if own then "You" else each.name, {
			size = 14 * s,
			colour = if own then Style.accent else Style.dim,
		})
		if count > 1 then
			Sheet.text(
				sheet,
				x + px(1130),
				y + px(28),
				px(420),
				`{Sheet.number(math.ceil(each.price / count))} each`,
				{ size = 14 * s, colour = Style.dim, align = "right" }
			)
		end
		local sure = view.sure == each.id
		Sheet.button(
			sheet,
			x + w - px(254),
			y + px(17),
			px(240),
			px(44),
			if sure then "Yes, buy it" else `{Sheet.number(each.price)} Marks`,
			if not own and money >= each.price
				then { name = "buy", arg = { id = each.id, price = each.price } }
				else nil,
			{ size = 16 * s, bold = true, fill = if sure then Style.accent else nil }
		)
		y += px(ROW) + px(GAP)
	end
	if view.only then
		Sheet.button(sheet, x, y, px(140), px(34), "Show all", { name = "only", arg = nil }, {
			size = 13 * s,
		})
	end
	pager(sheet, area, x + w, y, view.page, view.pages, "page")
end

local function pick(sheet: Sheet.Sheet, area: Page.Area, view: View, y: number)
	local s, px = area.s, area.px
	local x, w = area.x, px(LEFT)
	local list = Market.sellable(view.stash :: Items.Item)
	y = Widgets.heading(sheet, x, y, w, s, "READY TO SELL", "Found in a raid")
	if #list == 0 then
		Sheet.text(
			sheet,
			x,
			y,
			w,
			"What you carry out of a raid and put in your stash shows up here.",
			{ size = 14 * s, colour = Style.dim }
		)
		return
	end
	local rows = Market.ROWS - 1
	local pages = math.ceil(#list / rows)
	local page = math.clamp(view.sellPage, 1, pages)
	for i = (page - 1) * rows + 1, math.min(#list, page * rows) do
		local item = list[i]
		row(sheet, area, x, y, w, item, {
			action = { name = "pick", arg = item.uid },
			chosen = view.pick == item.uid,
		})
		Sheet.text(
			sheet,
			x + w - px(280),
			y + px(27),
			px(262),
			`worth {Sheet.number(Market.value(item))}`,
			{ size = 15 * s, colour = Style.dim, align = "right" }
		)
		y += px(ROW) + px(GAP)
	end
	pager(sheet, area, x + w, y, page, pages, "sellPage")
end

local function offer(sheet: Sheet.Sheet, area: Page.Area, view: View, x: number, y: number, w: number): number
	local s, px = area.s, area.px
	local stash = view.stash :: Items.Item
	local spot = if view.pick then Inventory.find(stash, view.pick) else nil
	y = Widgets.heading(sheet, x, y, w, s, "YOUR PRICE")
	local h, pad = px(262), px(16)
	Widgets.panel(sheet, x, y, w, h, s)
	if spot == nil then
		Sheet.text(sheet, x, y + h // 2 - px(12), w, "Pick something on the left to sell it.", {
			size = 14 * s,
			colour = Style.dim,
			align = "middle",
		})
		return y + h
	end
	local fee = Market.fee(view.price, Market.value(spot.item), view.fee)
	local full = #view.mine >= Market.places(view.level)
	local pictureW, inner = px(220), w - pad * 2
	Page.thing(sheet, area, x + pad, y + pad, pictureW, px(110), spot.item.id)
	local tx = x + pad + pictureW + px(20)
	local tw = x + w - pad - tx
	Sheet.text(sheet, tx, y + px(24), tw, name(spot.item), { size = 17 * s, bold = true })
	Sheet.text(sheet, tx, y + px(56), tw, `{Sheet.number(view.price)} Marks`, {
		size = 26 * s,
		bold = true,
		colour = Style.accentHigh,
	})
	local gap = px(8)
	local buttonW = (inner - 3 * gap) // 4
	for i, by in NUDGES do
		Sheet.button(
			sheet,
			x + pad + (i - 1) * (buttonW + gap),
			y + px(140),
			buttonW,
			px(36),
			if by > 0 then `+{by * 100}%` else `{by * 100}%`,
			{ name = "nudge", arg = by },
			{ size = 14 * s }
		)
	end
	Sheet.button(
		sheet,
		x + pad,
		y + px(192),
		inner,
		px(54),
		if full then "All your places are taken" else `Sell it  ·  fee {Sheet.number(fee)} Marks`,
		if not full and Money.has(stash) >= fee
			then { name = "sell", arg = { uid = spot.item.uid, price = view.price } }
			else nil,
		{ size = 17 * s, bold = true, fill = Style.accent }
	)
	return y + h
end

local function mine(sheet: Sheet.Sheet, area: Page.Area, view: View, x: number, y: number, w: number)
	local s, px = area.s, area.px
	local places = Market.places(view.level)
	y = Widgets.heading(sheet, x, y, w, s, "YOUR OFFERS", `{#view.mine} of {places}`)
	if #view.mine == 0 then
		Sheet.text(sheet, x, y, w, "You aren't selling anything", { size = 14 * s, colour = Style.dim })
	end
	-- Many offers make thinner rows.
	local h = math.min(px(60), (area.bottom - y) // math.max(1, #view.mine) - px(6))
	for _, own in view.mine do
		Widgets.panel(sheet, x, y, w, h, s)
		Page.thing(sheet, area, x + px(6), y + px(6), px(84), h - px(12), own.item.id)
		Sheet.text(sheet, x + px(104), y + h // 2 - px(22), w - px(250), name(own.item), { size = 14 * s })
		Sheet.text(
			sheet,
			x + px(104),
			y + h // 2 - px(1),
			w - px(250),
			`{Sheet.number(own.price)} Marks, {Page.time(own.till - view.unix)} left`,
			{ size = 12 * s, colour = Style.dim }
		)
		Sheet.button(
			sheet,
			x + w - px(130),
			y + h // 2 - px(17),
			px(118),
			px(34),
			"Take back",
			{ name = "close", arg = own.id },
			{ size = 13 * s }
		)
		y += h + px(6)
	end
end

function MarketLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height)
	local s, px = area.s, area.px
	local stash = view.stash
	if stash == nil then
		Page.loading(sheet, area)
	elseif view.level < Market.LEVEL then
		Sheet.text(
			sheet,
			area.x,
			area.y,
			area.w,
			`The market opens at level {Market.LEVEL}. You are level {view.level}.`,
			{ size = 17 * s }
		)
	else
		local chips, active = {}, #Market.SHELVES + 1
		for i, shelf in Market.SHELVES do
			chips[i] = { text = shelf.name, action = { name = "tab", arg = shelf.id } :: Sheet.Action }
			if shelf.id == view.tab then
				active = i
			end
		end
		table.insert(chips, { text = "Sell", action = { name = "tab", arg = "sell" } })
		local y = Page.chips(sheet, area, area.x, area.y, area.w, #chips, chips, active) + px(12)
		if view.tab == "sell" then
			pick(sheet, area, view, y)
			local x = area.x + px(RIGHT)
			local w = area.x + area.w - x
			mine(sheet, area, view, x, offer(sheet, area, view, x, y, w) + px(22), w)
		else
			buying(sheet, area, view, y)
		end
	end
	Page.finish(sheet, view.width, view.height, {
		page = "market",
		notes = view.notes,
		marks = if stash then Money.has(stash) else nil,
		news = view.news,
	})
	return sheet
end

return MarketLayout
