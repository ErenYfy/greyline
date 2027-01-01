--!strict
-- What the pages of the lobby have in common: the strip with the page's name at
-- the top, the one with all pages along the bottom, news between, and small
-- pieces that several pages use. Everything in it looks as Menu/Look says.
local Items = require("../Items")
local Look = require("./Look")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")

-- The room a page has. `px` turns a length at 1920 x 1080 into pixels.
export type Area = {
	x: number,
	y: number,
	w: number,
	bottom: number,
	s: number,
	px: (length: number) -> number,
}

local Page = {}

Page.WIDTH = 1920 - 2 * Look.EDGE -- of the area, at 1920 x 1080
local WIDER = 420 -- as much more a page gets on a wide screen, like the stash
Page.VEIL = 0.16 -- for a page in the tunnel: enough to tell where one is
local HEAD, FOOT = 24, 20 -- free space under the top strip and above the bottom one
local SOFT = 150 -- how wide the edge is where the dark ends

-- How much wider than usual a page is on this screen, at 1920 x 1080.
function Page.wider(width: number, height: number): number
	return math.clamp(width / math.min(width / 1920, height / 1080) - 1920, 0, WIDER)
end

-- An empty page with both strips still missing: `finish` draws them last, so
-- they lie over anything that scrolls. With `clear` the world behind the page is
-- seen between two places, counted from the left side of the page, or from its
-- right side when they are below zero. `veil` is how much of it is to be seen elsewhere. Through a `hole` (x, y, width and height at
-- 1920) it is seen as it is, and nowhere else.
function Page.start(
	width: number,
	height: number,
	clear: { number }?,
	veil: number?,
	hole: { number }?
): (Sheet.Sheet, Area)
	local sheet: Sheet.Sheet = {}
	local s = math.min(width / 1920, height / 1080)
	local function px(length: number): number
		return math.floor(length * s + 0.5)
	end
	local left = math.floor((width - 1920 * s) / 2)
	local wider = Page.wider(width, height)
	local start = left - math.floor(wider / 2 * s)
	if clear then
		local function place(at: number): number
			return if at < 0 then width - start + px(at) else start + px(at)
		end
		local first, last, soft = place(clear[1]), place(clear[2]), px(SOFT)
		local function edge(x: number, fades: string)
			table.insert(
				sheet,
				{ x = x, y = 0, w = soft, h = height, fill = Look.back, fade = veil or 0.04, fades = fades } :: any
			)
		end
		if first > 0 then
			Sheet.box(sheet, 0, 0, first, height, Look.back, veil or 0.04)
			edge(first, "right")
		end
		if last < width then
			Sheet.box(sheet, last, 0, width - last, height, Look.back, veil or 0.04)
			edge(last - soft, "left")
		end
	elseif hole then
		local x, y, w, h = left + px(hole[1]), px(hole[2]), px(hole[3]), px(hole[4])
		Sheet.box(sheet, 0, 0, width, y, Look.back, veil)
		Sheet.box(sheet, 0, y, x, h, Look.back, veil)
		Sheet.box(sheet, x + w, y, width - x - w, h, Look.back, veil)
		Sheet.box(sheet, 0, y + h, width, height - y - h, Look.back, veil)
	else
		Sheet.box(sheet, 0, 0, width, height, Look.back, veil)
	end
	return sheet,
		{
			x = start + px(Look.EDGE),
			y = px(Look.NAV + HEAD),
			w = px(Page.WIDTH + wider),
			bottom = height - px(Look.NAV + FOOT),
			s = s,
			px = px,
		}
end

export type Finish = {
	page: string?, -- id of the page that is open; nil in a raid, where there are no others
	title: string,
	fact: string?, -- at the right end of the top strip
	marks: number?, -- the same, for what you have
	notes: { [string]: string }?, -- page id: something waits there
	news: { string }?, -- the newest is shown
	side: number?, -- how far the top strip's words stay away from the sides, if not as far as the page
}

function Page.finish(sheet: Sheet.Sheet, width: number, height: number, look: Finish)
	local s = math.min(width / 1920, height / 1080)
	local fact = look.fact or if look.marks then `{Sheet.number(look.marks)} Marks` else nil
	local side = math.floor((width - (1920 + Page.wider(width, height)) * s) / 2)
		+ math.floor(Look.EDGE * s + 0.5)
	Look.top(sheet, width, s, look.title, fact, look.side or side)
	local news = look.news and look.news[#look.news]
	if news then
		local w = math.floor(760 * s)
		Look.words(sheet, (width - w) // 2, math.floor(16 * s), w, s, news, {
			align = "middle",
			colour = Look.amber,
		})
	end
	if look.page then
		Look.nav(sheet, width, height, s, look.page, look.notes)
	end
