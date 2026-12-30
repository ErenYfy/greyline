--!strict
-- The paper map (Map/Charts) as a sheet, with what is marked on it in pen: the
-- ways out and where quests lead. It doesn't say where you are: read the names of
-- the houses. Pure, in pixels of the whole screen.
local Charts = require("../Map/Charts")
local Look = require("./Look")
local Sheet = require("./Sheet")
local Story = require("../Raid/Story")
local Style = require("./Style")

type Colour = Style.Colour

export type Way = { name: string, x: number, z: number, open: boolean, note: string }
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
}

local MapSheet = {}

local LIST = 420 -- how wide the notes beside it are, at 1920 x 1080
local MARGIN = 46 -- of the paper around what is drawn
local SQUARE = 40 -- studs, a letter and a number each

local PAPER: Colour = { 189, 180, 154 }
local FOLD: Colour = { 150, 141, 116 }
local INK: Colour = { 54, 50, 44 }
local ROAD: Colour = { 214, 207, 184 }
local GREEN: Colour = { 163, 164, 126 }
local WOOD: Colour = { 104, 116, 82 }
local HOUSE: Colour = { 141, 133, 114 }
local OPEN: Colour = { 168, 132, 98 }
local PEN: Colour = { 40, 92, 58 } -- a way out
local PENCIL: Colour = { 150, 40, 32 } -- a quest

-- For other maps on the same paper (Menu/ValleySheet).
MapSheet.INKS = {
	paper = PAPER,
	fold = FOLD,
	ink = INK,
	road = ROAD,
	green = GREEN,
	wood = WOOD,
	house = HOUSE,
	pencil = PENCIL,
} :: { [string]: Colour }

