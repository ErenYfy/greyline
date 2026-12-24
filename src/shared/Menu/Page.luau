--!strict
-- What every page of the lobby has in common: title, the way back, news lines.
local Sheet = require("./Sheet")
local Style = require("./Style")

export type Frame = { x: number, y: number, w: number, bottom: number }

local Page = {}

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

function Page.loading(sheet: Sheet.Sheet, frame: Frame)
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
