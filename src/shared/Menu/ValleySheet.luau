--!strict
-- The map of the whole valley (Map/Valley) on the same paper as a chart
-- (Menu/MapSheet), with a pin for every place in Raid/Grounds. The one that is
-- open is marked in red pencil, the others wait. Pure, in pixels of the screen.
local Grounds = require("../Raid/Grounds")
local Look = require("./Look")
local MapSheet = require("./MapSheet")
local Sheet = require("./Sheet")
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

local MARGIN = 14 -- of the paper around what is drawn, at 1920 x 1080
local TIE = 26 -- studs between the ties of the railway
local HOUSES = 1.5 -- drawn bigger than they are, or nobody sees them

local INKS = MapSheet.INKS
local WATER: Colour = { 118, 134, 136 }
local HEAP: Colour = { 122, 114, 98 }

-- The paper as it is drawn for one size: hundreds of pieces that never change.
type Paper = { sheet: Sheet.Sheet, key: string, k: number, x: number, y: number, w: number, h: number }
local last: Paper? = nil

local function paper(input: Input): Paper
	local key = `{input.x} {input.y} {input.w} {input.h} {input.s}`
	if last and last.key == key then
		return last
	end
	local sheet: Sheet.Sheet = {}
	local s, from, to = input.s, Valley.from, Valley.to
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	local margin = px(MARGIN)
	local k = math.min((input.w - margin * 2) / (to.x - from.x), (input.h - margin * 2) / (to.z - from.z))
	local w, h = math.floor((to.x - from.x) * k) + margin * 2, math.floor((to.z - from.z) * k) + margin * 2
	local left, top = math.floor(input.x + (input.w - w) / 2), math.floor(input.y + (input.h - h) / 2)
	local function at(x: number, z: number): (number, number)
		return left + margin + (x - from.x) * k, top + margin + (z - from.z) * k
	end
	local function box(x: number, z: number, wide: number, deep: number, more: any)
		local mx, my = at(x, z)
		more.x, more.y = mx - wide * k / 2, my - deep * k / 2
		more.w, more.h = wide * k, deep * k
		add(more)
	end
	local function line(points: { number }, thick: number, colour: Colour, fade: number?)
		for i = 1, #points - 3, 2 do
			local x0, y0 = at(points[i], points[i + 1])
			local x1, y1 = at(points[i + 2], points[i + 3])
			local long = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2) + thick * 0.8
			local mx, my = (x0 + x1) / 2, (y0 + y1) / 2
			local flat = math.atan2(y1 - y0, x1 - x0)
			-- What runs off the edge ends with the paper.
			local over = math.max(
				left + 2 - (mx - long / 2 * math.abs(math.cos(flat))),
				mx + long / 2 * math.abs(math.cos(flat)) - (left + w - 2),
				0
			)
			long -= over
			mx += if mx < left + w / 2 then over / 2 else -over / 2
			add({
				x = mx - long / 2,
				y = my - thick / 2,
				w = long,
				h = thick,
				turn = math.deg(flat),
				fill = colour,
				fade = fade,
			})
		end
	end

	add({ x = left + px(5), y = top + px(7), w = w, h = h, fill = { 0, 0, 0 }, fade = 0.5 })
	add({ x = left, y = top, w = w, h = h, fill = INKS.paper })
	for _, field in Valley.fields do
		box(field[1], field[2], field[3] * 1.8, field[4] * 1.8, { fill = INKS.green, fade = 0.3 })
	end
	for _, wood in Valley.woods do
		local size = wood[3] * 2 * k
		local x, y = at(wood[1], wood[2])
		add({
			x = x - size / 2,
			y = y - size / 2,
			w = size,
			h = size,
			round = size / 2,
			fill = INKS.wood,
			fade = 0.62,
		})
	end
	line(Valley.river, 84 * k, WATER)
	for _, track in Valley.tracks do
		line(track, math.max(1, px(2)), INKS.ink, 0.55)
	end
	for _, street in Valley.streets do
		line(street, math.max(3, 24 * k), INKS.road)
	end
	line(Valley.road, math.max(4, 40 * k), INKS.ink, 0.3)
	line(Valley.road, math.max(3, 40 * k - px(3)), INKS.road)
	for _, rail in Valley.rails do
		line(rail, math.max(1, px(2)), INKS.ink, 0.1)
		for i = 1, #rail - 3, 2 do
			local dx, dz = rail[i + 2] - rail[i], rail[i + 3] - rail[i + 1]
			local long = math.sqrt(dx * dx + dz * dz)
			for step = TIE / 2, long, TIE * 1.6 do
				local x, y = at(rail[i] + dx * step / long, rail[i + 1] + dz * step / long)
				local tall, thin = px(9), math.max(1, px(2))
				add({
					x = x - thin / 2,
					y = y - tall / 2,
					w = thin,
					h = tall,
					turn = math.deg(math.atan2(dz, dx)),
					fill = INKS.ink,
					fade = 0.2,
				})
			end
		end
	end
	for i = 3, 1, -1 do
		local heap, share = Valley.heap, i / 3
		local size = heap[4] * 2 * share * k
		local x, y = at(heap[1], heap[2])
		add({
			x = x - size / 2,
			y = y - size / 2,
			w = size,
			h = size,
			round = size / 2,
			fill = HEAP,
			fade = 0.5,
			line = if i == 3 then INKS.ink else nil,
		})
	end
	for _, house in Valley.houses do
		box(house[1], house[2], house[3] * HOUSES, house[4] * HOUSES, {
			turn = house[5],
			fill = INKS.house,
			line = INKS.ink,
		})
	end
	-- Where it was folded, and the edge of what is drawn.
	for i = 1, 3 do
		local x = left + w * i // 4
		add({ x = x, y = top, w = px(2), h = h, fill = INKS.fold, fade = 0.5 })
		add({ x = x + px(2), y = top, w = px(16), h = h, fill = INKS.fold, fade = 0.8, fades = "right" })
	end
	local middle = top + h // 2
	add({ x = left, y = middle, w = w, h = px(2), fill = INKS.fold, fade = 0.5 })
	add({ x = left, y = middle + px(2), w = w, h = px(16), fill = INKS.fold, fade = 0.8, fades = "down" })
	add({ x = left + margin, y = top + margin, w = w - margin * 2, h = h - margin * 2, line = INKS.ink })
	local small = px(34)
	add({
		x = left + margin + px(18),
		y = top + margin + px(12),
		w = px(360),
		h = small,
		text = Grounds.TOWN,
		look = true,
		flat = true,
		size = 30 * s,
		bold = true,
		colour = INKS.ink,
		align = "left",
	})
	local made: Paper = { sheet = sheet, key = key, k = k, x = left + margin, y = top + margin, w = w, h = h }
	last = made
	return made
