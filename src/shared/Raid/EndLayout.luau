--!strict
-- The moment a raid ends, before its pages (Raid/ResultLayout): dead, who did it
-- and how, small beside the picture of where you lie; missing, that nobody came;
-- out, the world going dark. client/Ending shows the rest behind the words.
local Look = require("../Menu/Look")
local ResultLayout = require("./ResultLayout")
local Ride = require("../View/Ride")
local Sheet = require("../Menu/Sheet")
local Zones = require("../Health/Zones")

export type Result = ResultLayout.Result
export type Death = ResultLayout.Death
export type Growth = ResultLayout.Growth

export type View = {
	width: number,
	height: number,
	now: number,
	result: Result?,
	since: number?, -- seconds since the result; without it everything is there
	ride: boolean?, -- the bus is seen leaving first (View/Ride)
	death: Death?,
	open: number?, -- how much of the picture behind the words is there, 0 to 1
	mark: { x: number, y: number, text: string, shown: number? }?, -- where the shot came from
	name: string?, -- what your soldier is called
	page: number?, -- which one is open, 0 for the moment before them, and for how many seconds
	turned: number?,
	gained: number,
	grown: Growth?,
	xp: number,
}

local EndLayout = {}

EndLayout.LOST = 1.5 -- seconds until it's dark when time ran out
EndLayout.LEAVE = 3.4 -- after getting out the world is still there, going dark
EndLayout.LEAST = 2.2 -- whoever dies is still pressing keys, that must not skip it
local TITLE = 0.6 -- the title comes up

local EDGE, WIDE = 84, 560
local NAMES, ROW = 130, 42 -- of who did it and how
local KEYS = 74 -- from the bottom

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function smooth(share: number): number
	share = math.clamp(share, 0, 1)
	return share * share * (3 - 2 * share)
end

-- Seconds from the result until you're home.
function EndLayout.leave(ride: boolean?): number
	return if ride then Ride.LEAVE else EndLayout.LEAVE
end

-- The page it begins with.
function EndLayout.first(result: Result): number
	return if result.outcome == "extracted" then 1 else 0
end

-- A thin line up from the place, with who was there on top of it. Not where the
-- words are: they say it too.
local function pointer(sheet: Sheet.Sheet, view: View, s: number, open: number)
	local mark = view.mark
	local words = px(EDGE + WIDE + 24, s)
	if mark == nil or open <= 0 or mark.x < words then
		return
	end
	open *= mark.shown or 1
	local w, high = math.ceil(Look.width(mark.text, Look.head, s)) + px(24, s), px(46, s)
	local x = math.clamp(mark.x, words + w / 2, math.max(words + w / 2, view.width - w / 2))
	local y = math.clamp(mark.y - px(120, s), 0, view.height - px(80, s))
	Look.shade(
		sheet,
		x,
		y - px(4, s),
		Look.width(mark.text, Look.head, s) + px(150, s),
		high,
		"middle",
		1 - open
	)
	Look.words(sheet, x - w / 2, y, w, s, mark.text, {
		size = Look.head,
		bold = true,
		align = "middle",
		fade = 1 - open,
	})
	local under = y + high
	if mark.y - px(10, s) > under and mark.y <= view.height then
		Sheet.box(sheet, mark.x - 1, under, 2, mark.y - px(10, s) - under, Look.text, 1 - 0.7 * open)
	end
end

-- One big word at the bottom left with a few quiet lines under it. `dark` covers
-- all of the screen, `shown` is how much of the words is there.
local function scene(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	word: string,
	reason: string,
	rows: { { string } },
	dark: number,
	shown: number
)
	if dark > 0 then
		Sheet.box(sheet, 0, 0, view.width, view.height, Look.back, 1 - dark)
	end
	if shown <= 0 then
		return
	end
	local fade = 1 - shown
	table.insert(
		sheet,
		{
			x = 0,
			y = 0,
			w = math.floor(view.width * 0.56),
			h = view.height,
			fill = Look.back,
			fade = 1 - 0.92 * shown,
			fades = "right",
		} :: Sheet.Element
	)
	local x, w, line = px(EDGE, s), px(WIDE, s), px(ROW, s)
	local tall = px(84 * 1.2, s) + px(Look.head * 1.2 + 30, s) + #rows * line
	local y = view.height - px(KEYS + 56, s) - tall
	y = Look.words(sheet, x, y, w, s, word, { size = 84, bold = true, fade = fade })
	y = Look.words(sheet, x, y, w, s, reason, { size = Look.head, fade = fade }) + px(22, s)
	for _, row in rows do
		local names = px(NAMES, s)
		Look.words(sheet, x, y, names, s, row[1], { colour = Look.dim, fade = fade })
		Look.words(sheet, x + names, y, w - names, s, row[2], { bold = true, fade = fade })
		y += line
	end
