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

export type View = {
	width: number,
	height: number,
	unix: number,
	me: number, -- user id
	level: number,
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

local ROW, GAP = 38, 5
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
	x: number,
	y: number,
	w: number,
	page: number,
	pages: number,
	action: string
)
	if pages <= 1 then
		return
	end
	local function go(to: number): Sheet.Action?
		return if to >= 1 and to <= pages then { name = action, arg = to } else nil
	end
	Sheet.button(sheet, x + w - 250, y, 80, 30, "Before", go(page - 1), { size = 13 })
	Sheet.text(sheet, x + w - 165, y + 6, 80, `{page} of {pages}`, { size = 13, align = "middle" })
	Sheet.button(sheet, x + w - 80, y, 80, 30, "Next", go(page + 1), { size = 13 })
end

local function buying(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number)
	local money = Money.has(view.stash :: Items.Item)
	local rows = view.rows
	if rows == nil then
		Sheet.text(sheet, x, y, w, "Looking", { size = 14, colour = Style.dim })
		return
	elseif #rows == 0 then
		Sheet.text(sheet, x, y, w, "Nobody sells anything here now", { size = 14, colour = Style.dim })
		return
	end
	for _, row in rows do
		local count = Inventory.count(row.item)
		local own = row.seller == view.me
		Sheet.box(sheet, x, y, w, ROW, Style.panel)
		if own then
			Sheet.box(sheet, x, y, 3, ROW, Style.accent)
		end
		Sheet.text(sheet, x + 14, y + 9, math.floor(w * 0.4), name(row.item), { size = 14 })
		-- A click on the row shows only this kind of thing, or everything again.
		sheet[#sheet].action = {
			name = "only",
			arg = if view.only then nil else row.item.id,
		}
		Sheet.text(
			sheet,
			x + math.floor(w * 0.43),
			y + 10,
			math.floor(w * 0.1),
			state(row.item),
			{ size = 13, colour = Style.dim }
		)
		Sheet.text(
			sheet,
			x + math.floor(w * 0.54),
			y + 10,
			math.floor(w * 0.16),
			if own then "You" else row.name,
			{ size = 13, colour = Style.dim }
		)
		if count > 1 then
			Sheet.text(
				sheet,
				x + math.floor(w * 0.7),
				y + 10,
				w - math.floor(w * 0.7) - 152,
				`{Sheet.number(math.ceil(row.price / count))} each`,
				{ size = 13, colour = Style.dim, align = "right" }
			)
		end
		local sure = view.sure == row.id
		Sheet.button(
			sheet,
			x + w - 144,
			y + 4,
			138,
			ROW - 8,
			if sure then "Yes, buy it" else `{Sheet.number(row.price)} Marks`,
			if not own and money >= row.price
				then { name = "buy", arg = { id = row.id, price = row.price } }
				else nil,
			{ size = 13, fill = if sure then { 58, 88, 56 } else nil }
		)
		y += ROW + GAP
	end
	if view.only then
		Sheet.button(sheet, x, y + 4, 120, 30, "Show all", { name = "only", arg = nil }, { size = 13 })
	end
	pager(sheet, x, y + 4, w, view.page, view.pages, "page")
end

