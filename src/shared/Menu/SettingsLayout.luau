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
}

local SettingsLayout = {}

local ROW = 44
local LABEL = 130
local NUMBER = 60

local function bars(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number, list: any): number
	for _, range in list do
		local value = (view.settings :: any)[range.id]
		local count = math.round((range.to - range.from) / range.step) + 1
		local barX, barW = x + LABEL, w - LABEL - NUMBER
		local each = barW / count
		Sheet.text(sheet, x, y + 8, LABEL, range.name, { size = 15 })
		Sheet.box(sheet, barX, y + 14, barW, 8, Style.cell)
		local at = math.round((value - range.from) / range.step) + 1
		Sheet.box(sheet, barX, y + 14, each * at, 8, Style.accent)
		Sheet.text(
			sheet,
			x + w - NUMBER,
			y + 8,
			NUMBER,
			if range.to == 1 then `{math.round(value * 100)}%` else string.format("%.1f", value),
			{ size = 15, align = "right" }
		)
		-- One place to click for every value there is.
		for i = 1, count do
			table.insert(
				sheet,
				{
					x = barX + (i - 1) * each,
					y = y,
					w = each,
					h = ROW - 8,
					action = {
						name = "set",
						arg = { id = range.id, value = range.from + (i - 1) * range.step },
					},
				} :: Sheet.Element
			)
		end
		y += ROW
	end
	return y
end

local function keys(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number, bottom: number)
	local columns = 2
	local rows = math.ceil(#Keys.ACTIONS / columns)
	local step = math.clamp((bottom - y) // rows, 24, 38)
	local columnW = (w - 28) // columns
	for i, action in Keys.ACTIONS do
		local column, row = (i - 1) // rows, (i - 1) % rows
		local left, top = x + column * (columnW + 28), y + row * step
		local on = view.waiting == action.id
		local key = Keys.of(view.settings.keys, action.id)
		local changed = view.settings.keys[action.id] ~= nil
		Sheet.text(sheet, left, top + (step - 24) // 2, columnW - 120, action.name, { size = 14 })
		Sheet.button(
			sheet,
			left + columnW - 116,
			top,
			116,
			step - 5,
			if on then "Press a key" else Keys.name(key),
			{ name = "key", arg = action.id },
			{
				size = 14,
				bold = on,
				fill = if on then Style.accent else nil,
				colour = if changed then Style.accent else nil,
			}
		)
	end
end

function SettingsLayout.solve(view: View): Sheet.Sheet
	local sheet, frame = Page.new(view.width, view.height, "Settings", { view.notice } :: { string })
	local gap = 56
	local leftW = math.floor((frame.w - gap) * 0.42)
	local rightX, rightW = frame.x + leftW + gap, frame.w - gap - leftW
	local y = frame.y
	y = Widgets.heading(sheet, frame.x, y, leftW, 1, "MOUSE")
	y = bars(sheet, view, frame.x, y + 4, leftW, Settings.MOUSE) + 18
	y = Widgets.heading(sheet, frame.x, y, leftW, 1, "VOLUME")
	y = bars(sheet, view, frame.x, y + 4, leftW, Settings.VOLUME) + 18
	Sheet.button(
		sheet,
		frame.x,
		y,
		190,
		34,
		"Reset everything",
		{ name = "reset", arg = nil },
		{ size = 14 }
	)
	Sheet.button(
		sheet,
		frame.x + 200,
		y,
		190,
		34,
		"Show the hints again",
		if view.settings.hints > 0 then { name = "hints", arg = nil } else nil,
		{ size = 14 }
	)
	local keysY =
		Widgets.heading(sheet, rightX, frame.y, rightW, 1, "KEYS", "Click one, then press the new key")
	keys(sheet, view, rightX, keysY + 4, rightW, frame.bottom)
	return sheet
end

return SettingsLayout