end

local function died(sheet: Sheet.Sheet, view: View, s: number, death: Death)
	-- It goes black, and then you see where you lie.
	local open = view.open or 0
	local dark = if death.shown < 1 then death.shown else 0.95 * (1 - open)
	pointer(sheet, view, s, open)
	local tale, rows = death.tale, {} :: { { string } }
	if tale then
		rows = {
			{ "Killed by", tale.name },
			{ "With", tale.weapon or "Bare hands" },
			{ "From", ResultLayout.metres(tale.metres) },
		}
		local hit = if death.zone then Zones.name[death.zone] else nil
		if hit and not string.find(death.reason, string.lower(hit), 1, true) then
			table.insert(rows, { "Hit", hit })
		end
	end
	scene(sheet, view, s, "YOU DIED", death.reason, rows, dark, death.shown)
end

local function missing(sheet: Sheet.Sheet, view: View, s: number)
	local since = view.since or math.huge
	local dark = if since < EndLayout.LOST then smooth(since / EndLayout.LOST) else 1 - (view.open or 0)
	local shown = smooth((since - EndLayout.LOST * 0.6) / 0.5)
	local result = view.result :: Result
	local title = ResultLayout.missing(result)
	local why = if not result.gaveUp
		then "You didn't get out in time"
		elseif result.practice then "Nothing is lost"
		else "You gave up"
	scene(sheet, view, s, title, why, {}, dark, shown)
end

-- What to press: on to the pages, and the squad beside it.
local function foot(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local y = view.height - px(KEYS, s)
	local keys = { { "[F]  Next", "next" } }
	if result.mates > 0 then
		table.insert(keys, { "[R]  Watch your squad", "watch" })
	end
	local x = px(EDGE, s)
	for _, key in keys do
		local w = Look.promptWidth(key[1], s)
		Look.prompt(sheet, x + w / 2, y, s, key[1], nil, true, { name = key[2] })
		x += w + px(56, s)
	end
	local left = ResultLayout.left(result.backAt - view.now)
	if left then
		Look.words(sheet, x, y + px(5, s), px(300, s), s, left, { size = Look.small, colour = Look.dim })
	end
end

-- Whether the keys do something yet.
function EndLayout.ready(result: Result, since: number, ride: boolean?): boolean
	return since >= if result.outcome == "extracted" then EndLayout.leave(ride) + TITLE else EndLayout.LEAST
end

function EndLayout.draw(sheet: Sheet.Sheet, view: View, s: number)
	local result, since = view.result, view.since or math.huge
	if result and (view.page or EndLayout.first(result)) > 0 then
		local shown = 1
		if result.outcome == "extracted" then
			local leave = EndLayout.leave(view.ride)
			if since < leave then
				local dark = if view.ride then Ride.dark(since) else smooth(since / leave)
				if dark > 0 then
					Sheet.box(sheet, 0, 0, view.width, view.height, Look.back, 1 - dark)
				end
				return
			end
			shown = smooth((since - leave) / TITLE)
		end
		ResultLayout.draw(sheet, view, s, result, view.open or 0, shown)
		return
	end
	if result and result.outcome == "missing" then
		missing(sheet, view, s)
	else
		died(sheet, view, s, view.death or { reason = "", shown = 1 })
	end
	if result and EndLayout.ready(result, since) then
		foot(sheet, view, s, result)
	end
end

return EndLayout
