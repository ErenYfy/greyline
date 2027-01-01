--!strict
-- The look of every menu and of what stands over the game in a raid: cold and dark,
-- letters the colour of bone, big enough to read on a laptop. Where you are and
-- what you can press is filled with bone, amber only says that something waits.
-- Sizes are pixels at 1920 x 1080; `s` is the screen's scale.
local Features = require("../Features")
local Letters = require("./Letters")
local LootRoll = require("../Inventory/LootRoll")
local Pad = require("../Pad")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Colour = Style.Colour
type Action = Sheet.Action

local Look = {}

Look.font = "rbxasset://fonts/families/RobotoCondensed.json"

Look.back = { 9, 10, 11 } :: Colour
Look.panel = { 19, 21, 22 } :: Colour
Look.cell = { 29, 31, 33 } :: Colour
Look.line = { 66, 71, 72 } :: Colour
Look.text = { 224, 225, 218 } :: Colour
Look.dim = { 156, 161, 158 } :: Colour
Look.ink = { 14, 15, 16 } :: Colour -- letters on bone
Look.bone = { 214, 214, 203 } :: Colour
Look.amber = { 222, 166, 78 } :: Colour
Look.good = { 146, 180, 128 } :: Colour
Look.bad = { 222, 96, 80 } :: Colour

Look.health = { 176, 72, 62 } :: Colour
Look.water = { 104, 152, 184 } :: Colour
Look.energy = { 206, 158, 76 } :: Colour
Look.weight = { 172, 176, 172 } :: Colour

-- Nothing on a screen is smaller than `small`.
Look.small, Look.body, Look.head = 21, 25, 28

local TINTS: { [LootRoll.Sort]: Colour } = {
	-- Guns and their parts are black, so what lies behind them is darker still.
	gun = { 52, 60, 66 },
	magazine = { 62, 58, 44 },
	part = { 50, 55, 66 },
	ammo = { 94, 82, 48 },
	armor = { 50, 74, 94 },
	worn = { 64, 76, 72 },
	bag = { 66, 80, 56 },
	medical = { 108, 50, 46 },
	food = { 82, 84, 50 },
	money = { 54, 92, 68 },
	other = { 76, 70, 66 },
}
Look.sorts = {} :: { [LootRoll.Sort]: Colour }
Look.sortsLine = {} :: { [LootRoll.Sort]: Colour }
for sort, tint in TINTS do
	Look.sorts[sort] = Style.mix(Look.panel, tint, 0.62)
	Look.sortsLine[sort] = Style.mix(Look.panel, tint, 1)
end

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function add(sheet: Sheet.Sheet, element: any)
	table.insert(sheet, element :: Sheet.Element)
end

export type Words = {
	size: number?, -- Look.body
	colour: Colour?,
	bold: boolean?,
	align: ("left" | "right" | "middle")?,
	fade: number?,
}

-- One line of text; `y` is its top. Returns where the next line can start.
function Look.words(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	text: string,
	how: Words?
): number
	local words: Words = how or {}
	local size = (words.size or Look.body) * s
	local h = math.ceil(size * 1.2)
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		text = text,
		look = true,
		flat = words.colour == Look.ink, -- dark letters stand on bone
		size = size,
		colour = words.colour or Look.text,
		bold = words.bold,
		align = words.align or "left",
		fade = words.fade,
	})
	return y + h
end

-- About how wide a line is, for what stands next to it.
function Look.width(text: string, size: number, s: number): number
	return px(utf8.len(text) :: number * size * 0.46, s)
end

-- A text in as many lines as it needs.
function Look.lines(text: string, w: number, size: number, s: number): { string }
	local list, line = {}, ""
	for word in string.gmatch(text, "%S+") do
		local longer = if line == "" then word else `{line} {word}`
		if Look.width(longer, size, s) > w and line ~= "" then
			table.insert(list, line)
			longer = word
		end
		line = longer
	end
	table.insert(list, line)
	return list
end

