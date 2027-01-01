--!strict
-- A map somebody drew by hand, as one picture in four parts (Map/Charts, `drawing`).
-- It can be looked at closer: the picture is then cut to the window it is seen
-- through. What is marked on it goes through the same Plot as on a printed map
-- (Menu/Paper). Pure, in pixels of the screen.
local Charts = require("../Map/Charts")
local Paper = require("./Paper")
local Sheet = require("./Sheet")

-- What is in the middle, and how close: 1 is the whole sheet.
export type View = { x: number, z: number, zoom: number }
type Room = { x: number, y: number, w: number, h: number, s: number }

local DrawnMap = {}

DrawnMap.NEAREST = 3
DrawnMap.PART = 1024 -- pixels of one of the four pictures, each way

-- The whole sheet, as the start.
function DrawnMap.whole(drawing: Charts.Drawing): View
	return { x = (drawing.from.x + drawing.to.x) / 2, z = (drawing.from.z + drawing.to.z) / 2, zoom = 1 }
end

type Window = { x: number, y: number, w: number, h: number, k: number, left: number, top: number }

-- Where it is seen, and where the sheet's own corner would be.
local function window(drawing: Charts.Drawing, view: View, room: Room): Window
	local wide, deep = drawing.to.x - drawing.from.x, drawing.to.z - drawing.from.z
	local k = math.min(room.w / wide, room.h / deep) * view.zoom
	local w, h = math.floor(math.min(room.w, wide * k)), math.floor(math.min(room.h, deep * k))
	local x, y = math.floor(room.x + (room.w - w) / 2), math.floor(room.y + (room.h - h) / 2)
	local left = math.clamp(x + w / 2 - (view.x - drawing.from.x) * k, x + w - wide * k, x)
	local top = math.clamp(y + h / 2 - (view.z - drawing.from.z) * k, y + h - deep * k, y)
	return { x = x, y = y, w = w, h = h, k = k, left = left, top = top }
end

-- Closer or further (`by` above or below 1), and what is under this point stays there.
function DrawnMap.closer(
	drawing: Charts.Drawing,
	view: View,
	room: Room,
	by: number,
	x: number,
	y: number
): View
	local old = window(drawing, view, room)
	local zoom = math.clamp(view.zoom * by, 1, DrawnMap.NEAREST)
	local on = { x = (x - old.left) / old.k + drawing.from.x, z = (y - old.top) / old.k + drawing.from.z }
	local new = window(drawing, { x = view.x, z = view.z, zoom = zoom }, room)
	local middle = { x = new.x + new.w / 2, y = new.y + new.h / 2 }
	return DrawnMap.moved(
		drawing,
		{ x = on.x + (middle.x - x) / new.k, z = on.z + (middle.y - y) / new.k, zoom = zoom },
		room,
		0,
		0
	)
end

-- Pushed by so many pixels, never past its edge.
function DrawnMap.moved(drawing: Charts.Drawing, view: View, room: Room, x: number, y: number): View
	local seen = window(drawing, { x = view.x, z = view.z, zoom = view.zoom }, room)
	local halfW, halfH = seen.w / 2 / seen.k, seen.h / 2 / seen.k
	return {
		x = math.clamp(
			view.x + x / seen.k,
			drawing.from.x + halfW,
			math.max(drawing.from.x + halfW, drawing.to.x - halfW)
		),
		z = math.clamp(
			view.z + y / seen.k,
			drawing.from.z + halfH,
			math.max(drawing.from.z + halfH, drawing.to.z - halfH)
		),
		zoom = view.zoom,
	}
end

function DrawnMap.plot(drawing: Charts.Drawing, view: View, room: Room, dim: number): Paper.Plot
	local seen = window(drawing, view, room)
	local sheet: Sheet.Sheet = {}
	local right, bottom = seen.x + seen.w, seen.y + seen.h
	local partW = (drawing.to.x - drawing.from.x) * seen.k / 2
	local partH = (drawing.to.z - drawing.from.z) * seen.k / 2
	for i = 0, 3 do
		local px, py = seen.left + i % 2 * partW, seen.top + i // 2 * partH
		-- In whole pixels, or a line shows where two parts meet.
		local x0, y0 = math.floor(math.max(px, seen.x) + 0.5), math.floor(math.max(py, seen.y) + 0.5)
		local x1, y1 =
			math.floor(math.min(px + partW, right) + 0.5), math.floor(math.min(py + partH, bottom) + 0.5)
		if x1 > x0 and y1 > y0 then
			table.insert(
				sheet,
				{
					x = x0,
					y = y0,
					w = x1 - x0,
					h = y1 - y0,
					picture = `{drawing.picture}_{i + 1}`,
					piece = {
						x = (x0 - px) / partW,
						y = (y0 - py) / partH,
						w = (x1 - x0) / partW,
						h = (y1 - y0) / partH,
					},
				} :: Sheet.Element
			)
		end
	end
	if dim < 1 then -- white paper would blind at night
		table.insert(
			sheet,
			{ x = seen.x, y = seen.y, w = seen.w, h = seen.h, fill = { 0, 0, 0 }, fade = dim } :: Sheet.Element
		)
	end
	table.insert(sheet, { x = seen.x, y = seen.y, w = seen.w, h = seen.h, line = Paper.ink } :: Sheet.Element)
	local plot: any = {
		sheet = sheet,
		s = room.s,
		k = seen.k,
		x = seen.x,
		y = seen.y,
		w = seen.w,
		h = seen.h,
		left = seen.x,
		top = seen.y,
		right = right,
		bottom = bottom,
		px = function(value: number): number
			return math.floor(value * room.s + 0.5)
		end,
		at = function(x: number, z: number): (number, number)
			return seen.left + (x - drawing.from.x) * seen.k, seen.top + (z - drawing.from.z) * seen.k
		end,
	}
	return plot
end

-- The other way round: what place is there.
function DrawnMap.place(
	drawing: Charts.Drawing,
	view: View,
	room: Room,
	x: number,
	y: number
): (number?, number, number)
	local seen = window(drawing, view, room)
	if x < seen.x or y < seen.y or x > seen.x + seen.w or y > seen.y + seen.h then
		return nil, 0, 0
	end
	return (x - seen.left) / seen.k + drawing.from.x,
		(y - seen.top) / seen.k + drawing.from.z,
		20 * room.s / seen.k
end

return DrawnMap
