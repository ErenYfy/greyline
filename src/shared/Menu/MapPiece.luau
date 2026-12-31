--!strict
-- A piece torn out of the paper map (Menu/MapSheet) around one place, with a red
-- ring where to go. It fills its box to the edges and has no words about itself.
-- Pure, in pixels of the whole screen.
local Charts = require("../Map/Charts")
local Look = require("./Look")
local MapSheet = require("./MapSheet")
local Paper = require("./Paper")
local Sheet = require("./Sheet")

-- A place to go to, in the studs of the chart. With `wide` and `deep` anywhere in
-- a box that big around it.
export type Mark = { x: number, z: number, wide: number?, deep: number? }

export type Box = { x: number, y: number, w: number, h: number, s: number }

local MapPiece = {}

local ACROSS = 150 -- studs from top to bottom at least
local EDGE = 8 -- free paper around it
local AROUND = 30 -- studs of the map around a mark

type Window = { x0: number, z0: number, x1: number, z1: number }

local function inside(window: Window, x: number, z: number): boolean
	return x > window.x0 and x < window.x1 and z > window.z0 and z < window.z1
end

-- Only the marks that are on this map: another part of the town has its own.
function MapPiece.on(chart: Charts.Chart, marks: { Mark }): { Mark }
	local list = {}
	for _, mark in marks do
		if
			mark.x >= chart.from.x
			and mark.x <= chart.to.x
			and mark.z >= chart.from.z
			and mark.z <= chart.to.z
		then
			table.insert(list, mark)
		end
	end
	return list
end

-- What is seen: every mark if that isn't too much, and never past the map's end
-- while there is map enough.
local function window(chart: Charts.Chart, marks: { Mark }, aspect: number): Window
	local x0: number, z0: number = math.huge, math.huge
	local x1: number, z1: number = -math.huge, -math.huge
	for _, mark in marks do
		local rx: number = (mark.wide or 0) / 2 + AROUND
		local rz: number = (mark.deep or 0) / 2 + AROUND
		x0 = math.min(x0, mark.x - rx)
		x1 = math.max(x1, mark.x + rx)
		z0 = math.min(z0, mark.z - rz)
		z1 = math.max(z1, mark.z + rz)
	end
	local deep = math.max(ACROSS, z1 - z0, (x1 - x0) / aspect)
	local wide = deep * aspect
	local function slide(middle: number, long: number, from: number, to: number): number
		if to - from <= long then
			return (from + to) / 2
		end
		return math.clamp(middle, from + long / 2, to - long / 2)
	end
	local x = slide((x0 + x1) / 2, wide, chart.from.x, chart.to.x)
	local z = slide((z0 + z1) / 2, deep, chart.from.z, chart.to.z)
	return { x0 = x - wide / 2, z0 = z - deep / 2, x1 = x + wide / 2, z1 = z + deep / 2 }
end

-- The part of a line that is in the window, or nil (Liang and Barsky).
local function clip(seen: Window, ax: number, az: number, bx: number, bz: number): { number }?
	local first, last = 0, 1
	local dx, dz = bx - ax, bz - az
	for _, side in
		{
			{ -dx, ax - seen.x0 },
			{ dx, seen.x1 - ax },
			{ -dz, az - seen.z0 },
			{ dz, seen.z1 - az },
		}
	do
		local p, q = side[1], side[2]
		if p == 0 then
			if q < 0 then
				return nil
			end
		elseif p < 0 then
			first = math.max(first, q / p)
		else
			last = math.min(last, q / p)
		end
	end
	if first >= last then
		return nil
	end
	return { ax + dx * first, az + dz * first, ax + dx * last, az + dz * last }
end

local function lines(seen: Window, list: { { number } }, draw: (points: { number }) -> ())
	for _, points in list do
		for i = 1, #points - 3, 2 do
			local piece = clip(seen, points[i], points[i + 1], points[i + 2], points[i + 3])
			if piece then
				draw(piece)
			end
		end
	end
end