end

function ValleySheet.build(input: Input): Sheet.Sheet
	local drawn = paper(input)
	local sheet = table.clone(drawn.sheet)
	local s = input.s
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	for _, ground in Grounds.list do
		local open, picked = ground.open == true, ground.id == input.picked
		local x = drawn.x + (ground.x - Valley.from.x) * drawn.k
		local y = drawn.y + (ground.z - Valley.from.z) * drawn.k
		local letters = if open then 28 else Look.small
		local dot = px(if open then 24 else 12)
		local w, h = Look.width(ground.name, letters, s) + px(26), px(letters + 12)
		local gap = dot / 2 + px(6)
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
		tx = math.clamp(tx, drawn.x + px(4), drawn.x + drawn.w - px(MARGIN * 2 + 4) - w)
		local colour = if open then INKS.pencil else INKS.ink
		add({
			x = x - dot / 2,
			y = y - dot / 2,
			w = dot,
			h = dot,
			round = dot / 2,
			fill = if open or picked then colour else INKS.paper,
			line = colour,
		})
		if open then
			local ring = dot + px(12)
			add({ x = x - ring / 2, y = y - ring / 2, w = ring, h = ring, round = ring / 2, line = colour })
		end
		add({
			x = math.floor(tx),
			y = math.floor(ty),
			w = w,
			h = h,
			fill = if picked then colour else INKS.paper,
			fade = if picked then 0 else 0.25,
			line = if open then colour else nil,
			over = if picked then nil else INKS.road,
			text = ground.name,
			look = true,
			flat = true,
			size = letters * s,
			bold = open or picked,
			colour = if picked then INKS.paper else colour,
			align = "middle",
			action = { name = input.action, arg = ground.id },
		})
	end
	return sheet
end

return ValleySheet
