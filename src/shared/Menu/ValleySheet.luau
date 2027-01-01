--!strict
-- The map of the whole valley (Map/Valley) as a printed sheet (Menu/Paper), with a
-- pin for every place in Raid/Grounds. The one that is open is marked in red
-- pencil, the others wait. Pure, in pixels of the screen.
local Grounds = require("../Raid/Grounds")
local Look = require("./Look")
local Paper = require("./Paper")
local Sheet = require("./Sheet")
local Story = require("../Raid/Story")
local Style = require("./Style")
local Valley = require("../Map/Valley")

type Colour = Style.Colour

export type Input = {
	x: number, -- the room it has
	y: number,
	w: number,
	h: number,
	s: number,
	picked: string, -- id of a place
	action: string, -- what a click on a pin does, with its id
}

local ValleySheet = {}

local MARGIN = 26 -- of the paper around what is drawn, at 1920 x 1080
local TIE = 160 -- studs between the ties of the railway
local HOUSES = 1.4 -- drawn bigger than they are, or nobody sees them
local ALONE = 50 -- studs: a wider one is part of a bigger building

-- What the lines mean, in two columns. In the corner where nothing is.
local KEY = { "Wood", "Field", "Height, meters", "Road", "Track", "Railway" }
local KEY_W, KEY_H, KEY_ROW = 384, 218, 30

local function inWood(x: number, z: number): boolean
	for _, wood in Valley.woods do
		if x > wood[1] + 20 and x < wood[3] - 20 and z > wood[2] + 20 and z < wood[4] - 20 then
			return true
		end
	end
	return false
end

-- By the name of a place or by the key.
local function taken(x: number, z: number): boolean
	for _, ground in Grounds.list do
		local name = ground.label or ground
		if math.abs(name.x - x) < 330 and math.abs(name.z - z) < 110 then
			return true
		end
	end
	return x < Valley.from.x + 1350 and z < Valley.from.z + 700
end

local function railway(plot: Paper.Plot, points: { number })
	plot.line(points, math.max(2, plot.px(3)), Paper.ink)
	local tall, thin = plot.px(6), math.max(1, plot.px(2))
	local over = TIE / 2 -- the ties go on evenly round the bends
	for i = 1, #points - 3, 2 do
		local dx, dz = points[i + 2] - points[i], points[i + 3] - points[i + 1]
		local long = math.sqrt(dx * dx + dz * dz)
		local ax, az = -dz / long * tall, dx / long * tall
		while over < long do
			local x, y = plot.at(points[i] + dx * over / long, points[i + 1] + dz * over / long)
			plot.bar(x - ax, y - az, x + ax, y + az, thin, Paper.ink)
			over += TIE
		end
		over -= long
	end
end

-- Height lines, each with its number where it runs straight longest.
local function heights(plot: Paper.Plot)
	for _, line in Valley.heights do
		plot.line(line, math.max(1, plot.px(1.6)), Paper.height, 2)
		local best, spot = 0, 0
		for i = 2, #line - 3, 2 do
			local x, z = (line[i] + line[i + 2]) / 2, (line[i + 1] + line[i + 3]) / 2
			local long = math.abs(line[i + 2] - line[i]) + math.abs(line[i + 3] - line[i + 1])
			if long > best and not taken(x, z) then
				best, spot = long, i
			end
		end
		if spot > 0 then
			local x0, y0 = plot.at(line[spot], line[spot + 1])
			local x1, y1 = plot.at(line[spot + 2], line[spot + 3])
			local turn = math.deg(math.atan2(y1 - y0, x1 - x0))
			local mx, mz = (line[spot] + line[spot + 2]) / 2, (line[spot + 1] + line[spot + 3]) / 2
			plot.word((x0 + x1) / 2, (y0 + y1) / 2, tostring(line[1]), {
				size = 18,
				colour = Paper.height,
				bold = true,
				turn = if turn > 90 then turn - 180 elseif turn < -90 then turn + 180 else turn,
				on = if inWood(mx, mz) then Paper.wood else Paper.paper,
			})
		end
	end
end

