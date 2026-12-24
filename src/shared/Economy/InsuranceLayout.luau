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

export type View = {
	width: number,
	height: number,
	unix: number,
	me: number, -- user id
	person: Items.Item?,
	stash: Items.Item?,
	parcels: { Parcels.Parcel },
	news: { string },
}

local InsuranceLayout = {}

local FROM: { [string]: string } =
	{ insurance = "Insurance", market = "Market", drifter = "Your drifter run" }

local ROW, GAP = 38, 5

local function name(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

local function insure(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number, bottom: number)
	local person, stash = view.person :: Items.Item, view.stash :: Items.Item
	local money = Money.has(stash)
	local rows = Insurance.rows(person, view.me)
	local _, all = Insurance.open(person, view.me)
	Sheet.text(sheet, x, y, w, "What you're wearing", { size = 15, bold = true })
	Sheet.text(
		sheet,
		x,
		y,
		w,
		`{Sheet.number(money)} Marks in your stash`,
		{ size = 13, colour = Style.dim, align = "right" }
	)
	y += 30
	local most = math.max(1, (bottom - 110 - y) // (ROW + GAP))
	for i, row in rows do
		if i == most and #rows > most then
			Sheet.text(
				sheet,
				x + 12,
				y + 9,
				w,
				`and {#rows - i + 1} more kinds`,
				{ size = 13, colour = Style.dim }
			)
			y += ROW
			break
		end
		local done = row.open == 0
		local count = row.open + row.insured
		Sheet.box(sheet, x, y, w, ROW, Style.panel)
		Sheet.box(sheet, x, y, 3, ROW, if done then Style.good else Style.line)
		Sheet.text(
			sheet,
			x + 14,
			y + 9,
			w - 190,
			if count > 1 then `{count} × {name(row.id)}` else name(row.id),
			{ size = 14 }
		)
		if done then
			Sheet.text(
				sheet,
				x + w - 154,
				y + 10,
				140,
				"Insured",
				{ size = 13, align = "right", colour = Style.good }
			)
		else
			Sheet.button(
				sheet,
				x + w - 144,
				y + 4,
				138,
				ROW - 8,
				`{Sheet.number(row.price)} Marks`,
				if money >= row.price then { name = "insure", arg = row.id } else nil,
				{ size = 13 }
			)
		end
		y += ROW + GAP
	end
	y += 8
	Sheet.button(
		sheet,
		x,
		y,
		w,
		44,
		if all > 0 then `Insure everything  ·  {Sheet.number(all)} Marks` else "Everything is insured",
		if all > 0 and money >= all then { name = "insure", arg = nil } else nil,
		{ size = 16, bold = true, fill = { 92, 78, 46 } }
	)
	Sheet.text(
		sheet,
		x,
		y + 52,
		w,
		"If you lose it and nobody carries it out, it comes back. It stays insured until then.",
		{ size = 13, colour = Style.dim }
	)
end

local function parcels(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number, bottom: number)
	Sheet.text(sheet, x, y, w, "Parcels", { size = 15, bold = true })
	y += 30
	local shown = 0
	for i, parcel in view.parcels do
		if y + 84 > bottom then
			Sheet.text(sheet, x, y, w, `and {#view.parcels - i + 1} more`, { size = 13, colour = Style.dim })
			break
		end
		shown += 1
		local here = view.unix >= parcel.at
		local first = parcel.items[1]
		local more = #parcel.items - 1
		local text = if first then name(first.id) else ""
		if first and first.id == "marks" then
			text = `{Sheet.number(first.count or 1)} Marks`
		end
		Sheet.box(sheet, x, y, w, 78, Style.panel)
		Sheet.box(sheet, x, y, 3, 78, if here then Style.good else Style.line)
		Sheet.text(sheet, x + 14, y + 9, w - 28, FROM[parcel.from], { size = 13, colour = Style.dim })
		Sheet.text(
			sheet,
			x + 14,
			y + 30,
			w - 28,
			if more > 0 then `{text} and {more} more` else text,
			{ size = 14 }
		)
		if here then
			Sheet.button(
				sheet,
				x + w - 104,
				y + 6,
				96,
				26,
				"Collect",
				{ name = "collect", arg = parcel.id },
				{ size = 13, fill = { 58, 88, 56 } }
			)
		end
		Sheet.text(
			sheet,
			x + 14,
			y + 52,
			w - 28,
			if here
				then `Waits another {Page.time(parcel.till - view.unix)}`
				else `Arrives in {Page.time(parcel.at - view.unix)}`,
			{ size = 13, colour = Style.dim }
		)
		y += 84
	end
	if shown == 0 then
		Sheet.text(sheet, x, y, w, "Nothing on the way", { size = 13, colour = Style.dim })
	end
end

function InsuranceLayout.solve(view: View): Sheet.Sheet
	local sheet, frame = Page.new(view.width, view.height, "INSURANCE", view.news)
	if view.person == nil or view.stash == nil then
		Page.loading(sheet, frame)
		return sheet
	end
	local left = math.floor(frame.w * 0.58)
	insure(sheet, view, frame.x, frame.y, left, frame.bottom)
	parcels(sheet, view, frame.x + left + 36, frame.y, frame.w - left - 36, frame.bottom)
	return sheet
end

return InsuranceLayout
