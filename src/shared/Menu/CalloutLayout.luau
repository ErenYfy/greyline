--!strict
-- The short list of things to say, at the left edge of the screen.
local Sheet = require("./Sheet")
local Style = require("./Style")
local Voices = require("../Voices")

local CalloutLayout = {}

local ROW = 24

-- Page 0 is closed.
function CalloutLayout.solve(number: number, height: number): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local lines = Voices.PAGES[number]
	if lines == nil then
		return sheet
	end
	local w, h = 230, 18 + (#lines + 1) * ROW
	local x, y = 28, math.floor(height / 2 - h / 2)
	Sheet.box(sheet, x, y, w, h, Style.back, 0.25)
	for i, line in lines do
		Sheet.text(sheet, x + 14, y + 8 + (i - 1) * ROW, 20, `{i}`, { size = 14, colour = Style.accent })
		Sheet.text(sheet, x + 36, y + 8 + (i - 1) * ROW, w - 44, line.text, { size = 14 })
	end
	local more = if Voices.PAGES[number + 1] then "[K]  More" else "[K]  Close"
	Sheet.text(sheet, x + 14, y + 10 + #lines * ROW, w - 28, more, { size = 13, colour = Style.dim })
	return sheet
end

return CalloutLayout
