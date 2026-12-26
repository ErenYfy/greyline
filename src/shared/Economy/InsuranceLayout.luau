--!strict
-- The insurance page of the lobby: what you're wearing on the left, parcels
-- with lost gear and money from the market on the right. Your soldier stands
-- between them for real (Menu/Set), in what is insured.
local Insurance = require("./Insurance")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Money = require("./Money")
local Page = require("../Menu/Page")
local Parcels = require("./Parcels")
local Sheet = require("../Menu/Sheet")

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

local GAP = 6
local LEFT, RIGHT, RIGHT_W = 790, 1214, 634 -- how wide the left side is, where the right one starts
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
	local y = Look.heading(sheet, x, area.y, w, s, "What you're wearing", "Marks to insure it")
	if #rows == 0 then
		Look.words(sheet, x, y, w, s, "Nothing on you can be insured. Free start gear can't.", {
			colour = Look.dim,
		})
		return
	end
	-- The button and what it means, at the bottom.
	local buttonH = px(68)
	local under = area.bottom - buttonH - px(74)
	local h = math.clamp((under - px(12) - y) // #rows - px(GAP), px(62), px(84))
	local most = math.max(1, (under - px(12) - y) // (h + px(GAP)))
	for i, each in rows do
		if i == most and #rows > most then
			Page.word(sheet, x, y, w, h, s, `and {#rows - i + 1} more kinds of things`, { colour = Look.dim })
			break
		end
		local count = each.open + each.insured
		Page.line(sheet, area, x, y, w, h, {
			item = each.id,
			name = if count > 1 then `{count} × {name(each.id)}` else name(each.id),
			w = w - px(220),
		})
		if each.open == 0 then
			Page.word(sheet, x + w - px(212), y, px(200), h, s, "Insured", {
				align = "middle",
				colour = Look.good,
			})
		else
			local high = math.min(px(52), h - px(10))
			Look.button(sheet, x + w - px(212), y + (h - high) // 2, px(200), high, s, {
				text = Sheet.number(each.price),
				middle = true,
				action = if money >= each.price then { name = "insure", arg = each.id } else nil,
			})
		end
		y += h + px(GAP)
	end
	Look.button(sheet, x, under, w, buttonH, s, {
		text = if all > 0 then "Insure everything" else "Everything is insured",
		note = if all > 0 then `{Sheet.number(all)} Marks` else nil,
		noteColour = if money >= all then Look.ink else Look.bad,
		noteSize = Look.body,
		size = 32,
		main = true,
		middle = all == 0,
		action = if all > 0 and money >= all then { name = "insure", arg = nil } else nil,
	})
	local note =
		"If you die and nobody carries it out, it comes back in a parcel. It stays insured until then."
	for i, line in Look.lines(note, w, Look.small, s) do
		Look.words(sheet, x, under + buttonH + px(12) + (i - 1) * px(28), w, s, line, {
			size = Look.small,
			colour = Look.dim,
		})
	end
end

local function parcels(sheet: Sheet.Sheet, area: Page.Area, view: View)
	local s, px = area.s, area.px
	local x, w = area.x + px(RIGHT), px(RIGHT_W)
	local y = Look.heading(sheet, x, area.y, w, s, "Parcels")
	if #view.parcels == 0 then
		for _, line in
			Look.lines(
				"Nothing is on its way. What comes back from a raid or the market waits here.",
				w,
				Look.body,
				s
			)
		do
			y = Look.words(sheet, x, y, w, s, line, { colour = Look.dim })
		end
	end
	local h, pad = px(138), px(16)
	for i, parcel in view.parcels do
		local last = i == #view.parcels
		if y + h + (if last then 0 else px(40)) > area.bottom then
			Look.words(sheet, x, y, w, s, `and {#view.parcels - i + 1} more`, { colour = Look.dim })
			break
		end
		local here = view.unix >= parcel.at
		Look.surface(sheet, x, y, w, h)
		if here then
			Sheet.box(sheet, x, y, px(5), h, Look.amber)
		end
		Look.words(sheet, x + pad, y + px(10), w - px(250), s, FROM[parcel.from], { bold = true })
		Look.words(
			sheet,
			x + pad,
			y + px(12),
			w - pad * 2,
			s,
			if here
				then `Waits another {Page.time(parcel.till - view.unix)}`
				else `Here in {Page.time(parcel.at - view.unix)}`,
			{ size = Look.small, colour = if here then Look.amber else Look.dim, align = "right" }
		)
		local at, size = x + pad, px(72)
		for j, item in parcel.items do
			if j > SHOWN then
				Page.word(sheet, at + px(4), y + px(52), px(60), size, s, `+{#parcel.items - SHOWN}`, {
					colour = Look.dim,
				})
				break
			end
			local count = item.count or 1
			local note = if count > 1 then Sheet.number(count) else nil
			local wide = if note then px(96) else size
			Page.thing(sheet, area, at, y + px(52), wide, size, item.id, note)
			at += wide + px(6)
		end
		if here then
			Look.button(sheet, x + w - pad - px(150), y + px(60), px(150), px(56), s, {
				text = "Collect",
				middle = true,
				action = { name = "collect", arg = parcel.id },
			})
		end
		y += h + px(GAP + 2)
	end
end

function InsuranceLayout.solve(view: View): Sheet.Sheet
	local loaded = view.person ~= nil and view.stash ~= nil
	local sheet, area = Page.start(view.width, view.height, if loaded then { 800, 1272 } else nil, Page.VEIL)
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
