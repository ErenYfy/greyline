--!strict
-- The pieces every menu is built from, so they all look alike: the bar at the
-- top, headings, tabs, slots, item tiles, meters and the key hints at the foot.
-- They add elements to a Sheet. `s` is the screen's scale: 1 at 1920 x 1080.
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Action = Sheet.Action

local Widgets = {}

Widgets.BAR = 58 -- height of the bar at the top and of the foot, at scale 1

local TICK = 12
local TAB = 132
local TILE_TEXT, TILE_NOTE, SMALL_TEXT = 12, 13, 10.5

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function add(sheet: Sheet.Sheet, element: any)
	table.insert(sheet, element :: Sheet.Element)
end

-- The gold corner that marks something you can put things in.
local function tick(sheet: Sheet.Sheet, x: number, y: number, s: number, fade: number?)
	local long, thick = px(TICK, s), math.max(1, px(2, s))
	add(sheet, { x = x, y = y, w = long, h = thick, fill = Style.accent, fade = fade })
	add(sheet, { x = x, y = y, w = thick, h = long, fill = Style.accent, fade = fade })
end

export type Tab = { text: string, action: Action?, note: string? }

-- One gold tab for where you are, the others in quiet letters. `note` is a small
-- word behind a name, such as "2 new".
function Widgets.tabs(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	tabs: { Tab },
	active: number
)
	for i, tab in tabs do
		local on = i == active
		local at = x + (i - 1) * w
		add(sheet, {
			x = at,
			y = y,
			w = w,
			h = h,
			fill = if on then Style.accentHigh else Style.panel,
			low = if on then Style.accentLow else nil,
			fade = if on then 0 else 1,
			text = tab.text,
			size = 15 * s,
			colour = if on then Style.ink else Style.dim,
			align = "middle",
			bold = true,
			spaced = true,
			action = tab.action,
		})
		if on then
			-- The cut corner, row by row, so nothing sticks out below the tab.
			local cut = px(12, s)
			for row = 1, cut do
				add(sheet, { x = at, y = y + h - cut + row - 1, w = row, h = 1, fill = Style.back })
			end
		elseif tab.note then
			Sheet.text(sheet, at, y + h - 21 * s, w, tab.note, {
				size = 11 * s,
				colour = Style.accent,
				align = "middle",
			})
		end
	end
end

-- The bar along the top of every menu. `right` is your money, ready to show.
function Widgets.bar(
	sheet: Sheet.Sheet,
	width: number,
	s: number,
	tabs: { Tab },
	active: number,
	right: string?
)
	local h = px(Widgets.BAR, s)
	add(sheet, { x = 0, y = 0, w = width, h = h, fill = Style.panel, low = Style.back, cover = true })
	Widgets.tabs(sheet, px(250, s), 0, px(TAB, s), h, s, tabs, active)
	add(sheet, { x = 0, y = h, w = width, h = 1, fill = Style.line })
	add(sheet, {
		x = px(40, s),
		y = 0,
		w = px(210, s),
		h = h,
		text = "GREYLINE",
		size = 21 * s,
		bold = true,
		spaced = true,
	})
	if right then
		local w = px(280, s)
		add(sheet, {
			x = width - w - px(104, s),
			y = 0,
			w = w,
			h = h,
			text = right,
			size = 20 * s,
			bold = true,
			align = "right",
		})
		add(sheet, {
			x = width - px(96, s),
			y = 0,
			w = px(70, s),
			h = h,
			text = "MARKS",
			size = 12 * s,
			colour = Style.accent,
			spaced = true,
		})
	end
end

-- A name with a thin line under it, and a quiet word on the right. Returns the y
-- where its content starts.
function Widgets.heading(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	text: string,
	note: string?
): number
	local h = px(24, s)
	add(sheet, { x = x, y = y, w = w, h = h, text = text, size = 15 * s, bold = true, spaced = true })
	if note then
		add(sheet, {
			x = x,
			y = y,
			w = w,
			h = h,
			text = note,
			size = 13 * s,
			colour = Style.dim,
			align = "right",
		})
	end
	add(sheet, { x = x, y = y + h, w = w, h = 1, fill = Style.accent, fade = 0.7 })
	return y + h + px(7, s)
end

-- A plain surface for a block of text or a list.
function Widgets.panel(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number)
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = Style.cell,
		low = Style.cellLow,
		fade = 0.12,
		line = Style.line,
	})
	tick(sheet, x, y, s)
end

export type Row = {
	text: string,
	note: string?, -- on the right
	colour: Style.Colour?, -- of the note
	quiet: boolean?, -- nothing to do here now
	chosen: boolean?,
	action: Action?,
}