-- The same with the real width of the letters (`size` as it is drawn), and no
-- more than `most` lines: the last one then ends in dots.
function Look.wrap(text: string, w: number, size: number, most: number): { string }
	size = math.max(size, math.floor(size + 0.5))
	local list, line = {}, ""
	for word in string.gmatch(text, "%S+") do
		local longer = if line == "" then word else `{line} {word}`
		if line ~= "" and Letters.width(longer, size) > w then
			table.insert(list, line)
			longer = word
		end
		line = longer
	end
	table.insert(list, line)
	if #list > most then
		local last = list[most]
		while Letters.width(`{last}...`, size) > w and string.find(last, " ") do
			last = string.gsub(last, "%s+%S+$", "")
		end
		list = table.move(list, 1, most, 1, {})
		list[most] = `{last}...`
	end
	return list
end

-- A name over a part of the screen, with a quiet word on the right.
function Look.heading(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	text: string,
	note: string?,
	noteColour: Colour?
): number
	local noteW = if note then math.min(w * 0.7, Look.width(note, Look.small, s) + px(16, s)) else 0
	local under = Look.words(sheet, x, y, w - noteW, s, text, { size = Look.head, bold = true })
	if note then
		add(sheet, {
			x = x + w - noteW,
			y = y,
			w = noteW,
			h = under - y,
			text = note,
			look = true,
			size = Look.small * s,
			colour = noteColour or Look.dim,
			align = "right",
		})
	end
	return under + px(4, s)
end

-- A surface for a block of text.
function Look.surface(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number)
	add(sheet, { x = x, y = y, w = w, h = h, fill = Look.panel, fade = 0.12, line = Look.line })
end

-- One of two or more to pick from. What is written on it comes on top.
function Look.choice(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	on: boolean,
	action: Action
)
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = if on then Look.line else Look.panel,
		fade = if on then 0.25 else 0.1,
		line = if on then Look.bone else Look.line,
		over = if on then nil else Look.cell,
		action = action,
	})
	if on then
		add(sheet, { x = x, y = y, w = px(7, s), h = h, fill = Look.bone })
	end
end

export type Button = {
	text: string,
	note: string?, -- on the right
	noteColour: Colour?,
	noteSize: number?,
	size: number?,
	main: boolean?, -- filled with bone: one on a screen
	bare: boolean?, -- only letters until the mouse is on it
	quiet: boolean?, -- in dim letters
	middle: boolean?,
	action: Action?, -- without one it can't be pressed now
}

function Look.button(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	button: Button
)
	local can = button.action ~= nil
	local main = button.main and can
	local size = (button.size or Look.body) * s
	local inset = if button.middle then 0 else px(18, s)
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = if main then Look.bone elseif button.bare then nil else Look.cell,
		fade = if main or button.bare then nil else if can then 0.08 else 0.4,
		line = if main or button.bare then nil else Look.line,
		over = if can then (if main then { 255, 255, 248 } else Look.bone) else nil,
		overText = if can then Look.ink else nil,
		text = button.text,
		look = true,
		size = size,
		bold = main or not button.quiet and can,
		colour = if main then Look.ink elseif can and not button.quiet then Look.text else Look.dim,
		align = if button.middle then "middle" else "left",
		inset = inset,
		action = button.action,
		main = main or nil,
	})
	if button.note then
		add(sheet, {
			x = x,
			y = y,
			flat = main,
			w = w - px(18, s),
			h = h,
			text = button.note,
			look = true,
			size = (button.noteSize or Look.small) * s,
			colour = button.noteColour or Look.dim,
			align = "right",
		})
	end
end

-- A number with a bar under it, `share` is 0 to 1. `change` is what it would
-- become; `value` is that number then.
function Look.meter(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	name: string,
	value: string,
	share: number?, -- without it only the words
	colour: Colour,
	change: { share: number, colour: Colour }?
): number
	local h = px(30, s)
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		text = name,
		look = true,
		size = Look.small * s,
		colour = Look.dim,
	})
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		text = value,
		look = true,
		size = Look.body * s,
		colour = if change then change.colour else Look.text,
		bold = true,
		align = "right",
	})
	local thick = math.max(2, px(4, s))
	add(sheet, { x = x, y = y + h, w = w, h = thick, fill = Look.line, fade = 0.3 })
	if share == nil then
		return h + thick
	end
	add(sheet, { x = x, y = y + h, w = w * math.clamp(share, 0, 1), h = thick, fill = colour })
	if change then
		local from, to = math.clamp(share, 0, 1), math.clamp(change.share, 0, 1)
		local left = math.min(from, to)
		add(sheet, {
			x = x + w * left,
			y = y + h,
			w = math.max(2, w * (math.max(from, to) - left)),
			h = thick,
			fill = change.colour,
		})
	end
	return y + h + thick
