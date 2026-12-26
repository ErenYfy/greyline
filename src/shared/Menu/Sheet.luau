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
	low: Style.Colour?, -- what the fill turns into at the bottom
	fade: number?, -- transparency of the fill and the picture, or of text without a fill
	fades: ("left" | "right" | "up" | "down")?, -- the fill gets thinner that way, down to nothing
	soft: boolean?, -- the fill is a round spot that is thinner towards its edge
	line: Style.Colour?, -- outline
	text: string?,
	size: number?,
	flat: boolean?, -- no dark edge around the letters: they stand on something light
	look: boolean?, -- in the letters of Menu/Look; `size` is then the height of a line
	colour: Style.Colour?,
	over: Style.Colour?, -- the fill while the mouse is on it, instead of a lighter one
	overText: Style.Colour?, -- and the letters
	align: ("left" | "right" | "middle")?,
	down: ("top" | "middle" | "bottom")?, -- where the text sits in the box
	inset: number?, -- pixels between the text and the edges
	spaced: boolean?, -- wide apart, for headings in capitals
	bold: boolean?,
	round: number?, -- radius of the corners
	turn: number?, -- degrees, around the middle
	picture: string?, -- name in Items/Pictures; nothing is drawn when it isn't there
	pad: number?, -- share of the box the picture leaves free
	turned: boolean?, -- the picture stands on its side
	action: Action?, -- what a click does
	cover: boolean?, -- nothing under it can be clicked
	within: { top: number, bottom: number }?, -- clicks only count between these
}

export type Sheet = { Element }

local Sheet = {}

local function same(a: any, b: any): boolean
	if a == b then
		return true
	elseif type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	return a[1] == b[1] and a[2] == b[2] and a[3] == b[3] -- colours
end

-- What clicks need, nobody sees.
local UNSEEN = { action = true, cover = true, within = true }

-- What has to be drawn again when `new` comes where `old` was: nothing, only
-- its place, or everything.
function Sheet.change(old: Element, new: Element): "none" | "place" | "all"
	for key, value in new :: any do
		if key ~= "x" and key ~= "y" and not UNSEEN[key] and not same((old :: any)[key], value) then
			return "all"
		end
	end
	for key in old :: any do
		if (new :: any)[key] == nil and not UNSEEN[key] then
			return "all"
		end
	end
	return if old.x == new.x and old.y == new.y then "none" else "place"
end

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

type Words = {
	size: number,
	colour: Style.Colour?,
	align: ("left" | "right" | "middle")?,
	bold: boolean?,
	spaced: boolean?,
	fade: number?,
}

-- One line of text; `y` is its top.
function Sheet.text(sheet: Sheet, x: number, y: number, w: number, text: string, words: Words)
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = w,
			h = math.ceil(words.size * Style.fontScale) + 3,
			text = text,
			size = words.size,
			colour = words.colour or Style.text,
			align = words.align or "left",
			bold = words.bold,
			spaced = words.spaced,
			fade = words.fade,
		} :: Element
	)
end

export type Look = { size: number, fill: Style.Colour?, colour: Style.Colour?, bold: boolean? }

-- Without an action it is drawn as something that can't be clicked now. A fill
-- of Style.accent makes it the gold one: at most one of those on a screen.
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
	local gold = action ~= nil and look.fill == Style.accent
	local own = look.fill and not gold
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = w,
			h = h,
			fill = if gold then Style.accentHigh elseif action then look.fill or Style.cell else Style.panel,
			low = if gold then Style.accentLow elseif action and not own then Style.cellLow else nil,
			line = if gold then Style.accent else Style.line,
			text = text,
			size = look.size,
			colour = if gold then Style.ink elseif action then look.colour or Style.text else Style.dim,
			align = "middle",
			bold = look.bold or gold,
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
