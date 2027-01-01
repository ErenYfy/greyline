--!strict
-- A printed map sheet: the paper, its frame with letters and numbers, the folds,
-- and the few ways a surveyor draws a line. Menu/MapSheet and Menu/ValleySheet put
-- their places on it. Pure, in pixels of the screen; places are in studs, x to the
-- east and z to the south.
local Look = require("./Look")
local Sheet = require("./Sheet")
local Style = require("./Style")

type Colour = Style.Colour
type Point = { x: number, z: number }

local Paper = {}

Paper.paper = { 203, 193, 166 } :: Colour
Paper.fold = { 138, 126, 98 } :: Colour
Paper.ink = { 44, 40, 36 } :: Colour
Paper.faint = { 148, 138, 114 } :: Colour -- the grid, and what matters little
Paper.track = { 98, 84, 66 } :: Colour
Paper.road = { 233, 226, 205 } :: Colour
Paper.wood = { 172, 177, 137 } :: Colour
Paper.leaf = { 104, 116, 76 } :: Colour -- the edge of a wood and the signs in it
Paper.garden = { 188, 187, 150 } :: Colour
Paper.water = { 156, 177, 180 } :: Colour
Paper.bank = { 78, 106, 116 } :: Colour
Paper.height = { 163, 122, 82 } :: Colour
Paper.house = { 98, 88, 77 } :: Colour
Paper.open = { 201, 146, 112 } :: Colour -- a house one can go into
Paper.pen = { 14, 98, 52 } :: Colour -- by hand: a way out
Paper.pencil = { 172, 32, 26 } :: Colour -- by hand: a quest, or where to go
Paper.blue = { 34, 66, 140 } :: Colour -- by hand of somebody else

export type Words = {
	size: number?, -- Look.small
	colour: Colour?,
	bold: boolean?,
	align: ("left" | "right" | "middle")?,
	turn: number?,
	on: Colour?, -- the ground behind it, so no line runs through the letters
}

export type Plot = {
	sheet: Sheet.Sheet,
	s: number,
	k: number, -- pixels of a stud
	x: number, -- the paper
	y: number,
	w: number,
	h: number,
	left: number, -- what is drawn on it
	top: number,
	right: number,
	bottom: number,
	px: (value: number) -> number,
	add: (element: any) -> (),
	at: (x: number, z: number) -> (number, number),
	bar: (x0: number, y0: number, x1: number, y1: number, thick: number, colour: Colour) -> (),
	line: (points: { number }, thick: number, colour: Colour, first: number?) -> (),
	box: (x0: number, y0: number, x1: number, y1: number, more: any) -> (),
	word: (x: number, y: number, text: string, how: Words?) -> (),
}

-- As big as fits into the room, in its middle. `side` is free on the right of what
-- is drawn, for what a map says about itself.
function Paper.new(
	room: { x: number, y: number, w: number, h: number, s: number },
	from: Point,
	to: Point,
	edge: number,
	side: number
): Plot
	local s = room.s
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local sheet: Sheet.Sheet = {}
	local margin, extra = px(edge), px(side)
	local wide, deep = to.x - from.x, to.z - from.z
	local k = math.min((room.w - margin * 2 - extra) / wide, (room.h - margin * 2) / deep)
	local w, h = math.floor(wide * k) + margin * 2 + extra, math.floor(deep * k) + margin * 2
	local x, y = math.floor(room.x + (room.w - w) / 2), math.floor(room.y + (room.h - h) / 2)
	local left, top = x + margin, y + margin
	local right, bottom = left + math.floor(wide * k), top + math.floor(deep * k)

	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	local function at(px_: number, pz: number): (number, number)
		return left + (px_ - from.x) * k, top + (pz - from.z) * k
	end
	-- Round ends, so the pieces of a bent line close up.
	local function bar(x0: number, y0: number, x1: number, y1: number, thick: number, colour: Colour)
		local cap = if thick >= 3 then thick else 1
		local long = math.floor(math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) + cap + 0.5)
		local turn = math.deg(math.atan2(y1 - y0, x1 - x0))
		add({
			x = math.floor((x0 + x1 - long) / 2 + 0.5),
			y = math.floor((y0 + y1 - thick) / 2 + 0.5),
			w = long,
			h = thick,
			turn = if turn % 180 == 0 then nil else turn,
			fill = colour,
			round = if thick >= 3 then thick / 2 else nil,
		})
	end
	-- What reaches over the paper's edge is cut there.
	local function box(x0: number, y0: number, x1: number, y1: number, more: any)
		more.x, more.y = math.floor(math.max(x0, x)), math.floor(math.max(y0, y))
		more.w = math.floor(math.min(x1, x + w)) - more.x
		more.h = math.floor(math.min(y1, y + h)) - more.y
		if more.w > 0 and more.h > 0 then
			add(more)
		end
	end

	add({ x = x + px(5), y = y + px(7), w = w, h = h, fill = { 0, 0, 0 }, fade = 0.5 })
	add({ x = x, y = y, w = w, h = h, fill = Paper.paper })
	return {
		sheet = sheet,
		s = s,
		k = k,
		x = x,
		y = y,
		w = w,
		h = h,
		left = left,
		top = top,
		right = right,
		bottom = bottom,
		px = px,
		add = add,
		at = at,
		bar = bar,
		box = box,
		-- From point to point, `points` is x, z, x, z from the number `first` on.
		line = function(points: { number }, thick: number, colour: Colour, first: number?)
			for i = first or 1, #points - 3, 2 do
				local x0, y0 = at(points[i], points[i + 1])
				local x1, y1 = at(points[i + 2], points[i + 3])
				bar(x0, y0, x1, y1, thick, colour)
			end
		end,
		-- In the middle of `x, y`, or from there on.
		word = function(wx: number, wy: number, text: string, how_: Words?)
			local how: Words = how_ or {}
			local size = (how.size or Look.small) * s
			local long, tall = Look.width(text, size / s, s) + px(10), math.ceil(size * 1.1)
			local align = how.align or "middle"
			local from_ = if align == "middle" then wx - long / 2 elseif align == "left" then wx else wx - long
			add({
				x = math.floor(from_),
				y = math.floor(wy - tall / 2),
				w = long,
				h = tall,
				turn = how.turn,
				fill = how.on,
				text = text,
				look = true,
				flat = true,
				size = size,
				colour = how.colour or Paper.ink,
				bold = how.bold,
				align = align,
			})
		end,
	}