local function key(plot: Paper.Plot)
	local px, bar = plot.px, plot.bar
	local x, y = plot.left + px(14), plot.top + px(14)
	plot.add({ x = x, y = y, w = px(KEY_W), h = px(KEY_H), fill = Paper.paper, line = Paper.ink })
	plot.word(x + px(12), y + px(27), Grounds.TOWN, { size = 36, bold = true, align = "left" })
	plot.word(x + px(KEY_W - 10), y + px(31), "The whole valley", { align = "right" })
	bar(x + px(16), y + px(52), x + px(KEY_W - 16), y + px(52), 1, Paper.ink)
	for i, text in KEY do
		local column, row = (i - 1) // 3, (i - 1) % 3
		local from, cy = x + px(18 + column * 205), y + px(74 + row * KEY_ROW)
		local to = from + px(34)
		local patch = { x = from, y = cy - px(9), w = px(34), h = px(18) }
		if text == "Wood" then
			plot.add({ x = patch.x, y = patch.y, w = patch.w, h = patch.h, fill = Paper.wood, round = px(7) })
			plot.word((from + to) / 2, cy + px(3), "^^", { colour = Paper.leaf, bold = true })
		elseif text == "Field" then
			plot.add({
				x = patch.x,
				y = patch.y,
				w = patch.w,
				h = patch.h,
				fill = Paper.garden,
				line = Paper.faint,
			})
		elseif text == "Height, meters" then
			bar(from, cy, to, cy, math.max(1, px(1.6)), Paper.height)
		elseif text == "Road" then
			bar(from, cy, to, cy, px(10), Paper.ink)
			bar(from, cy, to, cy, px(10) - 2, Paper.road)
		elseif text == "Track" then
			bar(from, cy, to, cy, math.max(1, px(2)), Paper.track)
		else
			bar(from, cy, to, cy, math.max(2, px(3)), Paper.ink)
			for i_ = 0, 2 do
				local tie = from + px(6 + i_ * 11)
				bar(tie, cy - px(6), tie, cy + px(6), math.max(1, px(2)), Paper.ink)
			end
		end
		plot.word(to + px(10), cy, text, { align = "left" })
	end
	Paper.scale(plot, x + px(18), y + px(KEY_H - 46), 200 * Story.METRE, "200 meters")
end

-- The paper as it is drawn for one size: hundreds of pieces that never change.
local last: { plot: Paper.Plot, key: string }? = nil

local function paper(input: Input): Paper.Plot
	local size = `{input.x} {input.y} {input.w} {input.h} {input.s}`
	if last and last.key == size then
		return last.plot
	end
	local plot = Paper.new(input, Valley.from, Valley.to, MARGIN, 0)
	local px, k, at, line = plot.px, plot.k, plot.at, plot.line
	local thin = math.max(1, px(2))

	-- Many shapes of one colour, one wood.
	for _, wood in Valley.woods do
		local x0, y0 = at(wood[1], wood[2])
		local x1, y1 = at(wood[3], wood[4])
		plot.box(x0, y0, x1, y1, {
			turn = if wood[5] == 0 then nil else wood[5],
			fill = Paper.wood,
			round = math.min(x1 - x0, y1 - y0) / 2,
		})
	end
	for _, field in Valley.fields do
		local x0, y0 = at(field[1] - field[3] * 0.9, field[2] - field[4] * 0.9)
		local x1, y1 = at(field[1] + field[3] * 0.9, field[2] + field[4] * 0.9)
		plot.box(x0, y0, x1, y1, { fill = Paper.garden, line = Paper.faint })
		for i = 1, 2 do
			local y = y0 + (y1 - y0) * i / 3
			plot.box(x0, y, x1, y + 1.5, { fill = Paper.faint })
		end
	end
	for _, garden in Valley.gardens do
		local x0, y0 = at(garden[1], garden[2])
		local x1, y1 = at(garden[3], garden[4])
		plot.box(x0, y0, x1, y1, { fill = Paper.garden, line = Paper.faint })
	end
	heights(plot)
	for _, tree in Valley.trees do
		if not taken(tree[1], tree[2]) then
			local x, y = at(tree[1], tree[2])
			plot.word(x, y, "^ ^", { size = 23, colour = Paper.leaf, bold = true })
		end
	end

	local wide = math.floor(Valley.WIDE * k)
	line(Valley.river, wide + px(3), Paper.bank)
	line(Valley.river, wide, Paper.water)
	for _, track in Valley.tracks do
		line(track, thin, Paper.track)
	end
	for _, belt in Valley.belts do -- what carries the coal
		line(belt, px(5), Paper.ink)
	end
	local street, road = math.max(4, math.floor(26 * k)), math.max(6, math.floor(38 * k))
	for pass = 1, 2 do
		local more = if pass == 1 then 2 else 0
		local colour = if pass == 1 then Paper.ink else Paper.road
		for _, way in Valley.streets do
			line(way, street + more, colour)
		end
		line(Valley.road, road + more, colour)
	end
	for _, bridge in Valley.bridges do
		for _, side in { -1, 1 } do
			local x, y0 = at(bridge[1], bridge[2])
			local _, y1 = at(bridge[1], bridge[3])
			x += side * (street / 2 + px(3))
			plot.bar(x, y0, x, y1, px(4), Paper.ink)
		end
	end
	for _, rail in Valley.rails do
		railway(plot, rail)
	end

	-- The heap: its foot, its top, and the slope between them.
	local heap = Valley.heap
	for i, share in { 1, 0.4 } do
		local x0, y0 = at(heap[1] - heap[3] * share, heap[2] - heap[4] * share)
		local x1, y1 = at(heap[1] + heap[3] * share, heap[2] + heap[4] * share)
		plot.box(x0, y0, x1, y1, {
			fill = if i == 1 then Paper.garden else Paper.faint,
			line = Paper.ink,
			round = (y1 - y0) / 2,
		})
	end
	for i = 1, 7 do
		local turn = i / 7 * 2 * math.pi
		local x0, y0 =
			at(heap[1] + math.cos(turn) * heap[3] * 0.84, heap[2] + math.sin(turn) * heap[4] * 0.84)
		local x1, y1 =
			at(heap[1] + math.cos(turn) * heap[3] * 0.52, heap[2] + math.sin(turn) * heap[4] * 0.52)
		plot.bar(x0, y0, x1, y1, thin, Paper.ink)
	end

	for _, house in Valley.houses do
		local x, y = at(house[1], house[2])
		local w, h = math.max(3, house[3] * HOUSES * k), math.max(3, house[4] * HOUSES * k)
		plot.add({
			x = math.floor(x - w / 2 + 0.5),
			y = math.floor(y - h / 2 + 0.5),
			w = math.floor(w + 0.5),
			h = math.floor(h + 0.5),
			turn = if house[5] == 0 then nil else house[5],
			fill = Paper.house,
			line = if house[3] < ALONE and house[4] < ALONE then Paper.road else nil,
		})
	end
	-- A church has a cross on every map.
	local cx, cy = at(Valley.church[1], Valley.church[2])
	plot.bar(cx, cy - px(10), cx, cy + px(12), thin, Paper.road)
	plot.bar(cx - px(6), cy - px(3), cx + px(6), cy - px(3), thin, Paper.road)
	for _, word in Valley.words do
		local x, y = at(word.x, word.z)
		plot.word(x, y, word.text, {
			colour = if word.water then Paper.bank else Paper.ink,
			bold = word.water,
			turn = word.turn,
		})
	end

	Paper.frame(plot, 6, 4, true)
	key(plot)
	Paper.north(plot, plot.right - px(36), plot.top + px(14))
	Paper.folds(plot)
	last = { plot = plot, key = size }
	return plot
