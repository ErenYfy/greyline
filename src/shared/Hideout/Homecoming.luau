--!strict
-- What shows by the main door how the last raid went: a board on two boxes. After a
-- good one the best finds lie on it and the backpack stands beside it, after a bad one
-- only a candle burns there. All of it is for show: the things are pictures of what
-- was brought (Progress/Record), nobody can take them.
local Draw = require("./Draw")
local Haul = require("../Raid/Haul")
local Record = require("../Progress/Record")
local Sizes = require("../View/Sizes")

export type Lies = {
	id: string,
	look: string?,
	at: CFrame,
	along: boolean?, -- its longer side along X
	upright: boolean?,
}
export type Shown = { look: string, part: Draw.Part, items: { Lies } }

local Homecoming = {}

Homecoming.MOST = 6 -- things

local X, Z, LONG, DEEP = -32.6, -6.3, 7, 2.4 -- the board
local BOX, TOP = 0.8, 2.26 -- how big the boxes are, and where they end
local THICK = 0.16
local LAMP = 0.8 -- what the lantern takes at the left end
local GAP = 0.12 -- between two things
local BACK, FRONT = 1.35, 0.85 -- how deep the two rows are
local BAG = { x = -37.9, z = -6.6, turn = 14 } -- its straps to the wall

-- What of a haul is worth keeping in mind: the best that have a model and fit.
function Homecoming.keep(haul: { Haul.Find }): { Record.Thing }?
	local things: { Record.Thing } = {}
	for _, find in haul do
		local size = (Sizes :: { [string]: { number } })[find.id]
		if
			size
			and size[1] <= LONG - LAMP - GAP
			and size[3] <= BACK + FRONT
			and #things < Homecoming.MOST
		then
			table.insert(things, { id = find.id, look = find.look })
		end
	end
	return if #things > 0 then things else nil
end

-- Which rows a thing may lie in, the better one first: two where it needs both.
local function rowsOf(size: { number }): { { number } }
	local long, wide = size[1], size[3]
	if wide > BACK then
		return { { 1, 2 } }
	elseif wide > FRONT then
		return { { 1 } }
	end
	return if long > 2 then { { 1 }, { 2 } } else { { 2 }, { 1 } }
end

-- Two rows, the long things behind and what needs both of them at the end. What finds no
-- room any more isn't shown.
local function lay(things: { Record.Thing }): { Lies }
	local list: { Lies } = {}
	local left, back = X - LONG / 2 + LAMP, Z - DEEP / 2 + 0.1
	local room = LONG - LAMP - 0.1
	local used = { 0, 0 }
	local function put(thing: Record.Thing, size: { number })
		for _, row in rowsOf(size) do
			local start = 0
			for _, i in row do
				start = math.max(start, used[i])
			end
			if start + size[1] > room then
				continue
			end
			for _, i in row do
				used[i] = start + size[1] + GAP
			end
			local deep = if #row == 2
				then (BACK + FRONT) / 2
				elseif row[1] == 1 then BACK / 2
				else BACK + FRONT / 2
			table.insert(list, {
				id = thing.id,
				look = thing.look,
				at = CFrame.new(left + start + size[1] / 2, TOP + THICK, back + deep),
				along = true,
			})
			return
		end
	end
	for _, both in { false, true } do
		for _, thing in things do
			local size = (Sizes :: { [string]: { number } })[thing.id]
			if size and (size[3] > BACK) == both then
				put(thing, size)
			end
		end
	end
	return list
end

-- `last` is their newest raid, `bag` the backpack they wear.
function Homecoming.of(last: Record.Raid?, bag: string?): Shown
	local part = Draw.part()
	local main, fire = part.main, part.fire
	for _, side in { -1, 1 } do
		main:prop("wood_crate", X + side * 2, 0, Z, side * 5, BOX)
	end
	main:box(
		"planks",
		{ 128, 102, 74 },
		{ X - LONG / 2, TOP, Z - DEEP / 2 },
		{ X + LONG / 2, TOP + THICK, Z + DEEP / 2 }
	)
	local items: { Lies } = {}
	local lamp = X - LONG / 2 + 0.45
	if last and last.outcome ~= "extracted" then
		fire:prop("candles", X + 0.3, TOP + THICK, Z, 20, 0.8)
		fire:light(X + 0.3, TOP + 1.5, Z, 13, 0.6, Draw.FIRE)
		return { look = "lost", part = part, items = items }
	end
	fire:prop("lantern", lamp, TOP + THICK, Z - 0.5, 40)
	fire:light(lamp + 0.2, TOP + 1.9, Z - 0.1, 16, 0.8, Draw.FIRE)
	local look = "home"
	if last then
		items = lay(last.things or {})
		if bag and (Sizes :: { [string]: { number } })[bag] then
			table.insert(items, {
				id = bag,
				at = CFrame.new(BAG.x, 0, BAG.z) * CFrame.Angles(0, math.rad(BAG.turn), 0),
				upright = true,
			})
		end
		for _, item in items do
			look ..= ` {item.id} {item.look or ""}`
		end
	end
	return { look = look, part = part, items = items }
end

return Homecoming
