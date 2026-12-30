--!strict
-- A few words beside the mouse: what is under it, or why it can't go there.
local Look = require("./Look")
local Sheet = require("./Sheet")
local Style = require("./Style")

export type Line = { text: string, colour: Style.Colour?, bold: boolean? }

local OFF, ROW, PAD = 22, 27, 12

-- `x` and `y` are where the mouse is.
return function(width: number, height: number, s: number, x: number, y: number, lines: { Line }): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	if #lines == 0 then
		return sheet
	end
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local w = 0
	for _, line in lines do
		w = math.max(w, Look.width(line.text, Look.small, s))
	end
	w += px(PAD * 2)
	local h = #lines * px(ROW) + px(PAD)
	local left = if x + px(OFF) + w > width then x - px(OFF) - w else x + px(OFF)
	local top = math.clamp(y + px(OFF), 0, math.max(0, height - h - 2))
	left = math.max(0, left)
	table.insert(
		sheet,
		{ x = left, y = top, w = w, h = h, fill = Look.back, fade = 0.06, line = Look.line } :: Sheet.Element
	)
	for i, line in lines do
		Look.words(sheet, left + px(PAD), top + px(PAD) // 2 + (i - 1) * px(ROW), w - px(PAD), s, line.text, {
			size = Look.small,
			colour = line.colour,
			bold = line.bold,
		})
	end
	return sheet
end
