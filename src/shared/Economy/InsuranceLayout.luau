--!strict
-- The insurance page of the lobby: a table of what you carry on the left, to
-- tick what gets insured, and on the right what is on its way to you: lost gear
-- and money from the market. Your soldier stands between them for real (Menu/Set).
local Insurance = require("./Insurance")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Money = require("./Money")
local Page = require("../Menu/Page")
local Parcels = require("./Parcels")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	unix: number,
	me: number, -- user id
	person: Items.Item?,
	stash: Items.Item?,
	parcels: { Parcels.Parcel },
	off: { [string]: boolean }, -- kinds of things whose tick was taken away
	page: number, -- of the table
	news: { string },
}

local InsuranceLayout = {}

local FROM: { [string]: string } = {
	insurance = "Insurance",
	market = "Market",
	drifter = "Your drifter run",
	stash = "No room in your stash",
	mate = "Your squad",
}

local LEFT, RIGHT_W = 840, 504 -- how wide both sides are
local CLEAR = { 880, -544 } -- where the soldier is seen, from the left and the right side
local TITLES, ROW, FOOT = 40, 58, 206 -- how high: the strip over the table, a row, what is under it
local SHOWN = 5 -- pictures on a parcel

local function insure(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, w = area.x, px(LEFT)
	local person, stash = view.person :: Items.Item, view.stash :: Items.Item
	local money = Money.has(stash)
	local rows, free = Insurance.rows(person, view.me), Insurance.free(person)
	local y = Look.heading(sheet, x, area.y, w, s, "What you carry")
	local foot = area.bottom - px(FOOT)
	-- What is ticked, and everything that could be.
	local ids, sum, things, open = {}, 0, 0, 0
	for _, each in rows do
		open += if each.open > 0 then 1 else 0
		if each.open > 0 and not view.off[each.id] then
			table.insert(ids, each.id)
			sum += each.price
			things += each.open
		end
	end
	local box, titles = px(26), px(TITLES)
	Page.titles(sheet, area, x, y, w, titles, {
		{ at = px(62), w = px(300), text = "Item" },
		{ at = px(480), w = px(150), text = "Worth", align = "right" },
		{ at = px(650), w = px(174), text = "To insure it", align = "right" },
	})
	if open > 0 then
		local all = #ids == open
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = px(54),
				h = titles,
				fill = Look.cell,
				fade = 1,
				over = Look.line,
				action = { name = "tickAll", arg = not all },
			} :: Sheet.Element
		)
		Page.tick(sheet, area, x + px(14), y + (titles - box) // 2, box, all)
	end
	y += titles
	local h = px(ROW)
	local most = math.max(1, (foot - px(8) - y) // h)
	h = (foot - px(8) - y) // most
	local pages = math.max(1, math.ceil((#rows + #free) / most))
	local page = math.clamp(view.page, 1, pages)
	for i = 1, most do
		local top = y + (i - 1) * h
		Page.row(sheet, x, top, w, h, i % 2 == 1)
		local at = (page - 1) * most + i
		local each, given = rows[at], free[at - #rows]
		if given then
			Page.thing(sheet, area, x + px(62), top + px(4), px(96), h - px(8) - 1, given.id, nil, given.look)
			Sheet.box(sheet, x + px(62), top + px(4), px(96), h - px(8) - 1, Look.panel, 0.55)
			local name = Items.name(given.id)
			local text = if given.count > 1 then `{given.count} × {name}` else name
			Page.fit(sheet, x + px(174), top, px(330), h, s, text, { colour = Look.dim })
			Page.word(
				sheet,
				x + px(510),
				top,
				px(314),
				h,
				s,
				"Free gear",
				{ colour = Look.dim, align = "right" }
			)
		end
		if each == nil then
			continue
		end
		local on = each.open > 0 and not view.off[each.id]
		if each.open > 0 then
			-- The whole row can be clicked.
			table.insert(
				sheet,
				{
					x = x,
					y = top,
					w = w,
					h = h - 1,
					fill = Look.cell,
					fade = if on then 0.35 else 1,
					over = Look.line,
					action = { name = "tick", arg = each.id },
				} :: Sheet.Element
			)
			Page.tick(sheet, area, x + px(14), top + (h - box) // 2, box, on)
		end
		local count = each.open + each.insured
		local pictureW = px(96)
		Page.thing(sheet, area, x + px(62), top + px(4), pictureW, h - px(8) - 1, each.id, nil, each.look)
		local text = if count > 1 then `{count} × {Items.name(each.id)}` else Items.name(each.id)
		Page.fit(sheet, x + px(174), top, px(330), h, s, text, { bold = true })
		Page.word(sheet, x + px(510), top, px(120), h, s, Sheet.number(each.worth), {
			colour = Look.dim,
			align = "right",
		})
		Page.word(
			sheet,
			x + px(650),
			top,
			px(174),
			h,
			s,
			if each.open > 0 then Sheet.number(each.price) else "Insured",
			{
				bold = on,
				colour = if each.open == 0 then Look.good elseif on then Look.text else Look.dim,
				align = "right",
			}
		)
	end
	if #rows + #free == 0 then
		local top = y + (most // 2 - 1) * h
		Page.word(sheet, x, top, w, h, s, "You carry nothing that can be insured", {
			colour = Look.dim,
			align = "middle",
		})
	end

	-- The sum, the button and what it means.
	local buttonH, can = px(66), #ids > 0 and money >= sum
	Page.word(sheet, x, foot, w, px(44), s, if #ids > 0 then "Together" else "", { colour = Look.dim })
	Page.pager(sheet, area, x + px(500), foot, page, pages, "page")
	if #ids > 0 then
		Page.word(sheet, x + w - px(320), foot, px(304), px(44), s, `{Sheet.number(sum)} Marks`, {
			size = 34,
			bold = true,
			colour = if can then Look.text else Look.bad,
			align = "right",
		})
	end
	Look.button(sheet, x, foot + px(54), w, buttonH, s, {
		text = if #ids > 0
			then (if things == 1 then "Insure 1 thing" else `Insure {things} things`)
			elseif open > 0 then "Tick what you want to insure"
			elseif #rows > 0 then "Everything is insured"
			else "Nothing to insure",
		size = 32,
		main = true,
		middle = true,
		action = if can then { name = "insure", arg = if #ids < open then ids else nil } else nil,
	})
	local hours = Insurance.TAKES // 3600
	local note = if #rows == 0 and #free > 0
		then "Free gear can't be insured. What you buy or find can."
		else `If you die and nobody carries it out, it comes back after {hours} hours. It stays insured until you lose it.`
	for i, line in Look.lines(note, w, Look.small, s) do
		Look.words(sheet, x, foot + px(134) + (i - 1) * px(28), w, s, line, {
			size = Look.small,
			colour = Look.dim,
		})
	end
end

-- Everything on its way, the first to arrive on top.
local function parcels(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local w = px(RIGHT_W)
	local x = area.x + area.w - w
	local y = Look.heading(sheet, x, area.y, w, s, "On its way to you")
	local list = table.clone(view.parcels)
	table.sort(list, function(a: Parcels.Parcel, b: Parcels.Parcel): boolean
		return if a.at == b.at then a.id < b.id else a.at < b.at
	end)
	if #list == 0 then
		local h = px(120)
		Look.surface(sheet, x, y, w, h)
		Page.word(sheet, x, y, w, h, s, "Nothing is on its way", { colour = Look.dim, align = "middle" })
	end
	local h, pad = px(144), px(14)
	for i, parcel in list do
		local last = i == #list
		if y + h + (if last then 0 else px(40)) > area.bottom then
			Look.words(sheet, x, y, w, s, `and {#list - i + 1} more`, { colour = Look.dim })
			break
		end
		local here = view.unix >= parcel.at
		Look.surface(sheet, x, y, w, h)
		if here then
			Sheet.box(sheet, x, y, px(5), h, Look.amber)
		end
		local left, strip = x + pad + px(4), px(46)
		Page.word(
			sheet,
			left,
			y,
			w - px(220),
			strip,
			s,
			if parcel.who then `From {parcel.who}` else FROM[parcel.from],
			{ bold = true }
		)
		Page.word(
			sheet,
			x + w - pad - px(250),
			y,
			px(250),
			strip,
			s,
			if here then "It's here" else Page.time(parcel.at - view.unix),
			{ bold = true, colour = if here then Look.amber else Look.text, align = "right" }
		)
		Sheet.box(sheet, x, y + strip, w, 1, Look.line, 0.4)
		local at, size, top = left, px(74), y + strip + px(12)
		-- The button takes the place of the last pictures.
		local shown = if here then SHOWN - 2 else SHOWN
		for j, item in parcel.items do
			if j > shown then
				Page.word(sheet, at + px(4), top, px(60), size, s, `+{#parcel.items - shown}`, {
					colour = Look.dim,
				})
				break
			end
			local count = item.count or 1
			local note = if count > 1 then Sheet.number(count) else nil
			Page.thing(sheet, area, at, top, size, size, item.id, note, Shown.of(item))
			at += size + px(6)
		end
		if here then
			local buttonW = px(150)
			local right = x + w - pad - buttonW
			Look.button(sheet, right, top, buttonW, px(46), s, {
				text = "Collect",
				middle = true,
				action = { name = "collect", arg = parcel.id },
			})
			Look.words(
				sheet,
				right - px(60),
				top + px(50),
				buttonW + px(60),
				s,
				`{Page.time(parcel.till - view.unix)} left`,
				{
					size = Look.small,
					colour = Look.dim,
					align = "right",
				}
			)
		end
		y += h + px(8)
	end
end

function InsuranceLayout.solve(view: View): Sheet.Sheet
	local loaded = view.person ~= nil and view.stash ~= nil
	local sheet, area = Page.start(view.width, view.height, if loaded then CLEAR else nil, Page.VEIL)
	if loaded then
		insure(sheet, area, view)
		parcels(sheet, area, view)
	else
		Page.loading(sheet, area)
	end
	Page.finish(sheet, view.width, view.height, {
		page = "insurance",
		title = "Insurance",
		notes = view.notes,
		marks = if view.stash then Money.has(view.stash) else nil,
		news = view.news,
	})
	return sheet
end

return InsuranceLayout
