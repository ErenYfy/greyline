--!strict
-- Pieces that all the panels of the hideout are made of.
local Items = require("../Items")
local LootRoll = require("../Inventory/LootRoll")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Sheet = require("../Menu/Sheet")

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
	Sheet.box(sheet, x, y - h, w, h, Look.line, 0.3)
	Sheet.box(sheet, x, y - h, math.floor(w * math.clamp(share, 0, 1)), h, Look.bone)
end

-- An item's picture on its tile, with how many of them.
function Rows.thing(
	sheet: Sheet.Sheet,
	area: Page.Area,
	x: number,
	y: number,
	size: number,
	id: string,
	count: number?
)
	local def = Items.get(id)
	if def then
		Look.tile(sheet, x, y, size, size, area.s, {
			picture = id,
			sort = LootRoll.sort(def),
			name = "",
			note = if count and count > 1 then tostring(count) else nil,
		})
	end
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
	Look.surface(sheet, x, y, w, h)
	local at = x + px(Rows.PAD)
	if what.picture then
		Rows.thing(sheet, area, x + px(6), y + px(6), h - px(12), what.picture)
		at = x + h + px(8)
	end
	local buttonW = px(196)
	local room = x + w - at - buttonW - px(24)
	local lines, letters = Look.name(what.text, room, Look.body * s)
	for i, line in lines do
		local ly = y + h / 2 + (i - 1 - #lines / 2) * letters * 1.15
		Look.words(sheet, at, math.floor(ly), room, s, line, { size = letters / s })
	end
	Look.button(sheet, x + w - buttonW - px(12), y + (h - px(48)) // 2, buttonW, px(48), s, {
		text = what.button,
		middle = true,
		action = what.action,
	})
	if what.share then
		Rows.foot(sheet, area, x, y + h, w, what.share)
	end
	return y + h + px(Rows.GAP)
end

export type Tile = {
	picture: string,
	gun: string?, -- its parts, from Inventory/Shown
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
			Look.tile(sheet, tx, ty, tw, th, area.s, {
				picture = tile.picture,
				gun = tile.gun,
				sort = LootRoll.sort(def),
				name = def.short,
				note = tile.note,
			})
			if tile.chosen then
				Sheet.box(sheet, tx, ty + th - px(6), tw, px(6), Look.bone)
			end
			table.insert(
				sheet,
				{
					x = tx,
					y = ty,
					w = tw,
					h = th,
					line = if tile.chosen then Look.bone else nil,
					over = if tile.action then Look.line else nil,
					fade = if tile.action then 0.6 else nil,
					action = tile.action,
				} :: Sheet.Element
			)
		else
			table.insert(
				sheet,
				{ x = tx, y = ty, w = tw, h = th, fill = Look.panel, fade = 0.3, line = Look.line } :: Sheet.Element
			)
		end
	end
	if paged then
		local tx, ty = at(room)
		Look.button(sheet, tx, ty, tw, th, area.s, {
			text = "More",
			middle = true,
			action = { name = "more", arg = "" },
		})
	end
	local rows = math.min(most, math.max(1, (#tiles + empty + inRow - 1) // inRow))
	return y + rows * (th + gap)
end

return Rows
