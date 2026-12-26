--!strict
-- The settings page: mouse and loudness as bars, and a key for every action.
local Keys = require("../Keys")
local Look = require("./Look")
local Page = require("./Page")
local Settings = require("../Settings")
local Sheet = require("./Sheet")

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

local LEFT, RIGHT = 640, 716 -- how wide the left side is, where the right one starts
local ROW, NUMBER = 78, 90
local COLUMNS = 2

-- A bar for every number, with a knob where it is now.
local function bars(sheet: Sheet.Sheet, view: View, area: Page.Area, y: number, list: any): number
	local s, px = area.s, area.px
	local w = px(LEFT)
	for _, range in list do
		local value = (view.settings :: any)[range.id]
		local count = math.round((range.to - range.from) / range.step) + 1
		local barX, barW = area.x, w - px(NUMBER)
		local each = barW / count
		local at = math.round((value - range.from) / range.step) + 1
		Look.words(sheet, area.x, y, w, s, range.name)
		Page.word(
			sheet,
			area.x + w - px(NUMBER),
			y + px(30),
			px(NUMBER),
			px(40),
			s,
			if range.to == 1 then `{math.round(value * 100)} %` else string.format("%.1f", value),
			{ size = Look.head, bold = true, align = "right" }
		)
		local middle = y + px(50)
		local thick, knob = px(6), px(14)
		local filled = math.floor((at - 0.5) * each)
		Sheet.box(sheet, barX, middle - thick // 2, barW, thick, Look.line, 0.2)
		Sheet.box(sheet, barX, middle - thick // 2, filled, thick, Look.bone)
		Sheet.box(sheet, barX + filled - knob // 2, middle - px(13), knob, px(26), Look.bone)
		-- One place to click for every value there is.
		for i = 1, count do
			table.insert(
				sheet,
				{
					x = barX + (i - 1) * each,
					y = middle - px(20),
					w = each,
					h = px(40),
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
	local step = math.min((area.bottom - y) // rows, px(54))
	local gap, button = px(48), px(176)
	local columnW = (w - gap * (COLUMNS - 1)) // COLUMNS
	for i, action in Keys.ACTIONS do
		local column, row = (i - 1) // rows, (i - 1) % rows
		local left, top = x + column * (columnW + gap), y + row * step
		local on = view.waiting == action.id
		local changed = view.settings.keys[action.id] ~= nil
		Page.word(sheet, left, top, columnW - button, step - px(6), s, action.name, {
			colour = if on then Look.amber else Look.text,
		})
		Look.button(sheet, left + columnW - button, top, button, step - px(6), s, {
			text = if on then "Press a key" else Keys.name(Keys.of(view.settings.keys, action.id)),
			main = on,
			quiet = not on and not changed, -- a bright one is one you changed
			middle = true,
			action = { name = "key", arg = action.id },
		})
	end
end

function SettingsLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height, nil, if view.raid then nil else Page.VEIL)
	local s, px = area.s, area.px
	local w, rightX = px(LEFT), area.x + px(RIGHT)
	local y = Look.heading(sheet, area.x, area.y, w, s, "Mouse")
	y = bars(sheet, view, area, y + px(6), Settings.MOUSE) + px(20)
	y = Look.heading(sheet, area.x, y, w, s, "Volume")
	bars(sheet, view, area, y + px(6), Settings.VOLUME)
	-- At the bottom, away from everything one drags at.
	local half, h = (w - px(12)) // 2, px(60)
	Look.button(sheet, area.x, area.bottom - h, half, h, s, {
		text = "Reset everything",
		middle = true,
		action = { name = "reset", arg = nil },
	})
	Look.button(sheet, area.x + w - half, area.bottom - h, half, h, s, {
		text = if view.raid then "Back to the raid" else "How it works",
		main = view.raid,
		middle = true,
		action = if view.raid then { name = "back", arg = nil } else { name = "go", arg = "intro" },
	})
	local rightW = area.x + area.w - rightX
	y = Look.heading(sheet, rightX, area.y, rightW, s, "Keys", "Click one, then press the new key")
	keys(sheet, view, area, rightX, y + px(4), rightW)
	Page.finish(sheet, view.width, view.height, {
		page = if view.raid then nil else "settings",
		title = "Settings",
		marks = view.marks,
		notes = view.notes,
		news = { view.notice } :: { string },
	})
	return sheet
end

return SettingsLayout