end

function ValleySheet.build(input: Input): Sheet.Sheet
	local plot = paper(input)
	local sheet = table.clone(plot.sheet)
	local s, px = input.s, plot.px
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	for _, ground in Grounds.list do
		local open, picked = ground.open == true, ground.id == input.picked
		local x, y = plot.at(ground.x, ground.z)
		local letters = if open then 28 else 22
		local dot = px(if open then 24 else 13)
		local w, h = Look.width(ground.name, letters, s) + px(if open then 18 else 6), px(letters * 1.15)
		local gap = dot / 2 + px(if open then 11 else 5)
		local tx, ty = x - w / 2, y - h / 2
		if ground.side == "left" then
			tx = x - gap - w
		elseif ground.side == "right" then
			tx = x + gap
		elseif ground.side == "up" then
			ty = y - gap - h
		else
			ty = y + gap
		end
		if ground.label then
			local mx, my = plot.at(ground.label.x, ground.label.z)
			tx, ty = mx - w / 2, my - h / 2
		end
		tx = math.clamp(tx, plot.left + px(4), plot.right - px(4) - w)
		local colour = if open then Paper.pencil else Paper.ink
		add({
			x = math.floor(x - dot / 2),
			y = math.floor(y - dot / 2),
			w = dot,
			h = dot,
			round = dot / 2,
			fill = if open or picked then colour else Paper.paper,
			line = colour,
		})
		if open then
			for i = 1, 2 do -- drawn round it twice
				local ring = dot + px(12) + i * 2
				add({
					x = math.floor(x - ring / 2),
					y = math.floor(y - ring / 2),
					w = ring,
					h = ring,
					round = ring / 2,
					line = colour,
				})
			end
		end
		add({
			x = math.floor(tx),
			y = math.floor(ty),
			w = w,
			h = h,
			fill = if picked then colour else Paper.paper,
			fade = if picked then 0 else 0.08,
			round = px(4),
			line = if open and not picked then colour else nil,
			over = if picked then nil else Paper.road,
			text = ground.name,
			look = true,
			flat = true,
			size = letters * s,
			bold = true,
			colour = if picked then Paper.road else colour,
			align = "middle",
			action = { name = input.action, arg = ground.id },
		})
	end
	return sheet
end

return ValleySheet
