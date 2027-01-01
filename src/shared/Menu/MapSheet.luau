--!strict
-- The map of a place (Map/Charts) as a printed sheet (Menu/Paper), with what is
-- marked on it by hand: the ways out in green pen and where quests lead in red. It
-- doesn't say where you are: read the names of the houses. Pure, in pixels of the
-- whole screen.
local Charts = require("../Map/Charts")
local DrawnMap = require("./DrawnMap")
local Features = require("../Features")
local Look = require("./Look")
local Paper = require("./Paper")
local Pencil = require("../Raid/Pencil")
local Sheet = require("./Sheet")
local Story = require("../Raid/Story")
local Style = require("./Style")

type Colour = Style.Colour

export type Way = { name: string, x: number, z: number, open: boolean, note: string, lacks: boolean? }
export type Quest = { text: string, count: string, x: number?, z: number? }

export type Input = {
	x: number, -- the room it has
	y: number,
	w: number,
	h: number,
	s: number,
	chart: Charts.Chart,
	ways: { Way },
	quests: { Quest },
	pencil: Pencil.Kind?, -- what a click draws. Nil where nobody can draw
	drawn: { Pencil.Sheet }?, -- what you and the others did
	view: DrawnMap.View?, -- with the map drawn by hand: what of it is seen
	night: number?, -- how dark it is outside, 0 to 1: white paper would blind
}

local MapSheet = {}

local DARK = 0.6 -- how much darker the paper is at night
local LIST = 420 -- how wide the notes beside it are, at 1920 x 1080
local MARGIN = 34 -- of the paper around what is drawn
local SIDE = 206 -- of the paper too, for its title and what the signs mean
local SQUARE = 40 -- studs, a letter and a number each

local HATCH = 20 -- between the lines of a house that is locked up
local LOBES = 5 -- round shapes that make a wood, besides its middle
local OUTSIDE: Colour = { 122, 112, 92 }
local LIT: Colour = { 164, 153, 130 } -- the ground of a hatched house

-- Lines from the lower left to the upper right, cut at the walls.
local function hatch(plot: Paper.Plot, x0: number, y0: number, x1: number, y1: number)
	local w, h, step = x1 - x0, y1 - y0, HATCH * plot.s * math.sqrt(2)
	for along = step, w + h - step / 2, step do
		local ax, ay = math.min(along, w), math.max(0, along - w)
		local bx, by = math.max(0, along - h), math.min(along, h)
		plot.bar(x0 + ax, y0 + ay, x0 + bx, y0 + by, 1, Paper.house)
	end
end

-- 1 on the map of a single street, less where a whole town has to fit.
local function small(plot: Paper.Plot): number
	return math.clamp(plot.k / (2.4 * plot.s), 0.76, 1)
end

local function house(plot: Paper.Plot, x0: number, y0: number, x1: number, y1: number, open: boolean?)
	local wall = math.max(3, plot.px(5))
	local w, h = x1 - x0, y1 - y0
	plot.add({ x = x0, y = y0, w = w, h = h, fill = if open then Paper.open else LIT, line = Paper.ink })
	if not open then
		hatch(plot, x0, y0, x1, y1)
	end
	-- The walls away from the light are thick, so it stands up from the ground.
	plot.add({ x = x0, y = y1 - 1, w = w + wall - 1, h = wall, fill = Paper.ink })
	plot.add({ x = x1 - 1, y = y0, w = wall, h = h, fill = Paper.ink })
end

-- A fence is a thin line with a post here and there.
local function fence(plot: Paper.Plot, points: { number })
	plot.line(points, math.max(1, plot.px(2)), Paper.ink)
	local tall = plot.px(5)
	for i = 1, #points - 3, 2 do
		local x0, y0 = plot.at(points[i], points[i + 1])
		local x1, y1 = plot.at(points[i + 2], points[i + 3])
		local long = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
		local many = math.max(1, math.floor(long / plot.px(52) + 0.5))
		local ax, ay = -(y1 - y0) / long * tall, (x1 - x0) / long * tall
		for post = 1, many do
			local share = (post - 0.5) / many
			local x, y = x0 + (x1 - x0) * share, y0 + (y1 - y0) * share
			plot.bar(x - ax, y - ay, x + ax, y + ay, math.max(1, plot.px(2)), Paper.ink)
		end
	end
