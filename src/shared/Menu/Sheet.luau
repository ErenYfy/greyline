--!strict
-- A screen as plain data: boxes and lines of text at pixel positions. Layouts
-- make sheets, client/SheetView draws them, and previews draw them without Studio.
local Style = require("./Style")

export type Action = { name: string, arg: any }

export type Element = {
	x: number,
	y: number,
	w: number,
	h: number,
	fill: Style.Colour?,
	fade: number?, -- transparency of the fill
	line: Style.Colour?, -- outline
	text: string?,
	size: number?,
	colour: Style.Colour?,
	align: ("left" | "right" | "middle")?,
	bold: boolean?,
	round: number?, -- radius of the corners
	turn: number?, -- degrees, around the middle
	picture: string?, -- name in Items/Pictures; nothing is drawn when it isn't there
	turned: boolean?, -- the picture stands on its side
	action: Action?, -- what a click does
	cover: boolean?, -- nothing under it can be clicked
	within: { top: number, bottom: number }?, -- clicks only count between these
}

export type Sheet = { Element }

local Sheet = {}

function Sheet.box(
	sheet: Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	fill: Style.Colour,
	fade: number?
)
	table.insert(sheet, { x = x, y = y, w = w, h = h, fill = fill, fade = fade } :: Element)
end

type Words = { size: number, colour: Style.Colour?, align: ("left" | "right" | "middle")?, bold: boolean? }

-- One line of text; `y` is its top.
function Sheet.text(sheet: Sheet, x: number, y: number, w: number, text: string, words: Words)
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = w,
			h = words.size + 6,
			text = text,
			size = words.size,
			colour = words.colour or Style.text,
			align = words.align or "left",
			bold = words.bold,
		} :: Element
	)
end

type Look = { size: number, fill: Style.Colour?, colour: Style.Colour?, bold: boolean? }

-- Without an action it is drawn as something that can't be clicked now.
function Sheet.button(
	sheet: Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	text: string,
	action: Action?,
	look: Look
)
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = w,
			h = h,
			fill = if action then look.fill or Style.cell else Style.panel,
			line = Style.line,
			text = text,
			size = look.size,
			colour = if action then look.colour or Style.text else Style.dim,
			align = "middle",
			bold = look.bold,
			action = action,
		} :: Element
	)
end

-- The clickable thing at a point; the last one drawn is on top.
function Sheet.at(sheet: Sheet, x: number, y: number): (Action?, number?)
	for i = #sheet, 1, -1 do
		local e = sheet[i]
		local seen = e.within == nil or (y >= e.within.top and y < e.within.bottom)
		local on = seen and x >= e.x and x < e.x + e.w and y >= e.y and y < e.y + e.h
		if on and (e.action or e.cover) then
			return e.action, if e.action then i else nil
		end
	end
	return nil, nil
end

-- 125 is "2:05".
function Sheet.clock(seconds: number): string
	local whole = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

-- 12500 is "12,500".
function Sheet.number(value: number): string
	local text = tostring(math.floor(value))
	local grouped = string.gsub(string.reverse(text), "(%d%d%d)", "%1,")
	return (string.gsub(string.reverse(grouped), "^,", ""))
end

return Sheet
