--!strict
-- What every page of the lobby has in common: the bar with all pages along the
-- top, the foot, news, and small pieces that several pages use.
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Widgets = require("./Widgets")

export type Frame = { x: number, y: number, w: number, bottom: number }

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

Page.WIDTH = 1840 -- of the area, at 1920 x 1080
local HEAD, FOOT = 34, 26 -- free space under the bar and above the foot

-- Every page, in the order of the tabs. The ids are those of client/LobbyScreen.
local TABS: { { id: string, name: string } } = {
	{ id = "raid", name = "RAID" },
	{ id = "stash", name = "STASH" },
	{ id = "traders", name = "TRADERS" },
	{ id = "hideout", name = "HIDEOUT" },
	{ id = "guns", name = "GUNSMITH" },
	{ id = "quests", name = "QUESTS" },
	{ id = "market", name = "MARKET" },
	{ id = "insurance", name = "INSURANCE" },
	{ id = "uniform", name = "UNIFORM" },
}

local MOST_NEWS = 3
local LINE = 24

-- Returns the sheet and the room that is left for the page itself.
function Page.new(width: number, height: number, title: string, news: { string }): (Sheet.Sheet, Frame)
	local sheet: Sheet.Sheet = {}
	table.insert(
		sheet,
		{ x = 0, y = 0, w = width, h = height, fill = Style.panel, low = Style.back } :: Sheet.Element
	)
	local edge = math.clamp(math.floor(width * 0.06), 20, 120)
	local top = math.clamp(math.floor(height * 0.06), 30, 70)
	local w = math.min(1180, width - edge * 2)
	Sheet.text(sheet, edge, top, 600, string.upper(title), { size = 26, bold = true, spaced = true })
	Sheet.box(sheet, edge, top + 44, w, 1, Style.accent, 0.7)
	Sheet.button(sheet, edge + w - 110, top + 2, 110, 34, "Back", { name = "back", arg = nil }, { size = 15 })
	local bottom = height - 14 - MOST_NEWS * LINE
	for i = math.max(1, #news - MOST_NEWS + 1), #news do
		local y = height - 14 - (#news - i + 1) * LINE
		Sheet.text(sheet, edge, y, w, news[i], { size = 15, colour = Style.accent })
	end
	return sheet, { x = edge, y = top + 62, w = w, bottom = bottom }
end

-- An empty page with the bar and the foot still missing: `finish` draws them
-- last, so they lie over anything that scrolls.
function Page.start(width: number, height: number): (Sheet.Sheet, Area)
	local sheet: Sheet.Sheet = {}
	Sheet.box(sheet, 0, 0, width, height, Style.back)
	local s = math.min(width / 1920, height / 1080)
	local function px(length: number): number
		return math.floor(length * s + 0.5)
	end
	local w = px(Page.WIDTH)
	return sheet,
		{
			x = (width - w) // 2,
			y = px(Widgets.BAR + HEAD),
			w = w,
			bottom = height - px(Widgets.BAR + FOOT),
			s = s,
			px = px,
		}
end

export type Finish = {
	page: string, -- id of the page that is open
	marks: number?,
	notes: { [string]: string }?, -- page id: something waits there
	news: { string }?,
	keys: { Widgets.Key }?,
}

function Page.finish(sheet: Sheet.Sheet, width: number, height: number, look: Finish)
	local s = math.min(width / 1920, height / 1080)
	local tabs: { Widgets.Tab } = {}
	local active = 0
	for i, tab in TABS do
		local action: Sheet.Action = if tab.id == "raid"
			then { name = "back", arg = nil }
			else { name = "go", arg = tab.id }
		tabs[i] = {
			text = tab.name,
			action = if tab.id == look.page then nil else action,
			note = if look.notes then look.notes[tab.id] else nil,
		}
		if tab.id == look.page then
			active = i
		end
	end
	Widgets.bar(sheet, width, s, tabs, active, if look.marks then Sheet.number(look.marks) else nil)
	local top = Widgets.foot(sheet, width, height, s, look.keys or {})
	local news = look.news or {}
	local first = math.max(1, #news - 1) -- the last two
	local h = (height - top) / (#news - first + 2)
	for i = first, #news do
		local text = 14 * s
		local y = top + h * (i - first + 1) - text * 0.8
		Sheet.text(sheet, math.floor(40 * s), math.floor(y), math.floor(width * 0.6), news[i], {
			size = text,
			colour = Style.accent,
		})
	end
end

-- A row of quiet switches, for a choice within a page. Returns where it ends.
function Page.chips(
	sheet: Sheet.Sheet,
	area: Area,
	x: number,
	y: number,
	w: number,
	inRow: number,
	chips: { { text: string, action: Sheet.Action } },
	active: number
): number
	local gap, h = area.px(6), area.px(30)
	local step = (w + gap) / inRow
	for i, chip in chips do
		local on, column = i == active, (i - 1) % inRow
		table.insert(
			sheet,
			{
				x = x + math.floor(column * step),
				y = y + (i - 1) // inRow * (h + gap),
				w = math.floor((column + 1) * step) - math.floor(column * step) - gap,
				h = h,
				fill = if on then Style.cell else Style.panel,
				low = if on then Style.cellLow else Style.back,
				line = if on then Style.accent else Style.line,
				text = chip.text,
				size = 13 * area.s,
				colour = if on then Style.accentHigh else Style.dim,
				align = "middle",
				bold = on,
				action = chip.action,
			} :: Sheet.Element
		)
	end
	return y + math.ceil(#chips / inRow) * (h + gap)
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
	note: string?
)
	local def = Items.get(id)
	if def then
		Widgets.tile(sheet, x, y, w, h, area.s, {
			picture = id,
			sort = LootRoll.sort(def),
			name = "",
			note = note,
		})
	end
end

function Page.loading(sheet: Sheet.Sheet, frame: { x: number, y: number, w: number })
	Sheet.text(sheet, frame.x, frame.y, frame.w, "Loading", { size = 16, colour = Style.dim })
end

-- 9000 is "2 h 30 min", 200000 is "2 days 7 h".
function Page.time(seconds: number): string
	local minutes = math.max(1, math.ceil(seconds / 60))
	local hours, days = minutes // 60, minutes // 1440
	if days > 0 then
		return `{days} {if days == 1 then "day" else "days"} {hours % 24} h`
	elseif hours > 0 then
		return `{hours} h {minutes % 60} min`
	end
	return `{minutes} min`
end

return Page