local function draw(chart: Charts.Chart, marks: { Mark }, box: Box): Sheet.Sheet
	local s = box.s
	local edge = math.floor(EDGE * s + 0.5)
	local seen = window(chart, marks, (box.w - edge * 2) / (box.h - edge * 2))
	local plot = Paper.new(box, { x = seen.x0, z = seen.z0 }, { x = seen.x1, z = seen.z1 }, EDGE, 0)
	local px, at, k = plot.px, plot.at, plot.k

	local function corners(r: Charts.Rect): (number, number, number, number, boolean)
		local ax, az = math.max(r[1], seen.x0, chart.from.x), math.max(r[2], seen.z0, chart.from.z)
		local bx, bz = math.min(r[3], seen.x1, chart.to.x), math.min(r[4], seen.z1, chart.to.z)
		local x0, y0 = at(ax, az)
		local x1, y1 = at(bx, bz)
		return math.floor(x0), math.floor(y0), math.floor(x1), math.floor(y1), ax < bx and az < bz
	end
	-- A round spot is only drawn where nothing of it is outside.
	local function round(x: number, z: number, r: number): number
		return math.min(r, x - seen.x0, seen.x1 - x, z - seen.z0, seen.z1 - z)
	end
	for _, wood in chart.woods do
		for i = 0, 5 do
			local turn = i * 2 * math.pi / 5 + wood[1]
			local far = if i == 0 then 0 else wood[3] * 0.62
			local x, z = wood[1] + math.cos(turn) * far, wood[2] + math.sin(turn) * far
			local r = round(x, z, wood[3] * (if i == 0 then 0.8 else 0.5 + (i * 7 + wood[3]) % 5 * 0.04))
			if r > 2 then
				local cx, cy = at(x, z)
				plot.box(cx - r * k, cy - r * k, cx + r * k, cy + r * k, { fill = Paper.wood, round = r * k })
			end
		end
	end
	for _, green in chart.green do
		local x0, y0, x1, y1, there = corners(green)
		if there then
			plot.box(x0, y0, x1, y1, { fill = Paper.garden, line = Paper.faint })
		end
	end
	for _, wood in chart.woods do
		for i = 1, 3 do
			local turn = i * 2.2 + wood[2]
			local x, z = wood[1] + math.cos(turn) * wood[3] * 0.55, wood[2] + math.sin(turn) * wood[3] * 0.55
			if round(x, z, 5) == 5 then
				local cx, cy = at(x, z)
				plot.word(cx, cy, "^", { size = 28, colour = Paper.leaf, bold = true })
			end
		end
	end
	lines(seen, chart.paths, function(points)
		plot.line(points, px(11), Paper.track)
	end)
	lines(seen, chart.paths, function(points)
		plot.line(points, px(11) - 2, Paper.road)
	end)
	for _, road in chart.roads do
		local x0, y0, x1, y1, there = corners(road)
		if there then
			plot.add({ x = x0, y = y0, w = x1 - x0, h = y1 - y0, fill = Paper.road })
			local thick = math.max(2, px(3))
			if road[3] - road[1] > road[4] - road[2] then
				plot.add({ x = x0, y = y0, w = x1 - x0, h = thick, fill = Paper.ink })
				plot.add({ x = x0, y = y1 - thick, w = x1 - x0, h = thick, fill = Paper.ink })
			else
				plot.add({ x = x0, y = y0, w = thick, h = y1 - y0, fill = Paper.ink })
				plot.add({ x = x1 - thick, y = y0, w = thick, h = y1 - y0, fill = Paper.ink })
			end
		end
	end
	for _, away in chart.outside or {} do -- nobody gets there
		local x0, y0, x1, y1, there = corners(away)
		if there then
			plot.add({ x = x0, y = y0, w = x1 - x0, h = y1 - y0, fill = MapSheet.OUTSIDE, fade = 0.45 })
		end
	end
	lines(seen, chart.fences, function(points)
		MapSheet.fence(plot, points)
	end)
	local taken: { { number } } = {} -- where there are names: the middle, and half as wide and high
	for _, one in chart.houses do
		local x0, y0, x1, y1, there = corners(one.at)
		if there then
			MapSheet.house(plot, x0, y0, x1, y1, one.open)
			if one.name then
				-- In the back, so that a ring in the house doesn't hide it.
				local names, size = Look.name(one.name, x1 - x0 - px(8), 23 * s)
				local tall = math.floor(#names * size * 1.08) + px(6)
				local half = 0
				for _, text in names do
					half = math.max(half, Look.width(text, size / s, s) / 2 + px(5))
				end
				local middle = (x0 + x1) / 2
				local fits = middle - half > plot.left and middle + half < plot.right and tall < y1 - y0
				if size >= 15 * s and fits then
					if not one.open then
						local ground = MapSheet.LIT
						plot.add({ x = x0 + 1, y = y0 + px(4), w = x1 - x0 - 2, h = tall, fill = ground })
					end
					for i, text in names do
						local y = y0 + px(7) + (i - 0.5) * size * 1.08
						table.insert(
							taken,
							{ (x0 + x1) / 2, y, Look.width(text, size / s, s) / 2, size * 0.55 }
						)
						plot.word((x0 + x1) / 2, y, text, { size = size / s, bold = true })
					end
				end
			end
		end
	end
	-- The names nearest to where one has to go come first; what has no room is left out.
	local order = table.clone(chart.words)
	local function far(words: { x: number, z: number, small: boolean? }): number
		local least = math.huge
		for _, mark in marks do
			least = math.min(least, math.abs(words.x - mark.x) + math.abs(words.z - mark.z))
		end
		return least + if words.small then 40 else 0
	end
	table.sort(order, function(a, b)
		return far(a) < far(b)
	end)
	local close = math.clamp(k / (1.3 * s), 0.8, 1)
	for _, words in order do
		if not inside(seen, words.x, words.z) then
			continue
		end
		local x, y = at(words.x, words.z)
		local letters = (if words.small then 21 else 25) * close
		local w, h = Look.width(words.text, letters, s) * 0.86 + px(8), math.floor(letters * s * 1.14)
		local halfW, halfH = (if words.turn then h else w) / 2, (if words.turn then w else h) / 2
		-- Whole or not at all.
		local whole = x - halfW > plot.left
			and x + halfW < plot.right
			and y - halfH > plot.top
			and y + halfH < plot.bottom
		for _, other in taken do
			local clear = math.abs(other[1] - x) >= other[3] + halfW
				or math.abs(other[2] - y) >= other[4] + halfH - 1
			whole = whole and (clear or words.bare == true)
		end
		if whole then
			table.insert(taken, { x, y, halfW, halfH })
			if not words.turn and not words.bare then -- so no fence runs through it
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
	end
	plot.add({
		x = plot.left,
		y = plot.top,
		w = plot.right - plot.left,
		h = plot.bottom - plot.top,
		line = Paper.ink,
	})
	-- A crease, and the light on both sides of it.
	local fold, wide = plot.x + math.floor(plot.w * 0.37), px(26)
	plot.add({ x = fold, y = plot.y, w = 1, h = plot.h, fill = Paper.fold, fade = 0.55 })
	plot.add({
		x = fold + 1,
		y = plot.y,
		w = wide,
		h = plot.h,
		fill = Paper.fold,
		fade = 0.84,
		fades = "right",
	})

	for _, mark in marks do
		local x, y = at(mark.x, mark.z)
		if mark.wide and mark.deep then
			local w, h = mark.wide / 2 * k, mark.deep / 2 * k
			local x0, y0 = math.max(plot.left, x - w), math.max(plot.top, y - h)
			plot.add({
				x = math.floor(x0),
				y = math.floor(y0),
				w = math.floor(math.min(plot.right, x + w) - x0),
				h = math.floor(math.min(plot.bottom, y + h) - y0),
				round = px(12),
				fill = Paper.pencil,
				fade = 0.84,
				line = Paper.pencil,
			})
		else
			MapSheet.ring(plot, x, y, px(46), Paper.pencil)
			MapSheet.ring(plot, x, y, px(40), Paper.pencil)
			local arm = px(8)
			plot.bar(x - arm, y - arm, x + arm, y + arm, math.max(3, px(4)), Paper.pencil)
			plot.bar(x - arm, y + arm, x + arm, y - arm, math.max(3, px(4)), Paper.pencil)
		end
	end
	return plot.sheet
end

-- The same piece is wanted every frame while a page is open.
local last: { key: string, chart: Charts.Chart, sheet: Sheet.Sheet }? = nil

function MapPiece.build(chart: Charts.Chart, marks: { Mark }, box: Box): Sheet.Sheet
	local key = `{box.x} {box.y} {box.w} {box.h} {box.s}`
	for _, mark in marks do
		key ..= ` {mark.x} {mark.z} {mark.wide or 0} {mark.deep or 0}`
	end
	if last and last.key == key and last.chart == chart then
		return last.sheet
	end
	local sheet = draw(chart, marks, box)
	last = { key = key, chart = chart, sheet = sheet }
	return sheet
end

return MapPiece
