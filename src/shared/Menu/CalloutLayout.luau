--!strict
-- The short list of things to say, at the left edge of the screen, and above it
-- what was said nearby.
local Callouts = require("../Callouts")
local Look = require("./Look")
local Sheet = require("./Sheet")

local CalloutLayout = {}

-- Pixels at 1920 x 1080.
local ROW = 36
local LEFT = 48
local ABOVE = 190 -- how far above the middle the last line stands

-- Page 0 is closed.
function CalloutLayout.solve(number: number, height: number, said: { Callouts.Said }): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = math.max(0.6, height / 1080)
	local row, x, middle = math.floor(ROW * s), math.floor(LEFT * s), math.floor(height / 2)
	if #said > 0 then
		local h = #said * row
		Look.shade(sheet, 0, middle - ABOVE * s - h - 14 * s, 720 * s, h + 28 * s, "right")
	end
	for i, line in said do
		local y = middle - math.floor(ABOVE * s) - (#said - i + 1) * row
		local who = Look.width(line.who, Look.body, s) + math.floor(24 * s)
		Look.words(sheet, x, y, who, s, line.who, { colour = Look.dim })
		Look.words(sheet, x + who, y, 340 * s, s, line.text, { bold = true })
	end
	local lines = Callouts.PAGES[number]
	if lines == nil then
		return sheet
	end
	local h = (#lines + 1) * row
	local y = middle - math.floor(h / 2)
	Look.shade(sheet, 0, y - 12 * s, 620 * s, h + 24 * s, "right")
	for i, line in lines do
		local at = y + (i - 1) * row
		Look.words(sheet, x, at, 34 * s, s, `{i}`, { bold = true })
		Look.words(sheet, x + 40 * s, at, 420 * s, s, line.text)
	end
	local more = if Callouts.PAGES[number + 1] then "[K]  More" else "[K]  Close"
	Look.words(sheet, x, y + #lines * row, 420 * s, s, more, { colour = Look.dim })
	return sheet
end

return CalloutLayout
