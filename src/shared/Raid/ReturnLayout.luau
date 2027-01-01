--!strict
-- After a lost connection: your soldier still stands in the raid. Go back, or
-- give them up. Raid/ArriveLayout has the pieces, so it looks like the way in.
local ArriveLayout = require("./ArriveLayout")
local Look = require("../Menu/Look")
local Sheet = require("../Menu/Sheet")

export type Now = {
	width: number,
	height: number,
	scale: number,
	left: number, -- seconds until the raid is over
	sure: boolean, -- "Give up" was pressed once
	going: boolean, -- on the way back
	place: string, -- where the raid is
}

local ReturnLayout = {}

local WIDE, HIGH = 620, 76
local ROOM = 0.36 -- of the screen's width, for the words

function ReturnLayout.solve(now: Now): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local s = now.scale
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	ArriveLayout.shade(sheet, now.width, now.height)
	local x = px(ArriveLayout.EDGE)
	local w = math.min(px(1100), now.width - x * 2)
	local y = math.floor(now.height * 0.28)
	y = ArriveLayout.title(
		sheet,
		x,
		y,
		w,
		s,
		now.place,
		"You lost the connection. Your soldier is still out there."
	)
	y += px(26)
	for _, line in
		{
			"They stand where you left them, and anyone can find them.",
			"Go back before the raid is over, or everything on them is lost.",
		}
	do
		-- No further than to the soldier, who stands right of it.
		for _, part in Look.wrap(line, math.min(w, now.width * ROOM), 32 * s, 3) do
			y = Look.words(sheet, x, y, w, s, part, { size = 32, colour = Look.text })
		end
		y += px(8)
	end
	y += px(34)
	Look.words(sheet, x, y, w, s, Sheet.clock(math.max(0, math.ceil(now.left))), { size = 62, bold = true })
	Look.words(sheet, x, y + px(68), w, s, "until the raid is over", { colour = Look.dim })
	y += px(138)
	local wide = math.min(px(WIDE), w)
	Look.button(sheet, x, y, wide, px(HIGH), s, {
		text = if now.going then "On the way" else "Go back in",
		size = 40,
		main = true,
		middle = true,
		action = if now.going then nil else { name = "return", arg = true },
	})
	if not now.going then
		Look.button(sheet, x, y + px(HIGH + 14), wide, px(60), s, {
			text = if now.sure then "Press again: everything on them is lost" else "Give them up",
			size = 28,
			middle = true,
			quiet = not now.sure,
			action = { name = "return", arg = false },
		})
	end
	return sheet
end

return ReturnLayout
