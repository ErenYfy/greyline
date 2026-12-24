--!strict
-- The short list of things to say, at the left edge of the screen, and above it
-- what was said nearby.
local Callouts = require("../Callouts")
local Sheet = require("./Sheet")
local Style = require("./Style")

local CalloutLayout = {}

local ROW = 24
local LEFT = 28
local ABOVE = 130 -- how far above the middle the last line stands

-- Page 0 is closed.
function CalloutLayout.solve(number: number, height: number, said: { Callouts.Said }): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	for i, line in said do
		local y = math.floor(height / 2) - ABOVE - (#said - i + 1) * (ROW + 4)
		local who = #line.who * 8 + 16
		Sheet.box(sheet, LEFT, y, who + #line.text * 8 + 20, ROW, Style.back, 0.35)
		Sheet.text(sheet, LEFT + 10, y + 3, who, line.who, { size = 14, bold = true, colour = Style.accent })
		Sheet.text(sheet, LEFT + 10 + who, y + 3, 260, line.text, { size = 14 })
	end
	local lines = Callouts.PAGES[number]
	if lines == nil then
		return sheet
	end
	local w, h = 230, 18 + (#lines + 1) * ROW
	local x, y = LEFT, math.floor(height / 2 - h / 2)
	Sheet.box(sheet, x, y, w, h, Style.back, 0.25)
	for i, line in lines do
		Sheet.text(sheet, x + 14, y + 8 + (i - 1) * ROW, 20, `{i}`, { size = 14, colour = Style.accent })
		Sheet.text(sheet, x + 36, y + 8 + (i - 1) * ROW, w - 44, line.text, { size = 14 })
	end
	local more = if Callouts.PAGES[number + 1] then "[K]  More" else "[K]  Close"
	Sheet.text(sheet, x + 14, y + 10 + #lines * ROW, w - 28, more, { size = 13, colour = Style.dim })
	return sheet
end

return CalloutLayout
