--!strict
-- The market page of the lobby: the kinds of things on the left, what players
-- offer of one kind beside them, the cheapest first; or what you sell yourself.
local Inventory = require("../Inventory")
local InventoryLayout = require("../Menu/InventoryLayout")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Market = require("./Market")
local Money = require("./Money")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")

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

local SIDE, START = 300, 326 -- how wide the left side is, and where the rest starts
local GAP = 6
-- Where the columns of an offer are, from the start of its line, and how wide.
local NAME_W, SELLER, SELLER_W, NEW, NEW_W, EACH, EACH_W, PRICE_W = 660, 676, 230, 906, 150, 1066, 150, 280
local PICK_W = 860 -- selling: the list; your price and your offers are right of it
local NUDGES = { -0.25, -0.05, 0.05, 0.25 }

local function name(item: Items.Item): string
	local def = Items.get(item.id)
	local count = Inventory.count(item)
	local text = if def then def.name else item.id
	return if count > 1 then `{Sheet.number(count)} × {text}` else text
end

-- Rounds or condition; the count is already in the name.
local function state(item: Items.Item): string
	local note = if Inventory.count(item) > 1 then "" else InventoryLayout.note(item)
	return string.sub(note, 1, 1) .. string.lower(string.sub(note, 2))
end

local function side(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, w, selling = area.x, px(SIDE), view.tab == "sell"
	local y = Page.tabs(sheet, x, area.y, w, s, {
		{ text = "Buy", action = { name = "tab", arg = Market.SHELVES[1].id } },
		{ text = "Sell", action = { name = "tab", arg = "sell" } },
	}, if selling then 2 else 1) + px(22)
	if not selling then
		local h = px(60)
		for _, shelf in Market.SHELVES do
			local on = shelf.id == view.tab
			Look.choice(sheet, x, y, w, h, s, on, { name = "tab", arg = shelf.id })
			Page.word(sheet, x + px(22), y, w - px(30), h, s, shelf.name, { size = Look.head, bold = on })
			y += h + px(GAP)
		end
		return
	end
	local places = Market.places(view.level)
	y = Look.heading(sheet, x, y, w, s, "Your places", `{#view.mine} of {places}`)
	for _, text in
		{
			"What you carried out of a raid can be sold here, once it is in your stash.",
			`An offer stays for {Market.LASTS // 3600} hours. Then the thing comes back in a parcel.`,
			"The fee is paid right away. A price far over what the thing costs new makes it higher.",
		}
	do
		y += px(10)
		for _, line in Look.lines(text, w, Look.small, s) do
			y = Look.words(sheet, x, y, w, s, line, { size = Look.small, colour = Look.dim })
		end
	end
end

local function buying(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, y = area.x + px(START), area.y
	local w = area.x + area.w - x
	local money = Money.has(view.stash :: Items.Item)
	local rows = view.rows
	if rows == nil or #rows == 0 then
		Look.words(sheet, x, y, w, s, if rows then "Nobody sells any of these now" else "Looking", {
			colour = Look.dim,
		})
		if rows then
			local text = "What others bring out of their raids and don't need turns up here."
			Look.words(sheet, x, y + px(34), w, s, text, { size = Look.small, colour = Look.dim })
		end
		return
	end
	local function title(at: number, wide: number, text: string, align: "left" | "right")
		Look.words(sheet, x + px(at), y, px(wide), s, text, {
			size = Look.small,
			colour = Look.dim,
			align = align,
		})
	end
	title(0, 300, "On offer", "left")
	title(SELLER, SELLER_W, "From", "left")
	title(NEW, NEW_W, "New", "right")
	title(EACH, EACH_W, "For one", "right")
	title((w / s) // 1 - PRICE_W, PRICE_W, "Price in Marks", "right")
	y += px(32)
	local foot = px(44)
	local h = math.min(px(88), (area.bottom - foot - px(8) - y) // Market.ROWS - px(GAP))
	for _, each in rows do
		local count = Inventory.count(each.item)
		local own = each.seller == view.me
		local one, new = each.price / count, Market.value(each.item) / count
		-- A click on the line shows only this kind of thing, or everything again.
		Page.line(sheet, area, x, y, w, h, {
			item = each.item.id,
			name = name(each.item),
			more = state(each.item),
			w = px(NAME_W),
			action = { name = "only", arg = if view.only then nil else each.item.id },
			chosen = own,
		})
		Page.word(sheet, x + px(SELLER), y, px(SELLER_W), h, s, if own then "You" else each.name, {
			colour = if own then Look.text else Look.dim,
			bold = own,
		})
		Page.word(sheet, x + px(NEW), y, px(NEW_W), h, s, Sheet.number(math.ceil(new)), {
			colour = Look.dim,
			align = "right",
		})
		Page.word(sheet, x + px(EACH), y, px(EACH_W), h, s, Sheet.number(math.ceil(one)), {
			colour = if one < new then Look.good else Look.text,
			align = "right",
		})
		local sure = view.sure == each.id
		local buttonH = math.min(h - px(12), px(60))
		Look.button(sheet, x + w - px(PRICE_W - 10), y + (h - buttonH) // 2, px(PRICE_W - 20), buttonH, s, {
			text = if sure then "Yes, buy it" else Sheet.number(each.price),
			size = 30,
			main = sure,
			middle = true,
			action = if not own and money >= each.price
				then { name = "buy", arg = { id = each.id, price = each.price } }
				else nil,
		})
		y += h + px(GAP)
	end
	local under = area.bottom - foot
	if view.only then
		Look.button(sheet, x, under, px(240), foot, s, {
			text = "Show everything",
			middle = true,
			action = { name = "only", arg = nil },
		})
	else
		Page.word(sheet, x, under, px(900), foot, s, "Click a line to see only things like it", {
			size = Look.small,
			colour = Look.dim,
		})
	end
	Page.pager(sheet, area, x + w, under, view.page, view.pages, "page")
end

local function pick(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, w = area.x + px(START), px(PICK_W)
	local list = Market.sellable(view.stash :: Items.Item)
	local y = Look.heading(sheet, x, area.y, w, s, "Ready to sell", "Costs new")
	if #list == 0 then
		Look.words(sheet, x, y, w, s, "Nothing in your stash was found in a raid.", { colour = Look.dim })
		return
	end
	local rows = Market.ROWS
	local pages = math.ceil(#list / rows)
	local page = math.clamp(view.sellPage, 1, pages)
	local foot = px(44)
	local h = math.min(px(88), (area.bottom - foot - px(8) - y) // rows - px(GAP))
	for i = (page - 1) * rows + 1, math.min(#list, page * rows) do
		local item = list[i]
		Page.line(sheet, area, x, y, w, h, {
			item = item.id,
			name = name(item),
			more = state(item),
			w = w - px(200),
			action = { name = "pick", arg = item.uid },
			chosen = view.pick == item.uid,
		})
		Page.word(sheet, x + w - px(200), y, px(182), h, s, Sheet.number(Market.value(item)), {
			colour = Look.dim,
			align = "right",
		})
		y += h + px(GAP)
	end
	Page.pager(sheet, area, x + w, area.bottom - foot, page, pages, "sellPage")
end

local function offer(sheet: Sheet.Sheet, area: Page.Area, view: View, x: number, w: number): number
	local s, px = area.s, area.px
	local stash = view.stash :: Items.Item
	local spot = if view.pick then Inventory.find(stash, view.pick) else nil
	local y = Look.heading(sheet, x, area.y, w, s, "Your price")
	local h, pad = px(330), px(18)
	Look.surface(sheet, x, y, w, h)
	if spot == nil then
		Page.word(sheet, x, y, w, h, s, "Pick something on the left to sell it", {
			colour = Look.dim,
			align = "middle",
		})
		return y + h
	end
	local fee = Market.fee(view.price, Market.value(spot.item), view.fee)
	local full = #view.mine >= Market.places(view.level)
	local pictureW, inner = px(230), w - pad * 2
	Page.thing(sheet, area, x + pad, y + pad, pictureW, px(130), spot.item.id)
	local left = x + pad + pictureW + px(20)
	local room = x + w - pad - left
	local lines, letters = Look.name(name(spot.item), room, Look.head * s)
	local at = y + pad
	for _, line in lines do
		at = Look.words(sheet, left, at, room, s, line, { size = letters / s, bold = true })
	end
	Look.words(sheet, left, y + pad + px(80), room, s, `{Sheet.number(view.price)} Marks`, {
		size = 40,
		bold = true,
	})
	local gap = px(8)
	local buttonW = (inner - 3 * gap) // 4
	for i, by in NUDGES do
		Look.button(sheet, x + pad + (i - 1) * (buttonW + gap), y + px(166), buttonW, px(56), s, {
			text = if by > 0 then `+{by * 100} %` else `{by * 100} %`,
			middle = true,
			action = { name = "nudge", arg = by },
		})
	end
	Look.button(sheet, x + pad, y + px(244), inner, px(68), s, {
		text = if full then "All your places are taken" else "Put it up for sale",
		note = if full then nil else `Fee {Sheet.number(fee)}`,
		noteColour = Look.ink,
		noteSize = Look.body,
		size = 30,
		main = true,
		action = if not full and Money.has(stash) >= fee
			then { name = "sell", arg = { uid = spot.item.uid, price = view.price } }
			else nil,
	})
	return y + h
end

local function mine(sheet: Sheet.Sheet, area: Page.Area, view: View, x: number, y: number, w: number)
	local s, px = area.s, area.px
	y = Look.heading(sheet, x, y, w, s, "Your offers")
	if #view.mine == 0 then
		Look.words(sheet, x, y, w, s, "You aren't selling anything", { colour = Look.dim })
	end
	-- Many offers make thinner lines.
	local h = math.min(px(80), (area.bottom - y) // math.max(1, #view.mine) - px(GAP))
	for _, own in view.mine do
		Page.line(sheet, area, x, y, w, h, {
			item = own.item.id,
			name = name(own.item),
			more = if h >= px(58)
				then `{Sheet.number(own.price)} Marks, {Page.time(own.till - view.unix)} left`
				else nil,
			w = w - px(150),
		})
		local buttonH = math.min(px(50), h - px(6))
		Look.button(sheet, x + w - px(144), y + (h - buttonH) // 2, px(132), buttonH, s, {
			text = "Take back",
			size = Look.small,
			middle = true,
			action = { name = "close", arg = own.id },
		})
		y += h + px(GAP)
	end
end

function MarketLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height, nil, Page.VEIL)
	local s, px = area.s, area.px
	local stash = view.stash
	if stash == nil then
		Page.loading(sheet, area)
	elseif view.level < Market.LEVEL then
		local y = area.y + (area.bottom - area.y) // 2 - px(60)
		y = Look.words(sheet, area.x, y, area.w, s, `The market opens at level {Market.LEVEL}`, {
			size = 44,
			bold = true,
			align = "middle",
		})
		Look.words(
			sheet,
			area.x,
			y + px(8),
			area.w,
			s,
			`You are level {view.level}. Then you can buy from other players and sell what you found.`,
			{ colour = Look.dim, align = "middle" }
		)
	else
		side(sheet, area, view)
		if view.tab == "sell" then
			pick(sheet, area, view)
			local x = area.x + px(START + PICK_W + 40)
			local w = area.x + area.w - x
			mine(sheet, area, view, x, offer(sheet, area, view, x, w) + px(26), w)
		else
			buying(sheet, area, view)
		end
	end
	Page.finish(sheet, view.width, view.height, {
		page = "market",
		title = "Market",
		notes = view.notes,
		marks = if stash then Money.has(stash) else nil,
		news = view.news,
	})
	return sheet
end

return MarketLayout