end

-- Crosses in a row: nobody gets through.
local function closed(plot: Paper.Plot, x: number, y0: number, y1: number)
	local many = math.max(1, math.floor((y1 - y0) / plot.px(24)))
	local arm, thick = plot.px(8), math.max(2, plot.px(4))
	for i = 1, many do
		local y = y0 + (y1 - y0) * (i - 0.5) / many
		plot.bar(x - arm, y - arm, x + arm, y + arm, thick, Paper.ink)
		plot.bar(x - arm, y + arm, x + arm, y - arm, thick, Paper.ink)
	end
end

local function ring(plot: Paper.Plot, x: number, y: number, size: number, colour: Colour)
	for i = 0, 1 do -- the pen went round more than once
		local across = size - i * 3
		plot.add({
			x = math.floor(x - across / 2 + i % 2),
			y = math.floor(y - across / 2),
			w = across,
			h = across,
			round = across / 2,
			line = colour,
		})
	end
end

local function number(x: number, y: number, size: number, letters: number, i: number): any
	return {
		x = math.floor(x - size / 2),
		y = math.floor(y - size / 2),
		w = size,
		h = size,
		round = size / 2,
		fill = Paper.pencil,
		text = tostring(i),
		look = true,
		flat = true,
		size = letters,
		bold = true,
		colour = Paper.road,
		align = "middle",
	}
end

-- What the paper says about itself, on its right side.
local function about(plot: Paper.Plot, chart: Charts.Chart)
	local px, word, bar = plot.px, plot.word, plot.bar
	local x, w = plot.right + px(26), px(SIDE - 26)
	local y = plot.top + px(2)
	local lines, size = Look.name(chart.name, w, 34 * plot.s)
	for _, text in lines do
		word(x, y + size / 2, text, { size = size / plot.s, bold = true, align = "left" })
		y += size * 1.05
	end
	for _, text in Look.lines(chart.sheet, w, Look.small, plot.s) do
		word(x, y + px(14), text, { align = "left" })
		y += px(24)
	end
	y += px(18)
	bar(x + px(2), y, x + w, y, 1, Paper.ink)
	y += px(30)
	local wide = px(38)
	for _, text in
		{
			"Open house",
			"Locked house",
			"Wood",
			"Garden, yard",
			"Path",
			"Fence",
			"Closed off",
			"Way out",
			if Features.quests then "Quest" else nil,
		} :: { string }
	do
		local to, middle = x + wide, x + wide / 2
		if text == "Open house" or text == "Locked house" then
			house(plot, x, y - px(11), to - px(4), y + px(9), text == "Open house")
		elseif text == "Wood" then
			plot.add({ x = x, y = y - px(12), w = wide, h = px(24), round = px(10), fill = Paper.wood })
			word(middle, y + px(3), "^", { size = 23, colour = Paper.leaf, bold = true })
		elseif text == "Garden, yard" then
			plot.add({ x = x, y = y - px(11), w = wide, h = px(22), fill = Paper.garden, line = Paper.faint })
		elseif text == "Path" then
			bar(x + px(4), y, to - px(4), y, px(11), Paper.track)
			bar(x + px(4), y, to - px(4), y, px(11) - 2, Paper.road)
		elseif text == "Fence" then
			bar(x, y, to, y, math.max(1, px(2)), Paper.ink)
			for i = 0, 1 do
				local post = x + px(10 + i * 18)
				bar(post, y - px(5), post, y + px(5), math.max(1, px(2)), Paper.ink)
			end
		elseif text == "Closed off" then
			closed(plot, middle, y - px(12), y + px(12))
		elseif text == "Way out" then
			ring(plot, middle, y, px(26), Paper.pen)
		else
			plot.add(number(middle, y, px(26), 20 * plot.s, 1))
		end
		word(to + px(10), y, text, { align = "left" })
		y += px(33)
	end
	local metres = if small(plot) < 1 then 30 else 10
	Paper.scale(plot, x + px(2), plot.bottom - px(34), metres * Story.METRE, `{metres} meters`)
	Paper.north(plot, x + w - px(16), plot.bottom - px(130))