function MapSheet.build(input: Input): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s, chart = input.s, input.chart
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end

	-- The paper as big as fits, in the middle of what the notes leave.
	local wide, deep = chart.to.x - chart.from.x, chart.to.z - chart.from.z
	local room, margin = input.w - px(LIST + 40), px(MARGIN)
	local k = math.min((room - margin * 2) / wide, (input.h - margin * 2) / deep)
	local w, h = math.floor(wide * k) + margin * 2, math.floor(deep * k) + margin * 2
	local left, top = input.x + (room - w) // 2, input.y + (input.h - h) // 2
	local function at(x: number, z: number): (number, number)
		return left + margin + (x - chart.from.x) * k, top + margin + (z - chart.from.z) * k
	end
	local function rect(r: Charts.Rect, more: any)
		local x0, y0 = at(math.max(r[1], chart.from.x), math.max(r[2], chart.from.z))
		local x1, y1 = at(math.min(r[3], chart.to.x), math.min(r[4], chart.to.z))
		more.x, more.y = math.floor(x0), math.floor(y0)
		more.w, more.h = math.floor(x1) - math.floor(x0), math.floor(y1) - math.floor(y0)
		add(more)
	end
	-- From point to point, `points` is x, z, x, z.
	local function line(points: { number }, thick: number, colour: Colour, fade: number?)
		for i = 1, #points - 3, 2 do
			local x0, y0 = at(points[i], points[i + 1])
			local x1, y1 = at(points[i + 2], points[i + 3])
			local long = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) + thick
			add({
				x = (x0 + x1 - long) / 2,
				y = (y0 + y1 - thick) / 2,
				w = long,
				h = thick,
				turn = math.deg(math.atan2(y1 - y0, x1 - x0)),
				fill = colour,
				fade = fade,
			})
		end
	end
	local function word(x: number, y: number, room_: number, text: string, how: any)
		local size = (how.size or Look.small) * s
		add({
			x = math.floor(x - room_ / 2),
			y = math.floor(y - size * 0.6),
			w = math.floor(room_),
			h = math.ceil(size * 1.2),
			text = text,
			look = true,
			flat = true,
			size = size,
			colour = how.colour or INK,
			bold = how.bold,
			align = "middle",
			fade = how.fade,
		})
	end

	add({ x = left + px(5), y = top + px(7), w = w, h = h, fill = { 0, 0, 0 }, fade = 0.5 })
	add({ x = left, y = top, w = w, h = h, fill = PAPER })
	for _, green in chart.green do
		rect(green, { fill = GREEN, fade = 0.35 })
	end
	-- Woods as the trees they are made of, in a sunflower's order.
	for _, wood in chart.woods do
		local r = wood[3]
		local many = math.floor(r * r / 12)
		for i = many, 1, -1 do
			local far, turn = r * math.sqrt((i - 0.5) / many) * 0.8, i * 2.4
			local size = math.floor((6 + i % 3) * k)
			local x, y = at(wood[1] + math.cos(turn) * far, wood[2] + math.sin(turn) * far)
			x, y = math.floor(x - size / 2), math.floor(y - size / 2)
			add({ x = x, y = y, w = size, h = size, fill = WOOD, fade = 0.25, round = size / 2, line = INK })
		end
	end
	-- A letter and a number for every square, to tell a friend.
	local thin = math.max(1, px(1))
	local column = 0
	local step = SQUARE
	for x = chart.from.x + step, chart.to.x - 1, step do
		local x0, y0 = at(x, chart.from.z)
		add({ x = math.floor(x0), y = y0, w = thin, h = h - margin * 2, fill = INK, fade = 0.78 })
	end
	for x = chart.from.x, chart.to.x - 1, step do
		column += 1
		local x0 = at(math.min(x + step / 2, chart.to.x), 0)
		local letter = string.char(64 + column)
		word(x0, top + margin / 2, margin, letter, { bold = true })
		word(x0, top + h - margin / 2, margin, letter, { bold = true })
	end
	local row = 0
	for z = chart.from.z + step, chart.to.z - 1, step do
		local _, y0 = at(0, z)
		add({ x = left + margin, y = math.floor(y0), w = w - margin * 2, h = thin, fill = INK, fade = 0.78 })
	end
	for z = chart.from.z, chart.to.z - 1, step do
		row += 1
		local _, y0 = at(0, math.min(z + step / 2, chart.to.z))
		word(left + margin / 2, y0, margin, tostring(row), { bold = true })
		word(left + w - margin / 2, y0, margin, tostring(row), { bold = true })
	end
	for _, road in chart.roads do
		rect(road, { fill = ROAD })
		line({ road[1], road[2], road[3], road[2] }, math.max(2, px(2)), INK)
		line({ road[1], road[4], road[3], road[4] }, math.max(2, px(2)), INK)
	end
	for _, path in chart.paths do
		line(path, math.max(3, px(5)), ROAD)
	end
	for _, fence in chart.fences do
		line(fence, math.max(1, px(2)), INK, 0.35)
	end
	for _, house in chart.houses do
		rect(house.at, { fill = if house.open then OPEN else HOUSE, line = INK })
	end
	for _, words in chart.words do
		local x, y = at(words.x, words.z)
		word(x, y, words.wide * k, words.text, { size = 25, bold = true, fade = 0.15 })
	end
	for _, house in chart.houses do
		if house.name then
			local a = house.at
			local x, y = at((a[1] + a[3]) / 2, a[2])
			local lines, size = Look.name(house.name, (a[3] - a[1]) * k - px(8), 24 * s)
			for i, text in lines do
				word(x, y + px(8) + (i - 0.5) * size * 1.05, (a[3] - a[1]) * k, text, {
					size = size / s,
					bold = true,
				})
			end
		end
	end
	for _, shut in chart.shut do
		local x, y = at(shut.x, shut.z)
		for _, turn in { 45, -45 } do
			local long, thick = px(44), math.max(3, px(5))
			add({ x = x - long / 2, y = y - thick / 2, w = long, h = thick, turn = turn, fill = INK })
		end
		local text = Look.width(shut.text, Look.small, s) + px(20)
		word(math.max(x, left + margin + text / 2), y - px(74), text, shut.text, { bold = true })
	end

	-- Where it was folded, and the edge of what is drawn.
	for i = 1, 3 do
		add({ x = left + w * i // 4, y = top, w = px(2), h = h, fill = FOLD, fade = 0.5 })
		add({
			x = left + w * i // 4 + px(2),
			y = top,
			w = px(16),
			h = h,
			fill = FOLD,
			fade = 0.8,
			fades = "right",
		})
	end
	add({ x = left, y = top + h // 2, w = w, h = px(2), fill = FOLD, fade = 0.5 })
	add({ x = left, y = top + h // 2 + px(2), w = w, h = px(16), fill = FOLD, fade = 0.8, fades = "down" })
	add({ x = left + margin, y = top + margin, w = w - margin * 2, h = h - margin * 2, line = INK })

	-- North, how far 10 metres are, and the small print.
	local x, y = left + w - margin - px(46), top + margin + px(16)
	add({ x = x, y = y + px(30), w = px(3), h = px(46), fill = INK })
	for side = -1, 1, 2 do
		add({
			x = x - px(8) + side * px(6),
			y = y + px(36),
			w = px(20),
			h = px(3),
			turn = side * 55,
			fill = INK,
		})
	end
	word(x + px(1), y + px(14), px(40), "N", { size = 28, bold = true })
	local metres = 10 * Story.METRE * k
	local barX, barY = left + margin + px(20), top + h - margin - px(26)
	add({ x = barX, y = barY, w = metres / 2, h = px(6), fill = INK })
	add({ x = barX + metres / 2, y = barY, w = metres / 2, h = px(6), fill = PAPER, line = INK })
	word(barX + metres / 2, barY - px(18), metres + px(60), "10 metres", { bold = true })
	local small = math.ceil(Look.width(chart.sheet, Look.small, s)) + px(8)
	word(left + w - margin - small / 2 - px(8), top + h - margin - px(20), small, chart.sheet, {})

	-- In pen: a ring with the name for a way out, a cross for a quest.
	for _, way in input.ways do
		local wx, wy = at(way.x, way.z)
		local size, colour = px(54), if way.open then PEN else INK
		add({ x = wx - size / 2, y = wy - size / 2, w = size, h = size, round = size / 2, line = colour })
		add({
			x = wx - size / 2 + 2,
			y = wy - size / 2 + 2,
			w = size - 4,
			h = size - 4,
			round = size / 2,
			line = colour,
		})
		local text = Look.width(way.name, 28, s) + px(30)
		local tx = math.clamp(wx, left + margin + text / 2, left + w - margin - text / 2)
		add({ x = tx - text / 2, y = wy + size / 2 + px(4), w = text, h = px(34), fill = PAPER, fade = 0.15 })
		word(tx, wy + size / 2 + px(21), text, way.name, { size = 28, bold = true, colour = colour })
	end
	local put: { { x: number, y: number } } = {}
	for i, quest in input.quests do
		if quest.x and quest.z then
			local size = px(36)
			local qx, qy = at(quest.x, quest.z)
			for _, other in put do -- two in one place stand next to each other
				if math.abs(other.x - qx) < size and math.abs(other.y - qy) < size then
					qx = other.x + size + px(4)
				end
			end
			table.insert(put, { x = qx, y = qy })
			add({
				x = qx - size / 2,
				y = qy - size / 2,
				w = size,
				h = size,
				round = size / 2,
				fill = PENCIL,
				text = tostring(i),
				look = true,
				flat = true,
				size = 25 * s,
				bold = true,
				colour = { 240, 232, 212 },
				align = "middle",
			})
		end
	end

	-- The notes beside it.
	local notesW = px(LIST)
	local nx, ny = input.x + input.w - notesW, input.y
	ny = Look.words(sheet, nx, ny, notesW, s, chart.name, { size = 34, bold = true }) + px(22)
	ny = Look.heading(sheet, nx, ny, notesW, s, "Ways out")
	for _, way in input.ways do
		Look.words(sheet, nx, ny, notesW, s, way.name, { colour = if way.open then Look.text else Look.dim })
		ny = Look.words(sheet, nx, ny, notesW, s, way.note, {
			colour = if way.open then Look.good else Look.dim,
			align = "right",
		}) + px(4)
	end
	ny = Look.heading(sheet, nx, ny + px(26), notesW, s, "Quests here")
	if #input.quests == 0 then
		Look.words(sheet, nx, ny, notesW, s, "Nothing to do here now", { colour = Look.dim })
	end
	for i, quest in input.quests do
		if ny > input.y + input.h - px(110) then
			break
		end
		local numbered = quest.x ~= nil
		if numbered then
			add({
				x = nx,
				y = ny + px(1),
				w = px(30),
				h = px(30),
				round = px(15),
				fill = PENCIL,
				text = tostring(i),
				look = true,
				flat = true,
				size = Look.small * s,
				bold = true,
				colour = Look.text,
				align = "middle",
			})
		end
		local from = px(42)
		local lines, size = Look.name(quest.text, notesW - from - px(60), Look.small * s)
		Look.words(sheet, nx, ny + px(3), notesW, s, quest.count, { size = Look.small, align = "right" })
		for _, text in lines do
			ny = Look.words(sheet, nx + from, ny + px(3), notesW - from, s, text, { size = size / s })
		end
		ny += px(12)
	end
	-- What the two colours of the houses mean.
	local key = input.y + input.h - px(34)
	for i, text in { "Open, one can go in", "Locked up" } do
		local kx = nx + (i - 1) * px(230)
		add({ x = kx, y = key + px(5), w = px(24), h = px(24), fill = if i == 1 then OPEN else HOUSE })
		Look.words(
			sheet,
			kx + px(34),
			key + px(4),
			px(156),
			s,
			text,
			{ size = Look.small, colour = Look.dim }
		)
	end
	return sheet
end

return MapSheet