end

export type Slot = {
	label: string, -- what goes here
	picture: string?, -- the item in it
	gun: string?, -- its parts, from Inventory/Shown
	shape: boolean?, -- not known yet: only its dark outline
	name: string?,
	note: string?,
	key: string?, -- the quick key it is on
	like: string?, -- while it is empty: the outline of this item, and the name below
}

local UNKNOWN = 0.25 -- how much of the cell comes through the outline of something not known yet

function Look.slot(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number, slot: Slot)
	local full = slot.name ~= nil
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = if full or slot.like then Look.cell else Look.panel,
		fade = if full then 0.05 elseif slot.like then 0.22 else 0.3,
		line = Look.line,
	})
	local wide = w > h * 1.4
	if slot.picture then
		-- Room for the name under it, and for a number over it.
		local top = if slot.note and slot.note ~= "" and not wide then px(20, s) else 0
		add(sheet, {
			x = x,
			y = y + top,
			w = w,
			h = h - px(25, s) - top,
			picture = slot.picture,
			gun = slot.gun,
			shape = slot.shape,
			fade = if slot.shape then UNKNOWN else nil,
			pad = if top > 0 then 0.02 elseif w > h * 2.4 then 0.08 else 0.12,
		})
	end
	local function word(
		text: string?,
		size: number,
		colour: Colour,
		align: string,
		down: string,
		bold: boolean?
	)
		if text and text ~= "" then
			add(sheet, {
				x = x,
				y = y,
				w = w,
				h = h,
				text = text,
				look = true,
				size = size * s,
				colour = colour,
				align = align,
				down = down,
				inset = px(7, s),
				bold = bold,
			})
		end
	end
	if full then
		word(slot.name, Look.small, Look.text, "left", "bottom")
		word(slot.note, Look.small, Look.text, "right", if wide then "bottom" else "top", true)
		word(slot.key, Look.small, Look.amber, "left", "top", true)
	elseif slot.like then
		add(sheet, {
			x = x,
			y = y,
			w = w,
			h = h - px(25, s),
			picture = slot.like,
			shape = true,
			pad = if w > h * 2.4 then 0.08 else 0.2,
			fade = 0.42,
		})
		word(slot.label, Look.small, Look.dim, "left", "bottom")
	else
		word(slot.label, Look.small, Look.dim, "middle", "middle")
	end
end

export type Tile = {
	picture: string?, -- item id
	gun: string?, -- its parts, from Inventory/Shown
	shape: boolean?, -- not known yet: only the dark outline of the picture
	sort: LootRoll.Sort,
	name: string,
	label: string?, -- what its owner wrote on it: stands there instead of the name
	locked: boolean?,
	apart: boolean?, -- the picture starts under the name, also on a big one
	note: string?, -- rounds, count or condition
	noteColour: Colour?,
	turned: boolean?,
	found: boolean?, -- found in this raid
	needed: boolean?, -- for a quest
	wanted: boolean?, -- for the hideout or your own list
	key: string?, -- the quick key it is on
	fade: number?,
	busy: number?, -- rounds go in or out: how full it is, 0 to 1
}

-- A name in as many lines as it takes to be read in full, and how big: two at
-- a space in the middle, and smaller letters for one long word. Smaller ones are
-- whole numbers, the game rounds the rest up and then a letter is missing. On a
-- small screen no name goes under LEAST if two lines or the last bit of room help.
local LEAST = 12
function Look.name(text: string, room: number, size: number, least: number?): ({ string }, number)
	size = math.max(size, math.floor(size + 0.5))
	local whole = Letters.width(text, size)
	if whole <= room then
		return { text }, size
	end
	-- A little smaller on one line reads better than two lines over the picture.
	local one = math.floor(size * room / whole)
	local spaced = string.find(text, " ", 1, true) ~= nil
	if whole * 0.78 <= room and (one >= (least or LEAST) or not spaced) then
		return { text }, one
	end
	local best, longest = { text }, whole
	for at in string.gmatch(text, "() ") do
		local first, second = string.sub(text, 1, at - 1), string.sub(text, at + 1)
		local most = math.max(Letters.width(first, size), Letters.width(second, size))
		if most < longest then
			best, longest = { first, second }, most
		end
	end
	if longest <= room then
		return best, size
	end
	local letters = math.floor(math.max(size * 0.66, size * room / longest))
	if letters < LEAST then
		letters = math.max(letters, math.min(LEAST, math.floor(size * (room + 1.5) / longest)))
	end
	return best, letters
