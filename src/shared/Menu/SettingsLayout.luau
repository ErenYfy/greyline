--!strict
-- The settings page: mouse and loudness as bars, and a key for every action.
local Keys = require("../Keys")
local Page = require("./Page")
local Settings = require("../Settings")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Widgets = require("./Widgets")

export type View = {
	width: number,
	height: number,
	settings: Settings.Settings,
	waiting: string?, -- the action whose new key is asked for
	notice: string?,
	raid: boolean?, -- open over a raid, where there are no other pages
	marks: number?,
	notes: { [string]: string }?,
}

local SettingsLayout = {}

local ROW, LABEL, NUMBER = 46, 150, 64
local COLUMNS = 2

local function bars(sheet: Sheet.Sheet, view: View, area: Page.Area, y: number, w: number, list: any): number
	local s, px = area.s, area.px
	for _, range in list do
		local value = (view.settings :: any)[range.id]
		local count = math.round((range.to - range.from) / range.step) + 1
		local barX, barW = area.x + px(LABEL), w - px(LABEL + NUMBER)
		local each = barW / count
		local at = math.round((value - range.from) / range.step) + 1
		Sheet.text(sheet, area.x, y + px(8), px(LABEL), range.name, { size = 15 * s })
		Sheet.box(sheet, barX, y + px(16), barW, px(8), Style.cell)
		Sheet.box(sheet, barX, y + px(16), each * at, px(8), Style.accent)
		Sheet.text(
			sheet,
			area.x + w - px(NUMBER),
			y + px(8),
			px(NUMBER),
			if range.to == 1 then `{math.round(value * 100)}%` else string.format("%.1f", value),
			{ size = 15 * s, align = "right" }
		)
		-- One place to click for every value there is.
		for i = 1, count do
			table.insert(
				sheet,
				{
					x = barX + (i - 1) * each,
					y = y,
					w = each,
					h = px(ROW - 6),
					action = {
						name = "set",
						arg = { id = range.id, value = range.from + (i - 1) * range.step },
					},
				} :: Sheet.Element
			)
		end
		y += px(ROW)
	end
	return y
end

local function keys(sheet: Sheet.Sheet, view: View, area: Page.Area, x: number, y: number, w: number)
	local s, px = area.s, area.px
	local rows = math.ceil(#Keys.ACTIONS / COLUMNS)
	local step = math.min((area.bottom - y) // rows, px(46))
	local gap, button = px(48), px(140)
	local columnW = (w - gap * (COLUMNS - 1)) // COLUMNS
	for i, action in Keys.ACTIONS do
		local column, row = (i - 1) // rows, (i - 1) % rows
		local left, top = x + column * (columnW + gap), y + row * step
		local on = view.waiting == action.id
		local key = Keys.of(view.settings.keys, action.id)
		local changed = view.settings.keys[action.id] ~= nil
		Sheet.text(sheet, left, top + px(9), columnW - button, action.name, { size = 15 * s })
		Sheet.button(
			sheet,
			left + columnW - button,
			top,
			button,
			step - px(6),
			if on then "Press a key" else Keys.name(key),
			{ name = "key", arg = action.id },
			{
				size = 14 * s,
				bold = on,
				fill = if on then Style.accent else nil,
				colour = if changed then Style.accent else nil,
			}
		)
	end
end

function SettingsLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height)
	local s, px = area.s, area.px
	local gap = px(64)
	local leftW = math.floor((area.w - gap) * 0.36)
	local rightX, rightW = area.x + leftW + gap, area.w - gap - leftW
	local y = Widgets.heading(sheet, area.x, area.y, leftW, s, "MOUSE")
	y = bars(sheet, view, area, y + px(4), leftW, Settings.MOUSE) + px(22)
	y = Widgets.heading(sheet, area.x, y, leftW, s, "VOLUME")
	y = bars(sheet, view, area, y + px(4), leftW, Settings.VOLUME) + px(26)
	local half = (leftW - px(12)) // 2
	local function button(place: number, text: string, action: Sheet.Action?, fill: Style.Colour?)
		local x = area.x + (place % 2) * (half + px(12))
		Sheet.button(
			sheet,
			x,
			y + place // 2 * px(48),
			half,
			px(38),
			text,
			action,
			{ size = 14 * s, fill = fill }
		)
	end
	button(0, "Reset everything", { name = "reset", arg = nil })
	button(1, "Show the hints again", if view.settings.hints > 0 then { name = "hints", arg = nil } else nil)
	if view.raid then
		button(2, "Back to the raid", { name = "back", arg = nil }, Style.accent)
	else
		button(2, "How it works", { name = "go", arg = "intro" })
	end
	y = Widgets.heading(sheet, rightX, area.y, rightW, s, "KEYS", "Click one, then press the new key")
	keys(sheet, view, area, rightX, y + px(4), rightW)
	if view.raid then
		Widgets.bar(sheet, view.width, s, { { text = "SETTINGS" } }, 1)
		local foot = Widgets.foot(sheet, view.width, view.height, s, {})
		Sheet.text(
			sheet,
			px(40),
			foot + px(18),
			area.w,
			view.notice or "",
			{ size = 14 * s, colour = Style.accent }
		)
	else
		Page.finish(sheet, view.width, view.height, {
			page = "settings",
			marks = view.marks,
			notes = view.notes,
			news = { view.notice } :: { string },
		})
	end
	return sheet
end

return SettingsLayout
