--!strict
-- What stands in the world itself about your own squad: who is who, and what they
-- call (Raid/Calls). As little as can be: everybody looks alike, so a small mark is
-- always over a friend, but the name only when you look at them or they are near.
-- While you aim only the marks are left. A hit shows on the mark, and where a friend fell
-- an empty one stays: there is their gear.
local Calls = require("./Calls")
local Look = require("../Menu/Look")
local Sheet = require("../Menu/Sheet")

-- `at` is over their head, seen from the camera. `hit` goes from 1 to 0 after a hit, `gone`
-- is what became of whoever isn't on their feet any more.
export type Mate = { name: string, at: Vector3, hit: number?, gone: ("died" | "lost")? }
export type View = {
	width: number,
	height: number,
	fov: number, -- degrees from top to bottom
	now: number,
	mates: { Mate },
	calls: { { call: Calls.Call, name: string?, at: Vector3 } }, -- no name when it's your own
	aim: number?, -- how far the gun is at the eye, 0 to 1
	dark: number?, -- how much of the light is left at night, 1 by day
}

local MateLayout = {}

local NEAR, FAR = 30, 60 -- studs: names this near are always there, and gone from there on
local TOUCH = 5 -- studs: you stand in them, or look through their eyes
local LOOK, BESIDE = 0.07, 0.13 -- shares of the height from the middle: looked at, and not any more
local MARK, CALL = 8, 13 -- pixels
local LAY = 11 -- the same for an empty one
local WORDS = 2.5 -- seconds what was called stands there while you aim
local LAST = 0.8 -- seconds a call takes to go

local function between(value: number, full: number, none: number): number
	return 1 - math.clamp((value - full) / (none - full), 0, 1)
end

-- A small square on its corner.
local function mark(sheet: Sheet.Sheet, x: number, y: number, size: number, colour: any, share: number)
	table.insert(
		sheet,
		{
			x = math.floor(x - size / 2),
			y = math.floor(y - size / 2),
			w = size,
			h = size,
			turn = 45,
			fill = colour,
			line = Look.back,
			fade = 1 - share,
		} :: any
	)
end

function MateLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = math.clamp(view.height / 1080, 0.62, 2)
	local aim = view.aim or 0
	local function px(value: number): number
		return math.max(1, math.floor(value * s + 0.5))
	end
	for _, mate in view.mates do
		local far = mate.at.Magnitude
		local x, y, seen = Calls.place(mate.at, view.fov, view.width, view.height)
		if not seen or far < TOUCH then
			continue
		end
		local off = math.sqrt((x - view.width / 2) ^ 2 + (y - view.height / 2) ^ 2) / view.height
		local name = math.max(between(far, NEAR, FAR), between(off, LOOK, BESIDE)) * (1 - aim)
		local hit, line = mate.hit or 0, mate.name
		if mate.gone then
			local colour = if mate.gone == "lost" then Look.amber else Look.text
			mark(sheet, x, y, px(LAY), Look.back, 0.6)
			sheet[#sheet].line = colour
			line = if mate.gone == "lost" then `{line}: no connection` else `{line} fell here`
		else
			-- Bigger too, for whoever can't tell red from green.
			mark(sheet, x, y, px(MARK + (CALL - MARK) * hit), if hit > 0 then Look.bad else Look.good, 0.9)
		end
		if far > FAR then
			line = `{line}, {Calls.far(far)} m`
		end
		if name > 0.02 then
			local wide = px(260)
			Look.words(sheet, math.floor(x - wide / 2), math.floor(y) - px(34), wide, s, line, {
				size = Look.small,
				colour = Look.text, -- green can't be read on a yellow wall
				align = "middle",
				bold = true,
				fade = 1 - name,
			})
		end
	end
	for _, each in view.calls do
		local call = each.call
		local x, y, seen = Calls.place(each.at, view.fov, view.width, view.height)
		local age = view.now - call.at
		local share = between(Calls.STAYS[call.kind] - age, LAST, 0)
		local colour = if call.kind == "enemy" or call.kind == "help" then Look.bad else Look.text
		mark(sheet, x, y, px(CALL), colour, share)
		local words = share
			* (if aim > 0 and seen then math.max(1 - aim, between(age, WORDS, WORDS + 0.5)) else 1)
		if words <= 0.02 then
			continue
		end
		local line, far = Calls.words(call, each.name), `{Calls.far(each.at.Magnitude)} m`
		-- In view they stand over the mark, so whoever it means isn't covered. At an edge
		-- of the screen beside it, on the side that has room.
		local wide = px(300)
		local align, from, top = "middle", x - wide / 2, y - px(72)
		if not seen then
			if x < view.width * 0.3 then
				align, from, top = "left", x + px(18), y - px(20)
			elseif x > view.width * 0.7 then
				align, from, top = "right", x - px(18) - wide, y - px(20)
			elseif y < view.height / 2 then
				top = y + px(12)
			end
		end
		from, top = math.floor(from), math.floor(top)
		local y2 = Look.words(sheet, from, top, wide, s, line, {
			size = Look.body,
			colour = colour,
			align = align,
			bold = true,
			fade = 1 - words,
		})
		Look.words(sheet, from, y2, wide, s, far, {
			size = Look.small,
			colour = Look.text,
			align = align,
			fade = 1 - words,
		})
	end
	Sheet.dim(sheet, view.dark or 1)
	return sheet
end

return MateLayout