end

-- One item. x, y, w and h are the cells it fills.
function Look.tile(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number, tile: Tile)
	local small = w < 70 * s
	local edge = if tile.needed or tile.wanted then math.max(3, px(4, s)) else 0
	x, y, w, h = x + 1, y + 1, w - 1, h - 1
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = Look.sorts[tile.sort],
		line = Look.sortsLine[tile.sort],
		fade = tile.fade,
	})
	-- On a small one the picture starts under the name, or the two are hard to read.
	local name = tile.label or tile.name
	-- A big one has the room for two full lines. In one cell with a number at its
	-- foot the second line is half behind the number, so there one line goes on longer.
	local size = math.max(LEAST + 1, (if small then 17 else 19) * s)
	local least = if tile.apart and not small
		then math.floor(size * 0.9)
		elseif h < 70 * s then LEAST - 2
		else nil
	local lines, letters = Look.name(name or "", w - edge - px(6, s), size, least)
	local top = 0
	if name and name ~= "" and (small or tile.apart or tile.sort ~= "gun" or h < 100 * s) then
		-- With a number at the foot too, two lines stand on the picture, or none is left of it.
		local two = if h > 70 * s then 35 elseif tile.note then 13 else 24
		top = px(if #lines > 1 then two elseif small then 15 else 20, s)
	end
	add(sheet, {
		x = x,
		y = y + top,
		w = w,
		h = h - top,
		fade = if tile.shape then math.max(UNKNOWN, tile.fade or 0) else tile.fade,
		picture = tile.picture,
		gun = tile.gun,
		shape = tile.shape,
		pad = if top > 0 then 0.04 else 0.14,
		turned = tile.turned,
	})
	local function word(
		text: string?,
		size: number,
		colour: Colour,
		align: string,
		down: string,
		bold: boolean?
	)
		if text and text ~= "" then
			add(sheet, {
				x = x,
				y = y,
				w = w,
				h = h,
				text = text,
				look = true,
				size = size * s,
				colour = colour,
				align = align,
				down = down,
				inset = px(3, s),
				bold = bold,
				fade = tile.fade,
			})
		end
	end
	if tile.label then
		-- Like a strip of tape with a word on it.
		local long = 0
		for _, line in lines do
			long = math.max(long, Letters.width(line, letters))
		end
		add(sheet, {
			x = x + edge,
			y = y,
			w = math.min(w - edge, math.ceil(long) + px(8, s)),
			h = math.ceil(letters * (1.3 + (#lines - 1) * 0.92)),
			fill = Look.bone,
			fade = tile.fade,
		})
	end
	for i, line in lines do
		if line ~= "" then
			add(sheet, {
				x = x + edge,
				y = y + (i - 1) * math.floor(letters * 0.92),
				w = w - edge,
				h = math.ceil(letters * 1.3),
				text = line,
				look = true,
				size = letters,
				colour = if tile.label then Look.ink else Look.text,
				align = "left",
				down = "top",
				inset = px(3, s),
				fade = tile.fade,
			})
		end
	end
	if tile.note and tile.note ~= "" then
		-- On a strip of its own, or the picture eats the number.
		local wide, high = math.min(w, Look.width(tile.note, 21, s) + px(7, s)), px(22, s)
		add(sheet, {
			x = x + w - wide,
			y = y + h - high,
			w = wide,
			h = high,
			fill = Look.back,
			fade = 1 - 0.62 * (1 - (tile.fade or 0)),
		})
	end
	word(tile.note, 21, tile.noteColour or Look.text, "right", "bottom", true)
	word(tile.key, 21, Look.amber, "left", "middle", true)
	if tile.found then
		-- A tick, from two short lines.
		local box, thick = px(20, s), math.max(2, px(3, s))
		-- Over the number where both don't fit, or its first digit is gone.
		local noted = tile.note ~= nil and tile.note ~= ""
		local tight = noted and Look.width(tile.note :: string, 21, s) + px(7, s) + box > w
		local ty = y + h - box - (if tight then px(22, s) else 0)
		add(sheet, { x = x, y = ty, w = box, h = box, fill = Look.back, fade = tile.fade or 0.2 })
		for _, leg in
			{
				{ at = 0.3, down = 0.6, long = 0.36, turn = -45 },
				{ at = 0.6, down = 0.48, long = 0.68, turn = 40 },
			}
		do
			local long = math.floor(box * leg.long)
			add(sheet, {
				x = math.floor(x + box * leg.at - thick / 2),
				y = math.floor(ty + box * leg.down - long / 2),
				w = thick,
				h = long,
				turn = leg.turn,
				fill = Look.bone,
				fade = tile.fade,
			})
		end
	end
	if tile.locked then
		local box = px(if small then 20 else 24, s)
		-- In the corner, above the number if there is one.
		local noted = tile.note ~= nil and tile.note ~= ""
		local top = y + h - box - (if noted then px(24, s) else 0)
		add(sheet, { x = x + w - box, y = top, w = box, h = box, fill = Look.back, fade = tile.fade or 0.2 })
		Look.padlock(sheet, x + w - box, top, box)
	end
	if tile.busy then
		local thick = math.max(3, px(5, s))
		add(sheet, { x = x, y = y + h - thick, w = w, h = thick, fill = Look.back })
		add(sheet, { x = x, y = y + h - thick, w = math.floor(w * tile.busy), h = thick, fill = Look.amber })
	end
	-- An edge on the left: you're looking for this. Amber for a quest.
	if edge > 0 then
		local colour = if tile.needed then Look.amber else Look.bone
		add(sheet, { x = x, y = y, w = edge, h = h, fill = colour, fade = tile.fade })
	end
end

-- What lies over a tile only makes it lighter, or the thing in it is gone.
Look.GLOW = 0.86

-- A click on a thing that is only named somewhere opens the handbook at it
-- (client/LobbyScreen), so this goes over its tile.
function Look.lookup(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, id: string)
	add(sheet, {
		x = x + 1,
		y = y + 1,
		w = w - 1,
		h = h - 1,
		over = Look.bone,
		fade = Look.GLOW,
		action = { name = "lookup", arg = id },
	})
end

-- Empty cells for items.
function Look.grid(sheet: Sheet.Sheet, x: number, y: number, columns: number, rows: number, cell: number)
	local w, h = columns * cell + 1, rows * cell + 1
	add(sheet, { x = x, y = y, w = w, h = h, fill = Look.panel, fade = 0.12 })
	for i = 0, columns do
		add(sheet, { x = x + i * cell, y = y, w = 1, h = h, fill = Look.line, fade = 0.4 })
	end
	for i = 0, rows do
		add(sheet, { x = x, y = y + i * cell, w = w, h = 1, fill = Look.line, fade = 0.4 })
	end
end

-- A magnifying glass, `size` wide and high.
function Look.glass(sheet: Sheet.Sheet, x: number, y: number, size: number)
	local round = math.floor(size * 0.62)
	local thick = math.max(2, math.floor(size * 0.12))
	add(sheet, { x = x + thick, y = y + thick, w = round, h = round, round = round / 2, fill = Look.bone })
	local hole = round - thick * 2
	add(sheet, {
		x = x + thick * 2,
		y = y + thick * 2,
		w = hole,
		h = hole,
		round = hole / 2,
		fill = Look.cell,
	})
	local long = size * 0.42
	add(sheet, {
		x = x + size * 0.79 - long / 2,
		y = y + size * 0.79 - thick / 2,
		w = long,
		h = thick * 1.2,
		turn = 45,
		fill = Look.bone,
	})
end

-- How far a list is scrolled. Nothing when it all fits.
function Look.scroll(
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
	local w, long = math.max(4, px(6, s)), math.max(30, h * h / content)
	add(sheet, { x = x, y = y, w = w, h = h, fill = Look.line, fade = 0.55 })
	add(sheet, {
		x = x,
		y = y + (h - long) * math.clamp(at / (content - h), 0, 1),
		w = w,
		h = long,
		fill = Look.bone,
		fade = 0.15,
	})
end

export type Key = { key: string, text: string }

-- Puts the player's own keys into "[F]  Open". client/Input sets it.
Look.named = function(text: string): string
	return text
end :: (text: string) -> string

-- What the keys do, from right to left, in a strip as high as `h`. A key in
-- brackets is looked up, like those of Look.prompt, and "{ButtonX}" is that button.
function Look.keys(sheet: Sheet.Sheet, right: number, y: number, h: number, s: number, keys: { Key })
	for i = #keys, 1, -1 do
		local key = string.match(Look.named(keys[i].key), "^%[(.+)%]$") or Pad.plain(keys[i].key)
		local textW = Look.width(keys[i].text, Look.small, s) + px(26, s)
		right -= textW
		add(sheet, {
			x = right,
			y = y,
			w = textW,
			h = h,
			text = keys[i].text,
			look = true,
			size = Look.small * s,
			colour = Look.text,
			fade = 0.2,
		})
		local keyW, keyH = Look.width(key, Look.small, s) + px(18, s), px(28, s)
		right -= keyW + px(8, s)
		add(sheet, {
			x = right,
			y = y + math.floor((h - keyH) / 2),
			w = keyW,
			h = keyH,
			fill = Look.cell,
			line = Look.line,
			text = key,
			look = true,
			size = Look.small * s,
			colour = Look.text,
			bold = true,
			align = "middle",
		})
	end
end

local DARK = 0.5
local BESIDE = 0.44 -- the same from an edge of the screen, where all of it is as dark
local WIDER, HIGHER = 1.5, 2.1 -- a soft spot is thin at its edge, so it is bigger than the letters

-- From an edge of the screen inwards, even behind all letters, and thinner only past
-- them. One round spot was dark in the middle of a list and left its two ends on the sky.
local function dusk(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	left: boolean,
	fade: number
)
	local solid, soft = math.floor(w * 0.7), math.floor(math.max(w * 0.7, h * 1.2))
	local edge = math.floor(math.max(h * 0.9, math.min(soft * 0.5, h * 2)))
	x, y, h = math.floor(x), math.floor(y), math.floor(h)
	local from = if left then x - solid else x
	local past = if left then from - soft else from + solid
	local function put(at: number, top: number, wide: number, high: number, fades: any)
		add(sheet, {
			x = at,
			y = top,
			w = wide,
			h = high,
			fill = Look.back,
			fade = fade,
			fades = fades,
			soft = fades ~= nil,
		})
	end
	local away = if left then "left" else "right"
	put(from, y, solid, h, nil)
	put(past, y, soft, h, away)
	for _, side in { "up", "down" } do
		local top = if side == "up" then y - edge else y + h
		if top + edge <= 0 then
			continue -- it starts at the edge of the screen
		end
		put(from, top, solid, edge, side)
		put(past, top, soft, edge, side .. away)
	end
end

-- Soft darkness behind letters that stand on the game itself, so they can be
-- read on fog and snow too. The letters start at x and go to the "right" of it,
-- to the "left", or stand around it in the "middle". It has no edge anywhere.
function Look.shade(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	side: "left" | "right" | "middle",
	fade: number?
)
	local thin = 1 - (if side == "middle" then DARK else BESIDE) * (1 - (fade or 0))
	if side ~= "middle" then
		dusk(sheet, x, y, w, h, side == "left", thin)
		return
	end
	local wide, high = math.floor(w * WIDER), math.floor(h * HIGHER)
	add(sheet, {
		x = math.floor(x - wide / 2),
		y = math.floor(y + h / 2 - high / 2),
		w = wide,
		h = high,
		soft = true,
		fill = Look.back,
		fade = thin,
	})
end

Look.PROMPT = 38 -- how high a prompt is

-- How wide one is, for what stands next to it.
function Look.promptWidth(text: string, s: number): number
	local key, words = string.match(Look.named(text), "^%[(.-)%]%s+(.*)$")
	if key == nil then
		return Look.width(text, Look.body, s)
	end
	local keyW = math.max(px(Look.PROMPT, s), Look.width(key, Look.body, s) + px(20, s))
	keyW = if key == Look.LOCK then px(Look.PROMPT, s) else keyW
	return keyW + px(12, s) + Look.width(words or "", Look.body, s)
end

Look.LOCK = "lock" -- instead of a key's name: a padlock, no key does anything here

function Look.padlock(sheet: Sheet.Sheet, x: number, y: number, h: number)
	local w, body = math.floor(h * 0.56), math.floor(h * 0.42)
	local left, top = x + (h - w) // 2, y + math.floor(h * 0.46)
	local bow, thick = math.floor(w * 0.68), math.max(2, math.floor(h * 0.09))
	local from, up = left + (w - bow) // 2, y + math.floor(h * 0.1)
	Sheet.box(sheet, from, up + bow // 2, thick, top - up - bow // 2, Look.bone)
	Sheet.box(sheet, from + bow - thick, up + bow // 2, thick, top - up - bow // 2, Look.bone)
	-- The round top of the bow, in short pieces.
	local r = (bow - thick) / 2
	for i = 0, 8 do
		local turn = math.pi * i / 8
		add(sheet, {
			x = math.floor(from + r - math.cos(turn) * r + 0.5),
			y = math.floor(up + r - math.sin(turn) * r + 0.5),
			w = thick,
			h = thick,
			round = thick / 2,
			fill = Look.bone,
		})
	end
	Sheet.box(sheet, left, top, w, body, Look.bone)
	local hole = math.max(2, math.floor(h * 0.1))
	Sheet.box(sheet, x + (h - hole) // 2, top + body // 3, hole, math.floor(body * 0.45), Look.ink)
end

-- What a key does here, "[F]  Open" with the usual key, around `middle`. Without a key it is a quiet line.
function Look.prompt(
	sheet: Sheet.Sheet,
	middle: number,
	y: number,
	s: number,
	text: string,
	colour: Colour?,
	plain: boolean?, -- it is dark there already
	action: Sheet.Action? -- what a click on it does
)
	text = Look.named(text)
	local key, rest = string.match(text, "^%[(.-)%]%s+(.*)$")
	local h = px(Look.PROMPT, s)
	local words = rest or text
	local wordsW = Look.width(words, Look.body, s)
	local keyW = if key == Look.LOCK
		then h
		elseif key then math.max(h, Look.width(key, Look.body, s) + px(20, s))
		else 0
	local gap = if key then px(12, s) else 0
	local w = keyW + gap + wordsW
	local x = math.floor(middle - w / 2)
	if not plain then
		-- It stands over pale wood and yellow grass too, so it is darker than others.
		Look.shade(sheet, middle, y - px(5, s), w + px(130, s), h + px(10, s), "middle", -0.6)
	end
	if action then
		Sheet.box(sheet, x - gap, y - px(6, s), w + gap * 2, h + px(12, s), Look.back, 1)
		sheet[#sheet].action = action
	end
	if key == Look.LOCK then
		Look.padlock(sheet, x, y, h)
	elseif key then
		add(sheet, {
			action = action,
			x = x,
			y = y,
			w = keyW,
			h = h,
			fill = Look.bone,
			text = key,
			look = true,
			flat = true,
			size = Look.body * s,
			colour = Look.ink,
			bold = true,
			align = "middle",
		})
	end
	-- A little more room than the letters should need, on both sides if they are in the middle.
	local room = px(60, s)
	add(sheet, {
		action = action,
		x = if key then x + keyW + gap else x - room,
		y = y,
		w = wordsW + (if key then room else room * 2),
		h = h,
		text = words,
		look = true,
		size = Look.body * s,
		colour = colour or (if key then Look.text else Look.dim),
		align = if key then "left" else "middle",
	})
end

-- The pages of the lobby. `page` is a page's name in client/LobbyScreen.
export type Page = { page: string, text: string }
Look.pages = {
	{ page = "stash", text = "Character" },
	{ page = "traders", text = "Traders" },
	{ page = "guns", text = "Gunsmith" },
	{ page = "hideout", text = "Hideout" },
	{ page = "quests", text = "Quests" },
	{ page = "market", text = "Market" },
} :: { Page }
-- The big ones there are now.
function Look.big(): { Page }
	local pages: { Page } = {}
	for _, page in Look.pages do
		if page.page ~= "quests" or Features.quests then
			table.insert(pages, page)
		end
	end
	return pages
end
Look.more = {
	{ page = "messages", text = "Messages" },
	{ page = "player", text = "Profile" },
	{ page = "uniform", text = "Uniform" },
	{ page = "handbook", text = "Handbook" },
	{ page = "insurance", text = "Insurance" },
	{ page = "settings", text = "Settings" },
} :: { Page }

Look.NAV = 60 -- height of the strip with all pages along the bottom, and of the one at the top
Look.EDGE = 36 -- how far everything stays away from the sides

-- The strip along the top of a page: its name, and on the right a quiet fact.
-- `side` is how far they stay away from the sides when the page is wider than usual.
function Look.top(sheet: Sheet.Sheet, width: number, s: number, title: string, note: string?, side: number?)
	local h = px(Look.NAV, s)
	local edge = side or math.floor((width - 1920 * s) / 2) + px(Look.EDGE, s)
	add(sheet, { x = 0, y = 0, w = width, h = h, fill = Look.back, cover = true })
	add(sheet, { x = 0, y = h, w = width, h = 1, fill = Look.line })
	add(sheet, {
		x = edge,
		y = 0,
		w = px(500, s),
		h = h,
		text = title,
		look = true,
		size = 34 * s,
		colour = Look.text,
		bold = true,
	})
	if note then
		add(sheet, {
			x = width - edge - px(900, s),
			y = 0,
			w = px(900, s),
			h = h,
			text = note,
			look = true,
			size = 30 * s,
			colour = Look.text,
			bold = true,
			align = "right",
		})
	end
end

local SMALLER = 0.62 -- how wide the last five are against the others

-- The pages one is on all the time are big, the other five stand quieter at the
-- right. An amber dot on a page says that something waits there: `notes`, by page.
function Look.nav(
	sheet: Sheet.Sheet,
	width: number,
	height: number,
	s: number,
	page: string,
	notes: { [string]: string }?
)
	local h = px(Look.NAV, s)
	local y = height - h
	add(sheet, { x = 0, y = y, w = width, h = h, fill = Look.back, cover = true })
	add(sheet, { x = 0, y = y, w = width, h = 1, fill = Look.line })
	local tabs: { Page } = { { page = "raid", text = notes and notes.raid or "Main menu" } }
	local big = Look.big()
	table.move(big, 1, #big, 2, tabs)
	table.move(Look.more, 1, #Look.more, #tabs + 1, tabs)
	local edge, gap = px(36, s), px(40, s)
	local main = #tabs - #Look.more
	local wide = math.floor((width - edge * 2 - gap) / (main + #Look.more * SMALLER))
	local x = edge
	for i, tab in tabs do
		local on, quiet = tab.page == page, i > main
		local w = if quiet then math.floor(wide * SMALLER) else wide
		local size = if quiet then Look.small else Look.body
		if i == main + 1 then
			add(sheet, { x = x + gap // 2, y = y + px(16, s), w = 1, h = h - px(32, s), fill = Look.line })
			x += gap
		end
		add(sheet, {
			x = x,
			y = y + 1,
			w = w,
			h = h - 1,
			fill = if on then Look.bone else nil,
			over = if on then nil else Look.cell,
			overText = if on then nil else Look.text,
			text = tab.text,
			look = true,
			size = size * s,
			bold = on or not quiet,
			colour = if on then Look.ink elseif quiet then Look.dim else Look.text,
			align = "middle",
			action = if on then nil else { name = "go", arg = tab.page },
		})
		if notes and notes[tab.page] and not on and tab.page ~= "raid" then
			local dot = math.max(5, px(9, s))
			local after = (w + Look.width(tab.text, size, s)) // 2 + px(4, s)
			add(sheet, {
				x = x + after,
				y = y + px(17, s),
				w = dot,
				h = dot,
				fill = Look.amber,
			})
		end
		x += w
	end
end

return Look
