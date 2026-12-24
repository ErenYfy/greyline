--!strict
-- Pieces that all the panels of the hideout are made of.
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

local Rows = {}

Rows.GAP = 10
Rows.PAD = 16

function Rows.name(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

function Rows.many(count: number, id: string): string
	if id == "marks" then
		return `{Sheet.number(count)} Marks`
	end
	return if count > 1 then `{Sheet.number(count)} x {Rows.name(id)}` else Rows.name(id)
end

-- A thin bar along the foot of something, for how far it is.
function Rows.foot(sheet: Sheet.Sheet, area: Page.Area, x: number, y: number, w: number, share: number)
	local h = math.max(2, area.px(3))
	Sheet.box(sheet, x, y - h, w, h, Style.line, 0.3)
	Sheet.box(sheet, x, y - h, math.floor(w * math.clamp(share, 0, 1)), h, Style.accent)
end

export type Line = {
	picture: string?,
	text: string,
	button: string,
	action: Sheet.Action?,
	share: number?, -- how far it is
}

-- One line with something to click at its end. Returns where the next one goes.
function Rows.line(sheet: Sheet.Sheet, area: Page.Area, x: number, y: number, w: number, what: Line): number
	local s, px = area.s, area.px
	local h = px(76)
	Widgets.panel(sheet, x, y, w, h, s)
	local at = x + px(Rows.PAD)
	if what.picture then
		Page.thing(sheet, area, x + px(8), y + px(8), px(60), px(60), what.picture)
		at = x + px(84)
	end
	Sheet.text(sheet, at, y + px(25), x + w - at - px(220), what.text, { size = 16 * s })
	Sheet.button(sheet, x + w - px(204), y + px(16), px(190), px(44), what.button, what.action, {
		size = 15 * s,
	})
	if what.share then
		Rows.foot(sheet, area, x, y + h, w, what.share)
	end
	return y + h + px(Rows.GAP)
end

export type Tile = {
	picture: string,
	note: string?,
	chosen: boolean?,
	action: Sheet.Action?,
}

-- Tiles in rows, `wide` cells each, and empty places after them. When they
-- don't all fit, the last place turns the page. Returns where they end.
function Rows.tiles(
	sheet: Sheet.Sheet,
	area: Page.Area,
	x: number,
	y: number,
	w: number,
	most: number, -- rows
	wide: number,
	tiles: { Tile },
	empty: number,
	page: number
): number
	local px = area.px
	local gap = px(8)
	local inRow = 9 // wide
	local tw = (w - gap * (inRow - 1)) // inRow
	local th = (w - gap * 8) // 9
	local room = most * inRow
	local paged = #tiles + empty > room
	local each = if paged then room - 1 else room
	local first = if paged then (page % math.ceil(#tiles / each)) * each else 0
	local last = math.min(first + each, #tiles + empty)
	local function at(i: number): (number, number)
		return x + (i - 1) % inRow * (tw + gap), y + (i - 1) // inRow * (th + gap)
	end
	for i = first + 1, last do
		local tx, ty = at(i - first)
		local tile = tiles[i]
		local def = if tile then Items.get(tile.picture) else nil
		if tile and def then
			Widgets.tile(sheet, tx, ty, tw, th, area.s, {
				picture = tile.picture,
				sort = LootRoll.sort(def),
				name = def.short,
				note = tile.note,
				chosen = tile.chosen,
				action = tile.action,
			})
		else
			Widgets.slot(sheet, tx, ty, tw, th, area.s, { label = "" })
		end
	end
	if paged then
		local tx, ty = at(room)
		Sheet.button(sheet, tx, ty, tw, th, "More", { name = "more", arg = "" }, { size = 14 * area.s })
	end
	local rows = math.min(most, math.max(1, (#tiles + empty + inRow - 1) // inRow))
	return y + rows * (th + gap)
end

return Rows