end

-- Everything that is printed. It stays the same while the page is open.
local last: { plot: Paper.Plot, key: string, chart: Charts.Chart }? = nil

-- In a few steps, so it isn't drawn anew all through the evening.
local function shade(input: Input): number
	return 1 - DARK * math.floor((input.night or 0) * 4 + 0.5) / 4
end

-- What the map itself has of the page.
function MapSheet.room(input: { x: number, y: number, w: number, h: number, s: number }): any
	return {
		x = input.x,
		y = input.y,
		w = input.w - math.floor((LIST + 40) * input.s),
		h = input.h,
		s = input.s,
	}
end

local function paper(input: Input): Paper.Plot
	local dim = shade(input)
	local size = `{input.x} {input.y} {input.w} {input.h} {input.s} {dim}`
	local chart = input.chart
	if last and last.key == size and last.chart == chart then
		return last.plot
	end
	local plot = Paper.new(MapSheet.room(input), chart.from, chart.to, MARGIN, SIDE)
	local px, at, k = plot.px, plot.at, plot.k
	-- In whole pixels, and no further than what is drawn.
	local function corners(r: Charts.Rect): (number, number, number, number)
		local x0, y0 = at(math.max(r[1], chart.from.x), math.max(r[2], chart.from.z))
		local x1, y1 = at(math.min(r[3], chart.to.x), math.min(r[4], chart.to.z))
		return math.floor(x0), math.floor(y0), math.floor(x1), math.floor(y1)
	end

	-- A whole town has more woods, and they are smaller on the paper.
	local lobes, trees = if small(plot) < 1 then 3 else LOBES, if small(plot) < 1 then 2 else 3
	for _, wood in chart.woods do
		for i = 0, lobes do
			-- Round its middle, each a little bigger or smaller: the edge is uneven.
			local turn, r = i * 2 * math.pi / lobes + wood[1], wood[3] * (0.5 + (i * 7 + wood[3]) % 5 * 0.04)
			local far = if i == 0 then 0 else wood[3] * 0.62
			r = if i == 0 then wood[3] * 0.8 else r
			local x, y = at(wood[1] + math.cos(turn) * far, wood[2] + math.sin(turn) * far)
			plot.box(x - r * k, y - r * k, x + r * k, y + r * k, { fill = Paper.wood, round = r * k })
		end
	end
	for _, green in chart.green do
		local x0, y0, x1, y1 = corners(green)
		plot.box(x0, y0, x1, y1, { fill = Paper.garden, line = Paper.faint })
	end
	for _, wood in chart.woods do
		for i = 1, trees do
			local turn = i * 2.2 + wood[2]
			local x, y =
				at(wood[1] + math.cos(turn) * wood[3] * 0.55, wood[2] + math.sin(turn) * wood[3] * 0.55)
			plot.word(x, y, "^", { size = 28, colour = Paper.leaf, bold = true })
		end
	end
	local columns = math.ceil((chart.to.x - chart.from.x) / SQUARE)
	local rows = math.ceil((chart.to.z - chart.from.z) / SQUARE)
	for _, path in chart.paths do
		plot.line(path, px(11), Paper.track)
	end
	for _, path in chart.paths do
		plot.line(path, px(11) - 2, Paper.road)
	end
	for _, road in chart.roads do
		local x0, y0, x1, y1 = corners(road)
		plot.add({ x = x0, y = y0, w = x1 - x0, h = y1 - y0, fill = Paper.road })
		local kerb = px(5)
		plot.bar(x0, y0, x1, y0, math.max(2, px(3)), Paper.ink)
		plot.bar(x0, y1, x1, y1, math.max(2, px(3)), Paper.ink)
		plot.bar(x0, y0 - kerb, x1, y0 - kerb, 1, Paper.track)
		plot.bar(x0, y1 + kerb, x1, y1 + kerb, 1, Paper.track)
	end
	for _, away in chart.outside or {} do -- darker and empty: nobody gets there
		local x0, y0, x1, y1 = corners(away)
		plot.add({ x = x0, y = y0, w = x1 - x0, h = y1 - y0, fill = OUTSIDE, fade = 0.45 })
	end
	Paper.frame(plot, columns, rows, true)
	for _, points in chart.fences do
		fence(plot, points)
	end
	for _, one in chart.houses do
		local x0, y0, x1, y1 = corners(one.at)
		house(plot, x0, y0, x1, y1, one.open)
	end
	about(plot, chart)
	Paper.folds(plot)

	-- The names stand over the creases, or some would be hard to read.
	for _, one in chart.houses do
		if one.name then
			local x0, y0, x1 = corners(one.at)
			local lines, size = Look.name(one.name, x1 - x0 - px(8), 27 * plot.s * small(plot))
			local top = y0 + px(9) -- in the back, so what is marked in it doesn't hide it
			if not one.open then -- no line runs through the letters
				local tall = math.floor(#lines * size * 1.08) + px(6)
				plot.add({ x = x0 + 1, y = top - px(3), w = x1 - x0 - 2, h = tall, fill = LIT })
			end
			for i, text in lines do
				local y = top + (i - 0.5) * size * 1.08
				plot.word((x0 + x1) / 2, y, text, { size = size / plot.s, bold = true })
			end
		end
	end
	for _, words in chart.words do
		local x, y = at(words.x, words.z)
		local letters = (if words.small then 21 else 27) * small(plot)
		if small(plot) < 1 and not words.turn and not words.bare then -- so no fence runs through it
			local w, h =
				Look.width(words.text, letters, plot.s) * 0.82 + px(6), math.floor(letters * plot.s * 1.12)
			plot.add({
				x = math.floor(x - w / 2),
				y = math.floor(y - h / 2),
				w = w,
				h = h,
				fill = Paper.paper,
				round = px(3),
			})
		end
		plot.word(x, y, words.text, { size = letters, bold = true, turn = words.turn })
	end
	for _, shut in chart.shut do
		local x, y = at(shut.x, shut.z)
		for _, road in chart.roads do -- right across the one it is on
			if shut.z > road[2] and shut.z < road[4] then
				local _, y0 = at(shut.x, road[2])
				local _, y1 = at(shut.x, road[4])
				closed(plot, x, y0 + px(4), y1 - px(4))
				y = y0
			end
		end
		local text = Look.width(shut.text, 23, plot.s) + px(10)
		x = math.clamp(x, plot.left + px(6) + text / 2, plot.right - px(6) - text / 2)
		plot.word(x, y - px(18), shut.text, { size = 23, bold = true })
	end
	Sheet.dim(plot.sheet, dim)
	last = { plot = plot, key = size, chart = chart }
	return plot
end

-- The one drawn by hand, when that was the last one.
local drawnLast: { chart: Charts.Chart, view: DrawnMap.View, room: any }? = nil

-- Where a point of the screen is on the map that was drawn last, and how many studs
-- around it still mean the same mark. Nil beside it.
function MapSheet.place(x: number, y: number): (number?, number, number)
	local seen = drawnLast
	if seen then
		local chart = seen.chart
		local px, pz, reach = DrawnMap.place(chart.drawing :: any, seen.view, seen.room, x, y)
		local on = px ~= nil
			and px >= chart.from.x
			and px <= chart.to.x
			and pz >= chart.from.z
			and pz <= chart.to.z
		return if on then px else nil, pz, reach
	end
	local plot = if last then last.plot else nil
	if plot == nil or x < plot.left or x > plot.right or y < plot.top or y > plot.bottom then
		return nil, 0, 0
	end
	local from = (last :: any).chart.from
	return from.x + (x - plot.left) / plot.k, from.z + (y - plot.top) / plot.k, plot.px(20) / plot.k
end

local function inside(plot: Paper.Plot, x: number, y: number): boolean
	local edge = plot.px(16)
	return x > plot.left + edge and x < plot.right - edge and y > plot.top + edge and y < plot.bottom - edge
end

local function cross(pen: Paper.Plot, x: number, y: number, arm: number, colour: Colour)
	local thick = math.max(3, pen.px(5))
	for _, turn in { 47, -43 } do -- nobody draws it quite straight
		pen.add({
			x = math.floor(x - arm + 0.5),
			y = math.floor(y - thick / 2 + 0.5),
			w = arm * 2,
			h = thick,
			turn = turn,
			fill = colour,
			round = thick / 2,
		})
	end
end

-- A cross by hand, and what it means.
local function scrawl(pen: Paper.Plot, mark: Pencil.Mark, name: string?)
	local px = pen.px
	local x, y = pen.at(mark.x, mark.z)
	local colour = if name then Paper.blue else Paper.pencil
	local arm = px(15)
	cross(pen, x, y, arm, colour)
	local kind = Pencil.word(mark.kind)
	local text = if name and kind then `{kind} ({name})` else kind or name
	if text == nil then
		return
	end
	local size = 29 * small(pen)
	local w = Look.width(text, size, pen.s) * 0.85 + px(12)
	local left = if x + arm + px(4) + w > pen.right then x - arm - px(4) - w else x + arm + px(4)
	pen.add({
		x = math.floor(left),
		y = math.floor(y - size * pen.s * 0.57),
		w = w,
		h = math.floor(size * pen.s * 1.14),
		fill = Paper.paper,
		fade = 0.12,
		round = px(4),
		text = text,
		look = true,
		flat = true,
		size = size * pen.s,
		bold = true,
		colour = colour,
		align = "middle",
	})
end

-- What can be drawn.
local function pencils(
	sheet: Sheet.Sheet,
	on: Pencil.Kind,
	x: number,
	y: number,
	w: number,
	s: number
): number
	y = Look.heading(sheet, x, y, w, s, "Your pencil")
	local gap, h = math.floor(8 * s), math.floor(50 * s)
	local half = (w - gap) // 2
	for i, one in Pencil.KINDS do
		local left = x + (i - 1) % 2 * (half + gap)
		Look.choice(sheet, left, y, half, h, s, one.id == on, { name = "pencil", arg = one.id })
		Look.words(sheet, left + math.floor(24 * s), y + math.floor(10 * s), half, s, one.name, {
			bold = one.id == on,
			colour = if one.id == on then Look.text else Look.dim,
		})
		if i % 2 == 0 then
			y += h + gap
		end
	end
	local how =
		"Click on the map to draw it there, and on your mark to rub it out. Your squad sees it on theirs."
	for _, text in Look.lines(how, w, Look.small, s) do
		y = Look.words(sheet, x, y, w, s, text, { size = Look.small, colour = Look.dim })
	end
	return y
end

function MapSheet.build(input: Input): Sheet.Sheet
	local drawing, view = input.chart.drawing, input.view
	local byHand = drawing ~= nil and view ~= nil
	drawnLast = if byHand
		then { chart = input.chart, view = view :: DrawnMap.View, room = MapSheet.room(input) }
		else nil
	local plot = if drawing and view
		then DrawnMap.plot(drawing, view, MapSheet.room(input), shade(input))
		else paper(input)
	local sheet: Sheet.Sheet = table.clone(plot.sheet)
	local s, px, at = input.s, plot.px, plot.at
	local pen = table.clone(plot) -- the same paper, but on this sheet
	pen.sheet = sheet
	pen.add = function(element: any)
		Sheet.dim({ element :: Sheet.Element }, math.sqrt(shade(input))) -- what one looks for is a little brighter
		table.insert(sheet, element :: Sheet.Element)
	end

	-- By hand: a ring with the name for a way out, a number for a quest.
	local names: { Sheet.Element } = {}
	for _, way in input.ways do
		local wx, wy = at(way.x, way.z)
		if byHand then
			-- They are drawn on it already; only what is shut today is struck out.
			if not way.open and inside(plot, wx, wy) then
				cross(pen, wx, wy, px(20), Paper.pencil)
			end
			continue
		end
		local size, colour = px(58) * small(plot), if way.open then Paper.pen else Paper.ink
		ring(pen, wx, wy, size, colour)
		local text = Look.width(way.name, 32 * small(plot), s) + px(18)
		-- Beside it, so the place itself stays free.
		local tx = wx + size / 2 + px(7)
		local left = wx - size / 2 - px(7) - text
		local edge = small(plot) < 1
			and wx < plot.left + (plot.right - plot.left) / 3
			and left > plot.left + px(4)
		if edge or tx + text > plot.right - px(4) then
			tx = wx - size / 2 - px(7) - text
		end
		local ty = math.min(wy - px(4), plot.bottom - px(40))
		-- Under another name rather than over it.
		for _, other in names do
			if tx < other.x + other.w and other.x < tx + text and math.abs(ty - other.y) < other.h then
				ty = other.y + other.h + px(3)
			end
		end
		pen.add({
			x = math.floor(tx),
			y = math.floor(ty),
			w = text,
			h = px(36) * small(plot),
			fill = Paper.paper,
			fade = 0.08,
			round = px(4),
			line = colour,
			text = way.name,
			look = true,
			flat = true,
			size = 32 * s * small(plot),
			bold = true,
			colour = colour,
			align = "middle",
		})
		table.insert(names, sheet[#sheet])
	end
	local put: { { x: number, y: number } } = {}
	for i, quest in input.quests do
		if quest.x and quest.z and (not byHand or inside(plot, at(quest.x, quest.z))) then
			local size = px(38) * small(plot)
			local qx, qy = at(quest.x, quest.z)
			for _, other in put do -- two in one place stand next to each other
				if math.abs(other.x - qx) < size and math.abs(other.y - qy) < size then
					qx = other.x + size + px(4)
				end
			end
			table.insert(put, { x = qx, y = qy })
			pen.add(number(qx, qy, size, 27 * s * small(plot), i))
		end
	end

	if input.pencil then
		-- All of the paper that is a map can be drawn on.
		table.insert(
			sheet,
			{
				x = plot.left,
				y = plot.top,
				w = plot.right - plot.left,
				h = plot.bottom - plot.top,
				action = { name = "draw" },
			} :: Sheet.Element
		)
	end
	for _, one in input.drawn or {} do
		for _, mark in one.marks do
			if not byHand or inside(plot, at(mark.x, mark.z)) then
				scrawl(pen, mark, one.name)
			end
		end
	end

	-- The notes beside it.
	local notes: Sheet.Sheet = {}
	local function done(): Sheet.Sheet
		Sheet.dim(notes, 1 - 0.3 * (input.night or 0))
		return table.move(notes, 1, #notes, #sheet + 1, sheet)
	end
	local notesW = px(LIST)
	local nx, ny = input.x + input.w - notesW, input.y
	ny = Look.heading(notes, nx, ny, notesW, s, "Ways out")
	for _, way in input.ways do
		Look.words(notes, nx, ny, notesW, s, way.name, { colour = if way.open then Look.text else Look.dim })
		ny = Look.words(notes, nx, ny, notesW, s, way.note, {
			colour = if not way.open then Look.dim elseif way.lacks then Look.amber else Look.good,
			align = "right",
		}) + px(4)
	end
	if input.pencil then
		ny = pencils(notes, input.pencil, nx, ny + px(26), notesW, s)
		if byHand then
			local how = "Turn the mouse wheel over it to look closer."
			for _, text in Look.lines(how, notesW, Look.small, s) do
				ny = Look.words(notes, nx, ny, notesW, s, text, { size = Look.small, colour = Look.dim })
			end
		end
	end
	if not Features.quests then
		return done()
	end
	ny = Look.heading(notes, nx, ny + px(26), notesW, s, "Quests here")
	if #input.quests == 0 then
		Look.words(notes, nx, ny, notesW, s, "Nothing to do here now", { colour = Look.dim })
	end
	for i, quest in input.quests do
		if ny > input.y + input.h - px(60) then
			break
		end
		if quest.x then
			pen.add(number(nx + px(15), ny + px(16), px(30), Look.small * s, i))
		end
		local from = px(42)
		local lines, size = Look.name(quest.text, notesW - from - px(60), Look.small * s)
		Look.words(notes, nx, ny + px(3), notesW, s, quest.count, { size = Look.small, align = "right" })
		for _, text in lines do
			ny = Look.words(notes, nx + from, ny + px(3), notesW - from, s, text, { size = size / s })
		end
		ny += px(12)
	end
	return done()
end

-- For a piece of the same map elsewhere (Menu/MapPiece).
MapSheet.LIT = LIT
MapSheet.OUTSIDE = OUTSIDE
MapSheet.house = house
MapSheet.fence = fence
MapSheet.ring = ring

return MapSheet