end

-- Thin lines over the map, a letter for every column and a number for every row: to tell a friend where. Comes after all that is drawn, because the
-- margins cover what sticks out.
function Paper.frame(plot: Plot, columns: number, rows: number, lines: boolean)
	local px, add, x, y = plot.px, plot.add, plot.x, plot.y
	local left, top, right, bottom = plot.left, plot.top, plot.right, plot.bottom
	local wide, deep = right - left, bottom - top
	local edge = left - x
	add({ x = x, y = y, w = plot.w, h = edge, fill = Paper.paper })
	add({ x = x, y = bottom, w = plot.w, h = y + plot.h - bottom, fill = Paper.paper })
	add({ x = x, y = top, w = edge, h = deep, fill = Paper.paper })
	add({ x = right, y = top, w = x + plot.w - right, h = deep, fill = Paper.paper })
	local gap = px(4)
	add({
		x = left - gap,
		y = top - gap,
		w = wide + gap * 2,
		h = deep + gap * 2,
		line = Paper.ink,
	})
	add({ x = left, y = top, w = wide, h = deep, line = Paper.ink })
	local middle = (edge - gap) / 2 + 1
	local size = math.min(Look.small, middle * 2 / plot.s)
	for i = 1, columns do
		local cx = left + wide * (i - 0.5) / columns
		plot.word(cx, y + middle, string.char(64 + i), { bold = true, size = size })
		if i < columns then
			local at = math.floor(left + wide * i / columns)
			if lines then
				add({ x = at, y = top, w = 1, h = deep, fill = Paper.ink, fade = 0.74 })
			end
		end
	end
	for i = 1, rows do
		local cy = top + deep * (i - 0.5) / rows
		plot.word(x + middle, cy, tostring(i), { bold = true, size = size })
		if i < rows then
			local at = math.floor(top + deep * i / rows)
			if lines then
				add({ x = left, y = at, w = wide, h = 1, fill = Paper.ink, fade = 0.74 })
			end
		end
	end
end

-- Where it was folded: a dark crease with a lit side and a shaded one. Comes last,
-- before what is written on the map by hand.
function Paper.folds(plot: Plot)
	local px, add = plot.px, plot.add
	for i = 1, 3 do
		local x, wide = plot.x + plot.w * i // 4, px(26)
		add({ x = x, y = plot.y, w = 1, h = plot.h, fill = Paper.fold, fade = 0.55 })
		add({ x = x + 1, y = plot.y, w = wide, h = plot.h, fill = Paper.fold, fade = 0.84, fades = "right" })
		add({
			x = x - wide,
			y = plot.y,
			w = wide,
			h = plot.h,
			fill = { 255, 248, 226 },
			fade = 0.88,
			fades = "left",
		})
	end
	local y, tall = plot.y + plot.h // 2, px(26)
	add({ x = plot.x, y = y, w = plot.w, h = 1, fill = Paper.fold, fade = 0.55 })
	add({ x = plot.x, y = y + 1, w = plot.w, h = tall, fill = Paper.fold, fade = 0.84, fades = "down" })
	-- Hands have been on it.
	for _, side in { "right", "left" } do
		local wide = px(70)
		add({
			x = if side == "right" then plot.x else plot.x + plot.w - wide,
			y = plot.y,
			w = wide,
			h = plot.h,
			fill = Paper.fold,
			fade = 0.7,
			fades = side,
		})
	end
end

-- An arrow to the north, `y` is its top.
function Paper.north(plot: Plot, x: number, y: number)
	local px, bar = plot.px, plot.bar
	local thick = math.max(2, px(3))
	plot.word(x, y + px(12), "N", { size = 25, bold = true })
	bar(x, y + px(28), x, y + px(74), thick, Paper.ink)
	bar(x, y + px(27), x - px(9), y + px(46), thick, Paper.ink)
	bar(x, y + px(27), x + px(9), y + px(46), thick, Paper.ink)
end

-- Four parts, dark and light in turn, `studs` long in all.
function Paper.scale(plot: Plot, x: number, y: number, studs: number, text: string)
	local part, tall = math.floor(studs * plot.k / 4), plot.px(7)
	for i = 0, 3 do
		plot.add({
			x = x + part * i,
			y = y,
			w = part,
			h = tall,
			fill = if i % 2 == 0 then Paper.ink else Paper.road,
			line = Paper.ink,
		})
	end
	-- A short one has no room for a zero beside its length.
	if Look.width(text, Look.small, plot.s) + plot.px(20) > part * 4 then
		plot.word(x, y + plot.px(21), text, { align = "left" })
		return
	end
	plot.word(x - plot.px(5), y + plot.px(21), "0", { align = "left" })
	plot.word(x + part * 4 + plot.px(5), y + plot.px(21), text, { align = "right" })
end

return Paper