-- One line of a list you can pick from.
function Widgets.row(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number, row: Row)
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = if row.quiet and not row.chosen then Style.panel else Style.cell,
		low = if row.quiet and not row.chosen then Style.back else Style.cellLow,
		fade = 0.12,
		line = if row.chosen then Style.accent else Style.line,
		action = row.action,
	})
	if row.chosen then
		tick(sheet, x, y, s)
	end
	local inset = px(16, s)
	local noteW = if row.note then px(#row.note * 8.5 + 10, s) else 0
	add(sheet, {
		x = x + inset,
		y = y,
		w = w - inset * 2 - noteW,
		h = h,
		text = row.text,
		size = 16 * s,
		bold = row.chosen,
		colour = if row.quiet then Style.dim else Style.text,
	})
	if row.note then
		add(sheet, {
			x = x + w - inset - noteW,
			y = y,
			w = noteW,
			h = h,
			text = row.note,
			size = 13 * s,
			colour = row.colour or Style.dim,
			align = "right",
		})
	end
end

export type Slot = {
	label: string, -- what goes here
	picture: string?, -- the item in it
	name: string?,
	note: string?,
	ghost: string?, -- empty: a picture of what could be here
	key: string?, -- the quick key it is on
	action: Action?,
	problem: boolean?, -- something has to go in here
}

function Widgets.slot(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number, slot: Slot)
	local full = slot.picture ~= nil
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = if full then Style.cell else Style.panel,
		low = if full then Style.cellLow else Style.back,
		fade = if full then 0.1 else 0.25,
		line = if slot.problem then Style.bad else Style.line,
		action = slot.action,
	})
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		picture = slot.picture or slot.ghost,
		pad = (if w > h * 2.4 then 0.1 else 0.24) + (if full then 0 else 0.16),
		fade = if full then 0 else 0.88,
	})
	tick(sheet, x, y, s, if full then 0.1 else 0.65)
	local function word(text: string?, size: number, colour: Style.Colour, align: string, down: string)
		if text and text ~= "" then
			add(sheet, {
				x = x,
				y = y,
				w = w,
				h = h,
				text = text,
				size = size * s,
				colour = colour,
				align = align,
				down = down,
				inset = px(8, s),
				bold = down == "bottom",
			})
		end
	end
	word(slot.label, 10.5, Style.dim, "left", "top")
	word(slot.name, 13, Style.text, "left", "bottom")
	word(slot.note, 13, Style.count, "right", "bottom")
	word(slot.key, 13, Style.accent, "right", "top")
end

export type Tile = {
	picture: string?, -- item id
	sort: LootRoll.Sort,
	name: string,
	note: string?, -- rounds, count or condition
	turned: boolean?,
	found: boolean?, -- found in this raid
	needed: boolean?, -- for a quest
	key: string?, -- the quick key it is on
	chosen: boolean?,
	fade: number?,
	action: Action?,
}

-- One item. x, y, w and h are the cells it fills.
function Widgets.tile(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number, tile: Tile)
	local small = w < 60 * s
	x, y, w, h = x + 1, y + 1, w - 1, h - 1
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = Style.sorts[tile.sort],
		low = Style.sortsLow[tile.sort],
		line = if tile.chosen then Style.accent else Style.sortsLine[tile.sort],
		fade = tile.fade,
		picture = tile.picture,
		pad = 0.14,
		turned = tile.turned,
		action = tile.action,
	})
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		text = tile.name,
		size = (if small then SMALL_TEXT else TILE_TEXT) * s,
		align = "right",
		down = "top",
		inset = px(4, s),
	})
	if tile.note and tile.note ~= "" then
		add(sheet, {
			x = x,
			y = y,
			w = w,
			h = h,
			text = tile.note,
			size = TILE_NOTE * s,
			colour = Style.count,
			align = "right",
			down = "bottom",
			bold = true,
			inset = px(4, s),
		})
	end
	if tile.key then
		add(sheet, {
			x = x,
			y = y,
			w = w,
			h = h,
			text = tile.key,
			size = TILE_NOTE * s,
			colour = Style.accent,
			down = "top",
			bold = true,
			inset = px(4, s),
		})
	end
	if tile.found then
		local dot = math.max(3, px(7, s))
		add(sheet, { x = x, y = y + h - dot, w = dot, h = dot, fill = Style.accent })
	end
	-- A gold edge on the left: you're looking for this.
	if tile.needed then
		add(sheet, { x = x, y = y, w = math.max(2, px(3, s)), h = h, fill = Style.accentHigh })
	end
end

-- Empty cells for items.
function Widgets.grid(sheet: Sheet.Sheet, x: number, y: number, columns: number, rows: number, cell: number)
	local w, h = columns * cell + 1, rows * cell + 1
	add(sheet, { x = x, y = y, w = w, h = h, fill = Style.panel, low = Style.back, fade = 0.15 })
	for i = 0, columns do
		add(sheet, { x = x + i * cell, y = y, w = 1, h = h, fill = Style.line, fade = 0.45 })
	end
	for i = 0, rows do
		add(sheet, { x = x, y = y + i * cell, w = w, h = 1, fill = Style.line, fade = 0.45 })
	end
end

