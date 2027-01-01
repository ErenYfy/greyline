--!strict
-- The settings page: everything one drags or switches on one page, and the keys
-- on a second one. In rows, the name on the left and what it is set to on the right.
local Keys = require("../Keys")
local Look = require("./Look")
local Pad = require("../Pad")
local Page = require("./Page")
local Settings = require("../Settings")
local Sheet = require("./Sheet")

export type Tab = "game" | "graphics" | "keys"

export type View = {
	width: number,
	height: number,
	settings: Settings.Settings,
	tab: Tab?,
	level: number?, -- how much is drawn now, 1 to 3
	frames: number?, -- pictures in the last second
	pad: boolean?, -- a controller is used: the keys page shows its buttons
	waiting: string?, -- the action whose new key is asked for
	notice: string?,
	raid: boolean?, -- open over a raid, where there are no other pages
	quit: { practice: boolean?, sure: boolean? }?, -- the raid can be given up; whether that was clicked once
	marks: number?,
	notes: { [string]: string }?,
}

local SettingsLayout = {}

SettingsLayout.TABS = {
	{ id = "game", name = "Game and sound" },
	{ id = "graphics", name = "Graphics" },
	{ id = "keys", name = "Controls" },
} :: { { id: Tab, name: string } }

-- What of Settings stands on a tab.
function SettingsLayout.on(tab: Tab): { string }
	local lists: { { any } } = if tab == "game"
		then { Settings.MOUSE, Settings.VOLUME, Settings.SCREEN, Settings.SWITCHES }
		elseif tab == "graphics" then { Settings.VIEW, Settings.RATE, Settings.DRAWN }
		else { { { id = "keys" } } }
	local ids = {}
	for _, list in lists do
		for _, each in list do
			table.insert(ids, each.id)
		end
	end
	return ids
end

local BAR, NUMBER = 440, 96 -- what is at a row's right end, and the number there
local CHOICE = 520 -- the same for one of more than two
local ROW = 98
local LEVELS = { "low", "medium", "high" }
local GAP, UNDER = 44, 34 -- between lists side by side, and one over the other

-- Where a list goes.
type Column = { x: number, w: number }

local function rowOf(sheet: Sheet.Sheet, area: Page.Area, at: Column, y: number, name: string, hint: string?)
	local s, px = area.s, area.px
	local h = px(ROW)
	Look.surface(sheet, at.x, y, at.w, h - px(6))
	local left, w = at.x + px(22), at.w - px(BAR + 60)
	if hint then
		Look.words(sheet, left, y + px(15), w, s, name, { size = 27, bold = true })
		Look.words(sheet, left, y + px(51), w, s, hint, { size = 21, colour = Look.dim })
	else
		Page.word(sheet, left, y, w, h - px(6), s, name, { size = 27, bold = true })
	end
end

