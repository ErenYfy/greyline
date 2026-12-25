--!strict
-- The insurance page of the lobby: what you're wearing on the left, parcels
-- with lost gear and money from the market on the right.
local Insurance = require("./Insurance")
local Items = require("../Items")
local Money = require("./Money")
local Page = require("../Menu/Page")
local Parcels = require("./Parcels")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

export type View = {
	width: number,
	height: number,
	notes: { [string]: string }?, -- for the tabs, see Menu/Page
	unix: number,
	me: number, -- user id
	person: Items.Item?,
	stash: Items.Item?,
	parcels: { Parcels.Parcel },
	news: { string },
}

local InsuranceLayout = {}

local FROM: { [string]: string } = {
	insurance = "Insurance",
	market = "Market",
	drifter = "Your drifter run",
	stash = "No room in your stash",
}

local ROW, GAP = 60, 8
local PARCEL = 104
local LEFT, RIGHT = 1080, 1130 -- how wide the left side is, where the right one starts
local SHOWN = 5 -- pictures on a parcel

local function name(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

local function insure(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, w = area.x, px(LEFT)
	local person, stash = view.person :: Items.Item, view.stash :: Items.Item
	local money = Money.has(stash)
	local rows = Insurance.rows(person, view.me)
	local _, all = Insurance.open(person, view.me)
	local y = Widgets.heading(sheet, x, area.y, w, s, "WHAT YOU'RE WEARING")
	local row, gap = px(ROW), px(GAP)
	local most = math.max(1, (area.bottom - px(100) - y) // (row + gap))
	if #rows == 0 then
		Sheet.text(sheet, x, y, w, "Nothing on you can be insured. Free start gear can't.", {
			size = 14 * s,
			colour = Style.dim,
		})
		return
	end
	for i, each in rows do
		if i == most and #rows > most then
			Sheet.text(sheet, x, y + px(18), w, `and {#rows - i + 1} more kinds`, {
				size = 14 * s,
				colour = Style.dim,
			})
			y += row + gap
			break
		end
		local done = each.open == 0
		local count = each.open + each.insured
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = row,
				fill = Style.panel,
				low = Style.back,
				line = Style.line,
			} :: Sheet.Element
		)
		Page.thing(sheet, area, x + px(6), y + px(6), px(110), row - px(12), each.id)
		Sheet.text(
			sheet,
			x + px(134),
			y + px(18),
			w - px(370),
			if count > 1 then `{count} × {name(each.id)}` else name(each.id),
			{ size = 16 * s }
		)
		if done then
			Sheet.text(sheet, x + w - px(212), y + px(19), px(200), "Insured", {
				size = 15 * s,
				align = "middle",
				colour = Style.good,
			})
		else
			Sheet.button(
				sheet,
				x + w - px(212),
				y + px(11),
				px(200),
				px(38),
				`{Sheet.number(each.price)} Marks`,
				if money >= each.price then { name = "insure", arg = each.id } else nil,
				{ size = 15 * s }
			)
		end
		y += row + gap
	end
	y += px(6)
	Sheet.button(
		sheet,
		x,
		y,
		w,
		px(54),
		if all > 0 then `Insure everything  ·  {Sheet.number(all)} Marks` else "Everything is insured",
		if all > 0 and money >= all then { name = "insure", arg = nil } else nil,
		{ size = 17 * s, bold = true, fill = Style.accent }
	)
	Sheet.text(
		sheet,
		x,
		y + px(64),
		w,
		"If you lose it and nobody carries it out, it comes back. It stays insured until then.",
		{ size = 14 * s, colour = Style.dim }
	)
end

local function parcels(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x = area.x + px(RIGHT)
	local w = area.x + area.w - x
	local y = Widgets.heading(sheet, x, area.y, w, s, "PARCELS")
	if #view.parcels == 0 then
		Sheet.text(sheet, x, y, w, "Nothing on the way", { size = 14 * s, colour = Style.dim })
	end
	local h, pad = px(PARCEL), px(14)
	for i, parcel in view.parcels do
		local last = i == #view.parcels
		if y + h + (if last then 0 else px(30)) > area.bottom then
			Sheet.text(sheet, x, y, w, `and {#view.parcels - i + 1} more`, {
				size = 14 * s,
				colour = Style.dim,
			})
			break
		end
		local here = view.unix >= parcel.at
		Widgets.panel(sheet, x, y, w, h, s)
		Sheet.text(sheet, x + pad, y + px(8), w - px(180), FROM[parcel.from], { size = 15 * s, bold = true })
		Sheet.text(
			sheet,
			x + pad,
			y + px(9),
			w - pad * 2,
			if here
				then `Waits another {Page.time(parcel.till - view.unix)}`
				else `Arrives in {Page.time(parcel.at - view.unix)}`,
			{ size = 13 * s, colour = if here then Style.good else Style.dim, align = "right" }
		)
		local at, size = x + pad, px(54)
		for j, item in parcel.items do
			if j > SHOWN then
				Sheet.text(sheet, at + px(4), y + px(54), px(80), `+{#parcel.items - SHOWN}`, {
					size = 14 * s,
					colour = Style.dim,
				})
				break
			end
			local count = item.count or 1
			local note = if count > 1 then Sheet.number(count) else nil
			local wide = px(if note then 84 else 54)
			Page.thing(sheet, area, at, y + px(38), wide, size, item.id, note)
			at += wide + px(6)
		end
		if here then
			Sheet.button(
				sheet,
				x + w - px(154),
				y + px(46),
				px(140),
				px(40),
				"Collect",
				{ name = "collect", arg = parcel.id },
				{ size = 15 * s }
			)
		end
		y += h + px(GAP)
	end
end

function InsuranceLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height)
	if view.person == nil or view.stash == nil then
		Page.loading(sheet, area)
	else
		insure(sheet, area, view)
		parcels(sheet, area, view)
	end
	Page.finish(sheet, view.width, view.height, {
		page = "insurance",
		notes = view.notes,
		marks = if view.stash then Money.has(view.stash) else nil,
		news = view.news,
	})
	return sheet
end

return InsuranceLayout