end

export type Tab = { text: string, action: Sheet.Action }

-- A choice within a page, side by side. Returns where it ends.
function Page.tabs(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	tabs: { Tab },
	active: number
): number
	local gap, h = math.floor(8 * s), math.floor(54 * s)
	local each = (w + gap) // #tabs - gap
	for i, tab in tabs do
		local on = i == active
		table.insert(
			sheet,
			{
				x = x + (i - 1) * (each + gap),
				y = y,
				w = each,
				h = h,
				fill = if on then Look.bone else Look.cell,
				fade = if on then nil else 0.08,
				line = if on then nil else Look.line,
				over = if on then nil else Look.line,
				text = tab.text,
				look = true,
				size = Look.head * s,
				bold = on,
				colour = if on then Look.ink else Look.text,
				align = "middle",
				action = if on then nil else tab.action,
			} :: Sheet.Element
		)
	end
	return y + h
end

-- The same choice in the strip along the top, right of the page's name, as on the
-- stash. Call it after `finish`, which draws that strip.
function Page.chips(sheet: Sheet.Sheet, x: number, s: number, title: string, tabs: { Tab }, active: number)
	local pad, gap, top = math.floor(26 * s), math.floor(6 * s), math.floor(8 * s)
	x += math.ceil(Look.width(title, 34, s) + 44 * s)
	for i, tab in tabs do
		local on = i == active
		local w = math.ceil(Look.width(tab.text, Look.body, s)) + pad * 2
		table.insert(
			sheet,
			{
				x = x,
				y = top,
				w = w,
				h = math.floor(Look.NAV * s) - top * 2,
				fill = if on then Look.bone else Look.cell,
				over = if on then nil else Look.line,
				text = tab.text,
				look = true,
				flat = on,
				size = Look.body * s,
				bold = true,
				colour = if on then Look.ink else Look.text,
				align = "middle",
				action = if on then nil else tab.action,
			} :: Sheet.Element
		)
		x += w + gap
	end
end

-- An item's picture on its tile. `note` is a count or condition on it.
function Page.thing(
	sheet: Sheet.Sheet,
	area: Area,
	x: number,
	y: number,
	w: number,
	h: number,
	id: string,
	note: string?,
	gun: string? -- its parts, from Inventory/Shown
)
	local def = Items.get(id)
	if def then
		Look.tile(sheet, x, y, w, h, area.s, {
			picture = id,
			gun = gun,
			sort = LootRoll.sort(def),
			name = "",
			note = note,
		})
	end
end

export type Line = {
	item: string, -- its picture
	name: string,
	more: string?, -- in small letters under the name
	w: number, -- how far the letters may go
	action: Sheet.Action?,
	chosen: boolean?,
}

-- One line of a list, with a thing's picture and name on it. More goes on its
-- right side.
function Page.line(sheet: Sheet.Sheet, area: Area, x: number, y: number, w: number, h: number, line: Line)
	local s, px = area.s, area.px
	if line.action then
		Look.choice(sheet, x, y, w, h, s, line.chosen == true, line.action)
	else
		Look.surface(sheet, x, y, w, h)
	end
	local pad = px(6)
	local pictureW = math.floor(math.min((h - pad * 2) * 1.7, px(130)))
	local left = x + px(14)
	Page.thing(sheet, area, left, y + pad, pictureW, h - pad * 2, line.item)
	left += pictureW + px(18)
	local room = line.w - (left - x)
	local more = if line.more and line.more ~= "" then line.more else nil
	local letters = math.min(Look.body, Look.body * room / math.max(1, Look.width(line.name, Look.body, s)))
	local high = px(30) + if more then px(26) else 0
	local top = y + (h - high) // 2
	Look.words(sheet, left, top, room, s, line.name, { size = letters, bold = true })
	if more then
		Look.words(sheet, left, top + px(30), room, s, more, { size = Look.small, colour = Look.dim })
	end
end