-- A bar for a number, with a knob where it is now.
local function bar(
	sheet: Sheet.Sheet,
	view: View,
	area: Page.Area,
	x: number,
	y: number,
	range: Settings.Range,
	w: number
)
	local s, px = area.s, area.px
	local value = (view.settings :: any)[range.id]
	local count = math.round((range.to - range.from) / range.step) + 1
	local barW = w - px(NUMBER)
	local each = barW / count
	local at = math.round((value - range.from) / range.step) + 1
	local middle = y + px(ROW - 6) // 2
	local text = if range.unit == "%"
		then `{math.round(value * 100)} %`
		elseif range.unit then `{math.round(value)}{range.unit}`
		else string.format("%.1f", value)
	Page.word(sheet, x + barW, y, w - barW, px(ROW - 6), s, text, { bold = true, align = "right" })
	local thick, knob = px(6), px(14)
	local filled = math.floor((at - 0.5) * each)
	Sheet.box(sheet, x, middle - thick // 2, barW, thick, Look.line, 0.2)
	Sheet.box(sheet, x, middle - thick // 2, filled, thick, Look.bone)
	-- Where it is without having been changed.
	local usual = math.floor((math.round((range.usual - range.from) / range.step) + 0.5) * each)
	Sheet.box(sheet, x + usual - 1, middle + px(12), math.max(2, px(2)), px(8), Look.dim)
	Sheet.box(sheet, x + filled - knob // 2, middle - px(13), knob, px(26), Look.bone)
	-- One place to click for every value there is.
	for i = 1, count do
		table.insert(
			sheet,
			{
				x = x + (i - 1) * each,
				y = middle - px(22),
				w = each,
				h = px(44),
				action = {
					name = "set",
					arg = { id = range.id, value = range.from + (i - 1) * range.step },
				},
			} :: Sheet.Element
		)
	end
end

local function bars(
	sheet: Sheet.Sheet,
	view: View,
	area: Page.Area,
	at: Column,
	y: number,
	title: string,
	list: { Settings.Range }
): number
	local px = area.px
	y = Look.heading(sheet, at.x, y, at.w, area.s, title) + px(6)
	for _, range in list do
		rowOf(sheet, area, at, y, range.name, range.hint)
		bar(sheet, view, area, at.x + at.w - px(BAR + 22), y, range, px(BAR))
		y += px(ROW)
	end
	return y + px(UNDER - 6)
end

-- One of two, side by side.
local function switches(
	sheet: Sheet.Sheet,
	view: View,
	area: Page.Area,
	at: Column,
	y: number,
	title: string,
	list: { Settings.Switch }
): number
	local s, px = area.s, area.px
	y = Look.heading(sheet, at.x, y, at.w, s, title) + px(6)
	for _, each in list do
		rowOf(sheet, area, at, y, each.name, each.hint)
		local on = (view.settings :: any)[each.id] == true
		local w = px(BAR) // 2
		local from = at.x + at.w - px(BAR + 22)
		for i, text in { each.off, each.on } do
			local mine = on == (i == 2)
			Look.button(sheet, from + (i - 1) * w, y + px(18), w - px(4), px(ROW - 42), s, {
				text = text,
				middle = true,
				main = mine,
				quiet = not mine,
				action = { name = "set", arg = { id = each.id, value = i == 2 } },
			})
		end
		y += px(ROW)
	end
	return y + px(UNDER - 6)
end

-- One of some, side by side.
local function choices(
	sheet: Sheet.Sheet,
	view: View,
	area: Page.Area,
	at: Column,
	y: number,
	title: string,
	note: string?,
	list: { Settings.Choice }
)
	local s, px = area.s, area.px
	y = Look.heading(sheet, at.x, y, at.w, s, title, note) + px(6)
	for _, each in list do
		rowOf(sheet, area, at, y, each.name, each.hint)
		local now = (view.settings :: any)[each.id]
		local w = px(CHOICE) // #each.options
		local from = at.x + at.w - px(CHOICE + 22)
		for i, text in each.options do
			local mine = now == i - 1
			Look.button(sheet, from + (i - 1) * w, y + px(18), w - px(4), px(ROW - 42), s, {
				text = text,
				size = Look.small,
				middle = true,
				main = mine,
				quiet = not mine,
				action = { name = "set", arg = { id = each.id, value = i - 1 } },
			})
		end
		y += px(ROW)
	end
end

-- What a bar is dragged to: the value of the place next to `x` in the page as it
-- is drawn.
function SettingsLayout.slide(sheet: Sheet.Sheet, id: string, x: number): number?
	local nearest, value = math.huge, nil
	for _, e in sheet do
		local action = e.action
		if action and action.name == "set" and action.arg.id == id then
			local off = math.abs(e.x + e.w / 2 - x)
			if off < nearest then
				nearest, value = off, action.arg.value
			end
		end
	end
	return value
end

local HEADING = 1.5 -- rows: what a second heading in a column takes

local function keys(sheet: Sheet.Sheet, view: View, area: Page.Area, x: number, y: number, w: number)
	local s, px = area.s, area.px
	local most, count, columns = 0, 0, 0
	for _, group in Keys.GROUPS do
		if group.under then
			count += HEADING
		else
			count, columns = 0, columns + 1
		end
		for _, action in Keys.ACTIONS do
			count += if action.group == group.id then 1 else 0
		end
		for _, other in Keys.FIXED do
			count += if other.group == group.id then 1 else 0
		end
		most = math.max(most, count)
	end
	local gap, button = px(GAP), px(if view.pad then 220 else 170)
	local columnW = (w - gap * (columns - 1)) // columns
	local top = y + px(48)
	local step = math.min((area.bottom - px(76) - top) / most, px(58)) // 1
	local left, at = x - columnW - gap, top
	for _, group in Keys.GROUPS do
		if group.under then
			at += math.floor(step * HEADING)
			Look.heading(sheet, left, at - px(48), columnW, s, group.name)
		else
			left, at = left + columnW + gap, top
			Look.heading(sheet, left, y, columnW, s, group.name)
		end
		for _, action in Keys.ACTIONS do
			if action.group ~= group.id then
				continue
			end
			local on = view.waiting == action.id
			local changed = view.settings.keys[action.id] ~= nil
			Look.surface(sheet, left, at, columnW, step - px(6))
			Page.word(sheet, left + px(14), at, columnW - button - px(22), step - px(6), s, action.name, {
				colour = if on then Look.amber else Look.text,
			})
			if view.pad then
				local words = Pad.label(action.id) or "None"
				Page.word(sheet, left + columnW - button, at, button, step - px(6), s, words, {
					colour = if Pad.label(action.id) then Look.text else Look.dim,
					align = "middle",
				})
				at += step
				continue
			end
			Look.button(sheet, left + columnW - button, at, button, step - px(6), s, {
				text = if on then "Press a key" else Keys.names(view.settings.keys, action.id),
				main = on,
				quiet = not on and not changed, -- a bright one is one you changed
				middle = true,
				action = { name = "key", arg = action.id },
			})
			at += step
		end
		for _, other in Keys.FIXED do
			if other.group ~= group.id then
				continue
			end
			Look.surface(sheet, left, at, columnW, step - px(6))
			Page.word(sheet, left + px(14), at, columnW - button - px(22), step - px(6), s, other.name)
			Page.word(
				sheet,
				left + columnW - button,
				at,
				button,
				step - px(6),
				s,
				if view.pad then Pad.plain(other.pad) else Keys.plain(other.key),
				{
					colour = if view.pad then Look.text else Look.dim,
					align = "middle",
				}
			)
			at += step
		end
	end
end

function SettingsLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height, nil, if view.raid then nil else Page.VEIL)
	local s, px = area.s, area.px
	local tab: Tab = view.tab or "game"
	local x, w = area.x, area.w
	if tab == "game" then
		local half = (w - px(GAP)) // 2
		local left: Column, right: Column = { x = x, w = half }, { x = x + w - half, w = half }
		local y = bars(sheet, view, area, left, area.y, "Mouse and controller", Settings.MOUSE)
		switches(sheet, view, area, left, y, "On the screen in a raid", Settings.SCREEN)
		y = bars(sheet, view, area, right, area.y, "Sound", Settings.VOLUME)
		switches(sheet, view, area, right, y, "Hold or press", Settings.SWITCHES)
	elseif tab == "graphics" then
		local half = (w - px(GAP)) // 2
		local left: Column, right: Column = { x = x, w = half }, { x = x + w - half, w = half }
		local y = bars(sheet, view, area, left, area.y, "What you see", Settings.VIEW)
		switches(sheet, view, area, left, y, "How fast it runs", Settings.RATE)
		local note = if view.level
			then `Now {LEVELS[view.level]}, {view.frames or 0} frames a second`
			else nil
		choices(sheet, view, area, right, area.y, "How much is drawn", note, Settings.DRAWN)
	else
		keys(sheet, view, area, x, area.y, w)
	end
	-- At the bottom, away from everything one drags at.
	local h, wide = px(56), px(300)
	local foot = area.bottom - h
	Look.button(sheet, x, foot, wide, h, s, {
		text = "Reset this page",
		middle = true,
		quiet = true,
		action = { name = "reset", arg = nil },
	})
	if tab == "keys" then
		Page.word(
			sheet,
			x + wide,
			foot,
			w - (if view.quit then 3 else 2) * wide,
			h,
			s,
			if view.pad
				then "The right stick looks around. These stay as they are"
				else "Click a key, then press the new one",
			{
				colour = Look.dim,
				align = "middle",
			}
		)
	end
	local quit = view.quit
	if quit then
		local words = if quit.practice then "End the practice" else "Give up the raid"
		Look.button(sheet, x + w - wide * 2 - px(12), foot, wide, h, s, {
			text = if not quit.sure
				then words
				elseif quit.practice then "Sure? Nothing is lost"
				else "Sure? You lose it all",
			middle = true,
			quiet = not quit.sure,
			action = { name = "quit", arg = nil },
		})
	end
	Look.button(sheet, x + w - wide, foot, wide, h, s, {
		text = if view.raid then "Back to the raid" else "How it works",
		main = view.raid,
		middle = true,
		action = if view.raid then { name = "back", arg = nil } else { name = "go", arg = "intro" },
	})
	Page.finish(sheet, view.width, view.height, {
		page = if view.raid then nil else "settings",
		title = "Settings",
		marks = view.marks,
		notes = view.notes,
		news = { view.notice } :: { string },
	})
	local tabs, active = {}, 1
	for i, each in SettingsLayout.TABS do
		table.insert(tabs, { text = each.name, action = { name = "tab", arg = each.id } })
		active = if each.id == tab then i else active
	end
	Page.chips(sheet, x, s, "Settings", tabs, active)
	return sheet
end

return SettingsLayout