local function pick(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number)
	local stash = view.stash :: Items.Item
	local list = Market.sellable(stash)
	Sheet.text(sheet, x, y, w, "Found in a raid, ready to sell", { size = 15, bold = true })
	y += 30
	if #list == 0 then
		Sheet.text(
			sheet,
			x,
			y,
			w,
			"What you carry out of a raid and put in your stash shows up here.",
			{ size = 13, colour = Style.dim }
		)
		return
	end
	local rows = Market.ROWS - 2
	local pages = math.ceil(#list / rows)
	local page = math.clamp(view.sellPage, 1, pages)
	for i = (page - 1) * rows + 1, math.min(#list, page * rows) do
		local item = list[i]
		Sheet.button(
			sheet,
			x,
			y,
			w,
			ROW,
			"",
			{ name = "pick", arg = item.uid },
			{ size = 14, fill = if view.pick == item.uid then Style.cell else Style.panel }
		)
		Sheet.text(sheet, x + 14, y + 9, w - 210, name(item), { size = 14 })
		Sheet.text(
			sheet,
			x + w - 190,
			y + 10,
			176,
			`worth {Sheet.number(Market.value(item))}`,
			{ size = 13, colour = Style.dim, align = "right" }
		)
		y += ROW + GAP
	end
	pager(sheet, x, y + 4, w, page, pages, "sellPage")
end

local function offer(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number): number
	local stash = view.stash :: Items.Item
	local spot = if view.pick then Inventory.find(stash, view.pick) else nil
	if spot == nil then
		Sheet.text(
			sheet,
			x,
			y,
			w,
			"Pick something on the left to sell it.",
			{ size = 13, colour = Style.dim }
		)
		return y + 34
	end
	local fee = Market.fee(view.price, Market.value(spot.item))
	local full = #view.mine >= Market.places(view.level)
	Sheet.text(sheet, x, y, w, name(spot.item), { size = 15, bold = true })
	Sheet.text(
		sheet,
		x,
		y + 28,
		w,
		`{Sheet.number(view.price)} Marks`,
		{ size = 22, bold = true, colour = Style.accent }
	)
	local buttonW = (w - 3 * 6) // 4
	for i, by in NUDGES do
		Sheet.button(
			sheet,
			x + (i - 1) * (buttonW + 6),
			y + 64,
			buttonW,
			30,
			if by > 0 then `+{by * 100}%` else `{by * 100}%`,
			{ name = "nudge", arg = by },
			{ size = 13 }
		)
	end
	Sheet.button(
		sheet,
		x,
		y + 102,
		w,
		42,
		if full then "All your places are taken" else `Sell it  ·  fee {Sheet.number(fee)} Marks`,
		if not full and Money.has(stash) >= fee
			then { name = "sell", arg = { uid = spot.item.uid, price = view.price } }
			else nil,
		{ size = 15, bold = true, fill = { 92, 78, 46 } }
	)
	return y + 162
end

local function mine(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number, bottom: number)
	Sheet.text(
		sheet,
		x,
		y,
		w,
		`Your offers {#view.mine}/{Market.places(view.level)}`,
		{ size = 15, bold = true }
	)
	y += 28
	for _, own in view.mine do
		if y + 50 > bottom then
			break
		end
		Sheet.box(sheet, x, y, w, 48, Style.panel)
		Sheet.text(sheet, x + 12, y + 5, w - 110, name(own.item), { size = 13 })
		Sheet.text(
			sheet,
			x + 12,
			y + 26,
			w - 110,
			`{Sheet.number(own.price)} Marks, {Page.time(own.till - view.unix)} left`,
			{ size = 12, colour = Style.dim }
		)
		Sheet.button(
			sheet,
			x + w - 90,
			y + 9,
			82,
			30,
			"Take back",
			{ name = "close", arg = own.id },
			{ size = 12 }
		)
		y += 52
	end
end

function MarketLayout.solve(view: View): Sheet.Sheet
	local sheet, frame = Page.new(view.width, view.height, "MARKET", view.news)
	local x, y, w = frame.x, frame.y, frame.w
	if view.stash == nil then
		Page.loading(sheet, frame)
		return sheet
	end
	if view.level < Market.LEVEL then
		Sheet.text(
			sheet,
			x,
			y,
			w,
			`The market opens at level {Market.LEVEL}. You are level {view.level}.`,
			{ size = 16 }
		)
		return sheet
	end
	Sheet.text(
		sheet,
		x + 200,
		y - 48,
		w - 330,
		`{Sheet.number(Money.has(view.stash))} Marks in your stash`,
		{ size = 13, colour = Style.dim, align = "right" }
	)
	local tabs = table.clone(Market.SHELVES)
	table.insert(tabs, { id = "sell", name = "Sell" })
	local tabW = (w - (#tabs - 1) * 6) // #tabs
	for i, tab in tabs do
		local tx = x + (i - 1) * (tabW + 6)
		Sheet.button(
			sheet,
			tx,
			y,
			tabW,
			34,
			tab.name,
			{ name = "tab", arg = tab.id },
			{ size = 13, bold = view.tab == tab.id }
		)
		if view.tab == tab.id then
			Sheet.box(sheet, tx, y + 32, tabW, 2, Style.accent)
		end
	end
	y += 50
	if view.tab == "sell" then
		local left = math.floor(w * 0.58)
		pick(sheet, view, x, y, left)
		local rightX, rightW = x + left + 36, w - left - 36
		mine(sheet, view, rightX, offer(sheet, view, rightX, y, rightW), rightW, frame.bottom)
	else
		buying(sheet, view, x, y, w)
	end
	return sheet
end

return MarketLayout