-- Letters in the middle of a line's height.
function Page.word(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	text: string,
	how: Look.Words?
)
	local words: Look.Words = how or {}
	local size = (words.size or Look.body) * s
	local high = math.ceil(size * 1.2)
	Look.words(sheet, x, y + (h - high) // 2, w, s, text, words)
end

-- A box to tick, `size` high and wide.
function Page.tick(sheet: Sheet.Sheet, area: Area, x: number, y: number, size: number, on: boolean)
	local px = area.px
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = size,
			h = size,
			fill = if on then Look.bone else Look.back,
			line = if on then Look.bone else Look.dim,
		} :: Sheet.Element
	)
	if not on then
		return
	end
	local thick = math.max(2, px(4))
	local function bar(middleX: number, middleY: number, long: number, turn: number)
		table.insert(
			sheet,
			{
				x = math.floor(x + size * middleX - size * long / 2),
				y = math.floor(y + size * middleY - thick / 2),
				w = math.floor(size * long),
				h = thick,
				fill = Look.ink,
				turn = turn,
			} :: Sheet.Element
		)
	end
	bar(0.33, 0.6, 0.36, 45)
	bar(0.6, 0.5, 0.62, -50)
end

export type Title = {
	at: number, -- from the start of the table, in pixels
	w: number,
	text: string,
	align: ("left" | "right" | "middle")?,
	action: Sheet.Action?, -- puts the table in order by it
	order: ("up" | "down")?, -- it is in this order now
}

-- The strip over a table that says what is in its columns.
function Page.titles(
	sheet: Sheet.Sheet,
	area: Area,
	x: number,
	y: number,
	w: number,
	h: number,
	titles: { Title }
)
	local s, px = area.s, area.px
	table.insert(
		sheet,
		{ x = x, y = y, w = w, h = h, fill = Look.cell, fade = 0.1, line = Look.line } :: Sheet.Element
	)
	for _, title in titles do
		local at, wide = x + title.at, title.w
		if title.action then
			table.insert(
				sheet,
				{
					x = at,
					y = y,
					w = wide + px(20),
					h = h,
					fill = Look.cell,
					fade = 1,
					over = Look.line,
					action = title.action,
				} :: Sheet.Element
			)
		end
		Page.word(sheet, at, y, wide, h, s, title.text, {
			size = Look.small,
			bold = title.order ~= nil,
			colour = if title.order then Look.text else Look.dim,
			align = title.align,
		})
		if title.order then
			-- A small arrow right of it, of thin boxes.
			local steps = math.max(4, px(8))
			local left, top = at + wide + px(5), y + (h - steps) // 2
			for i = 1, steps do
				local half = if title.order == "up" then i else steps + 1 - i
				Sheet.box(sheet, left + steps - half, top + i - 1, half * 2, 1, Look.text)
			end
		end
	end
end

-- What a row of a table lies on; every other one is a little darker.
function Page.row(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, odd: boolean)
	Sheet.box(sheet, x, y, w, h, Look.panel, if odd then 0.1 else 0.45)
	Sheet.box(sheet, x, y + h - 1, w, 1, Look.line, 0.5)
end

-- Letters in the middle of a line's height, smaller when they need more room.
function Page.fit(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	text: string,
	how: Look.Words?
)
	local words: Look.Words = if how then table.clone(how) else {}
	local size = words.size or Look.body
	words.size = math.min(size, size * w / math.max(1, Look.width(text, size, s)))
	Page.word(sheet, x, y, w, h, s, text, words)
end

-- Which part of a long list is shown, with a step back and on. Nothing when all
-- of it is there.
function Page.pager(
	sheet: Sheet.Sheet,
	area: Area,
	right: number,
	y: number,
	page: number,
	pages: number,
	action: string
)
	if pages <= 1 then
		return
	end
	local s, w, h = area.s, area.px(110), area.px(44)
	local function step(x: number, text: string, to: number)
		Look.button(sheet, x, y, w, h, s, {
			text = text,
			middle = true,
			action = if to >= 1 and to <= pages then { name = action, arg = to } else nil,
		})
	end
	step(right - w * 3, "Back", page - 1)
	Page.word(sheet, right - w * 2, y, w, h, s, `{page} of {pages}`, { align = "middle" })
	step(right - w, "Next", page + 1)
end

function Page.loading(sheet: Sheet.Sheet, area: Area)
	Look.words(sheet, area.x, area.y, area.w, area.s, "Loading", { colour = Look.dim })
end

-- 7200 is "2 h", 9000 is "2 h 30 min", 200000 is "2 days 7 h".
function Page.time(seconds: number): string
	local minutes = math.max(1, math.ceil(seconds / 60))
	local hours, days = minutes // 60, minutes // 1440
	if days > 0 then
		return `{days} {if days == 1 then "day" else "days"} {hours % 24} h`
	elseif hours > 0 then
		return if minutes % 60 == 0 then `{hours} h` else `{hours} h {minutes % 60} min`
	end
	return `{minutes} min`
end

return Page