-- How far a list is scrolled. Nothing when it all fits.
function Widgets.scroll(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	h: number,
	s: number,
	content: number,
	at: number
)
	if content <= h then
		return
	end
	local w, long = math.max(2, px(4, s)), math.max(20, h * h / content)
	add(sheet, { x = x, y = y, w = w, h = h, fill = Style.line, fade = 0.5 })
	add(sheet, {
		x = x,
		y = y + (h - long) * math.clamp(at / (content - h), 0, 1),
		w = w,
		h = long,
		fill = Style.accent,
		fade = 0.25,
	})
end

-- A number with a bar under it, `share` is 0 to 1.
function Widgets.meter(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	name: string,
	value: string,
	share: number,
	colour: Style.Colour,
	change: { share: number, colour: Style.Colour }? -- what it would become
)
	local thick = math.max(2, px(3, s))
	add(sheet, { x = x, y = y, w = w, h = h, text = name, size = 11 * s, colour = Style.dim, spaced = true })
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		text = value,
		size = 17 * s,
		bold = true,
		align = "right",
		colour = change and change.colour,
	})
	local at = y + h - px(12, s)
	add(sheet, { x = x, y = at, w = w, h = thick, fill = Style.line, fade = 0.3 })
	local now = math.clamp(share, 0, 1)
	local to = if change then math.clamp(change.share, 0, 1) else now
	add(sheet, { x = x, y = at, w = w * math.min(now, to), h = thick, fill = colour })
	if change then
		local long = math.max(2, w * math.abs(to - now))
		add(sheet, { x = x + w * math.min(now, to), y = at, w = long, h = thick, fill = change.colour })
	end
end

export type Key = { key: string, text: string }

local LETTER = 0.5 -- how wide a letter is on average, for its size
local SHADE = 0.47 -- a little less, or long lines get a patch much too wide

-- A faint dark patch under letters that stand on the game itself, so they can
-- be read on snow and on tiles too. `text` is only for its length; `side` is
-- where the letters start: 0 left, 0.5 middle, 1 right of x.
function Widgets.shade(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	s: number,
	text: string,
	size: number,
	side: number,
	fade: number?
)
	local w, pad = #text * size * SHADE + 24 * s, 12 * s
	add(sheet, {
		x = x - w * side + pad * (side * 2 - 1),
		y = y - 2 * s,
		w = w,
		h = size * Style.fontScale + 7 * s,
		fill = Style.back,
		fade = 0.5 + 0.5 * (fade or 0),
		round = px(4, s),
	})
end

-- What a key does here, in the middle of the game itself. The key in "[F]  Open"
-- is gold; without a key the line is quieter.
function Widgets.prompt(
	sheet: Sheet.Sheet,
	middle: number,
	y: number,
	s: number,
	text: string,
	colour: Style.Colour?,
	plain: boolean? -- stands on a panel, so it needs no dark patch
)
	local key, rest = string.match(text, "^(%[.-%])%s*(.*)$")
	local size, room = 17 * s, 900 * s
	if not plain then
		Widgets.shade(sheet, middle, y, s, text, size, 0.5)
	end
	if key == nil or rest == nil then
		Sheet.text(sheet, middle - room / 2, y, room, text, {
			size = size,
			colour = colour or Style.weight,
			align = "middle",
		})
		return
	end
	local letter, gap = size * LETTER, px(8, s)
	local keyW = #key * letter
	local x = middle - (keyW + gap + #rest * letter) / 2
	-- Room on the left: the player may have it on a key with a longer name.
	Sheet.text(sheet, x - 160 * s, y, keyW + 160 * s, key, {
		size = size,
		bold = true,
		colour = Style.accent,
		align = "right",
	})
	Sheet.text(sheet, x + keyW + gap, y, #rest * size * 0.8, rest, { size = size, colour = colour })
end

-- The dark strip along the bottom, with what the keys do on the right.
function Widgets.foot(sheet: Sheet.Sheet, width: number, height: number, s: number, keys: { Key }): number
	local h = px(Widgets.BAR, s)
	local y = height - h
	add(sheet, { x = 0, y = y, w = width, h = h, fill = Style.panel, low = Style.back, cover = true })
	add(sheet, { x = 0, y = y, w = width, h = 1, fill = Style.line })
	local right = width - px(40, s)
	for i = #keys, 1, -1 do
		local textW = px(#keys[i].text * 7.4 + 24, s)
		right -= textW
		add(sheet, {
			x = right,
			y = y,
			w = textW,
			h = h,
			text = keys[i].text,
			size = 13 * s,
			colour = Style.dim,
		})
		local keyW, keyH = px(#keys[i].key * 8 + 16, s), px(20, s)
		right -= keyW + px(8, s)
		add(sheet, {
			x = right,
			y = y + math.floor((h - keyH) / 2),
			w = keyW,
			h = keyH,
			line = Style.line,
			round = px(3, s),
			text = keys[i].key,
			size = 11 * s,
			bold = true,
			align = "middle",
		})
	end
	return y
end

return Widgets
