--!strict
-- How a raid ended, in words on the left; client/Ending shows the rest behind
-- them. After dying: who did it, with what, from where, and where the two of you
-- were hit. After getting out: what you found and what it's worth, one by one.
local Haul = require("./Haul")
local Items = require("../Items")
local Levels = require("../Progress/Levels")
local Look = require("../Menu/Look")
local Ride = require("../View/Ride")
local Sheet = require("../Menu/Sheet")
local Standing = require("./Standing")
local StatusLayout = require("./StatusLayout")
local Story = require("./Story")
local Style = require("../Menu/Style")
local Zones = require("../Health/Zones")

export type Result = {
	outcome: "extracted" | "died" | "missing",
	exit: string?,
	time: number,
	players: number,
	enemies: number,
	found: number,
	haul: { Haul.Find },
	backAt: number,
	mates: number, -- of the squad, still in the raid
	standing: number?, -- after a drifter run
}

export type Death = {
	reason: string,
	shown: number, -- 0 to 1
	tale: Story.Tale?,
}

export type View = {
	width: number,
	height: number,
	keys: ((text: string) -> string)?,
	now: number,
	result: Result?,
	since: number?, -- seconds since the result; without it everything is there
	ride: boolean?, -- the bus is seen leaving first (View/Ride)
	death: Death?,
	open: number?, -- how much of the picture behind the words is there, 0 to 1
	mark: { x: number, y: number, text: string }?, -- where the shot came from
	gained: number,
	xp: number,
}

local EndLayout = {}

-- Seconds after getting out.
EndLayout.LOST = 1.5 -- seconds until it's dark when time ran out
EndLayout.LEAVE = 3.4 -- the world is still there, going dark
local TITLE = 0.6 -- the title comes up
local FIRST, EACH, LAND = 1.1, 0.24, 0.3 -- the first find, the next ones, and how long one takes
EndLayout.MOST = 14 -- finds that are laid out

local EDGE, TOP, WIDE = 84, 74, 660 -- as in the main menu
local LINES = 8 -- of the finds
local FIGURE = 38 -- one arm's width

local TITLES: { [string]: string } =
	{ extracted = "YOU GOT OUT", missing = "MISSING IN ACTION", died = "YOU DIED" }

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

-- How many finds lie there already, and how far the last of them is. The least
-- valuable comes first, so it gets better and better.
function EndLayout.laid(since: number?, finds: number, ride: boolean?): (number, number)
	local most = math.min(finds, EndLayout.MOST)
	if since == nil then
		return most, 1
	end
	local passed = (since - EndLayout.leave(ride) - FIRST) / EACH
	local laid = math.clamp(math.floor(passed) + 1, 0, most)
	return laid, if laid == 0 then 0 else math.clamp((passed - (laid - 1)) * EACH / LAND, 0, 1)
end

type Column = { x: number, w: number, y: number }

-- The dark behind the words and the title. `dark` covers all of the screen.
local function title(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	outcome: string,
	reason: string,
	dark: number,
	shown: number
): Column
	local width, height = view.width, view.height
	if dark > 0 then
		Sheet.box(sheet, 0, 0, width, height, Look.back, 1 - dark)
	end
	local column = { x = px(EDGE, s), w = px(WIDE, s), y = px(TOP, s) }
	if shown <= 0 then
		return column
	end
	for _, wide in { 0.64, 0.5 } do
		table.insert(
			sheet,
			{
				x = 0,
				y = 0,
				w = math.floor(width * wide),
				h = height,
				fill = Look.back,
				fade = 1 - 0.86 * shown,
				fades = "right",
			} :: Sheet.Element
		)
	end
	local fade = 1 - shown
	local y = Look.words(sheet, column.x, column.y, column.w, s, TITLES[outcome], {
		size = 84,
		bold = true,
		fade = fade,
	})
	local how: Look.Words = { size = Look.head, colour = Look.text, fade = fade }
	column.y = Look.words(sheet, column.x, y, column.w, s, reason, how)
	return column
end

local function rows(sheet: Sheet.Sheet, at: Column, s: number, list: { { string } })
	local line = px(50, s)
	for _, row in list do
		Sheet.box(sheet, at.x, at.y, at.w, 1, Look.line, 0.4)
		local y = at.y + math.floor((line - Look.head * s * 1.2) / 2)
		Look.words(sheet, at.x, y, at.w, s, row[1], { size = Look.head, colour = Look.dim })
		Look.words(sheet, at.x, y, at.w, s, row[2], { size = Look.head, bold = true, align = "right" })
		at.y += line
	end
end

local function level(sheet: Sheet.Sheet, at: Column, s: number, xp: number)
	local now = Levels.of(xp)
	local most = now.needed == 0
	local value = if most then "Highest" else `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
	local share = if most then 1 else now.into / now.needed
	at.y = Look.meter(sheet, at.x, at.y, at.w, s, `Level {now.level}`, value, share, Look.bone)
end

local function numbers(view: View, result: Result): { { string } }
	local list: { { string } } = {
		{ "Time", Sheet.clock(math.floor(result.time)) },
		{ "Players killed", tostring(result.players) },
		{ "Enemies killed", tostring(result.enemies) },
	}
	if result.standing then
		local words = `{Standing.word(result.standing)} ({Standing.show(result.standing)})`
		table.insert(list, { "The drifters", words })
	else
		table.insert(list, { "Experience", `+{Sheet.number(view.gained)}` })
	end
	return list
end

-- Beside each other, and how far to the next level under them.
local function strip(sheet: Sheet.Sheet, view: View, at: Column, s: number, result: Result)
	local list = numbers(view, result)
	local wide = math.floor(at.w / #list)
	for i, row in list do
		local x = at.x + (i - 1) * wide
		Look.words(sheet, x, at.y, wide, s, row[1], { size = Look.small, colour = Look.dim })
		Look.words(sheet, x, at.y + px(26, s), wide, s, row[2], { size = 34, bold = true })
	end
	at.y += px(76, s)
	if result.standing == nil then
		level(sheet, at, s, view.xp)
	end
end

-- A body from the front with the hits on it.
local function figure(sheet: Sheet.Sheet, x: number, y: number, s: number, hits: Story.Hits)
	local unit = FIGURE * s
	for _, zone in Zones.list do
		local at, count = StatusLayout.BLOCKS[zone], hits[zone] or 0
		table.insert(
			sheet,
			{
				x = math.floor(x + at[1] * unit),
				y = math.floor(y + at[2] * unit),
				w = math.floor(at[3] * unit) - 2,
				h = math.floor(at[4] * unit) - 2,
				fill = if count > 0
					then Style.mix(Look.health, Look.bad, math.min(1, (count - 1) / 3))
					else Look.cell,
				line = if count > 0 then Look.bad else Look.line,
				text = if count > 0 then tostring(count) else nil,
				look = true,
				size = 40 * s,
				bold = true,
				align = "middle",
				colour = Look.text,
			} :: Sheet.Element
		)
	end
end

local function total(hits: Story.Hits): number
	local sum = 0
	for _, count in hits do
		sum += count
	end
	return sum
end

local function times(count: number): string
	return if count == 0 then "Not hit" elseif count == 1 then "Hit once" else `Hit {count} times`
end

-- You and whoever did it, side by side.
local function bodies(sheet: Sheet.Sheet, at: Column, s: number, tale: Story.Tale)
	local w = px(4 * FIGURE, s)
	local tall = px(5.93 * FIGURE, s)
	local half = math.floor(at.w / 2)
	for i, who in
		{
			{ name = "You", hits = tale.you, more = tale.others },
			{ name = tale.name, hits = tale.them, more = 0 },
		}
	do
		local x = at.x + (i - 1) * half
		figure(sheet, x, at.y, s, who.hits)
		local side, room = x + w + px(20, s), half - w - px(24, s)
		local y =
			Look.words(sheet, side, at.y + px(44, s), room, s, who.name, { size = Look.head, bold = true })
		local how: Look.Words = { size = Look.small, colour = Look.dim }
		y = Look.words(sheet, side, y, room, s, times(total(who.hits)), how)
		if who.more > 0 then
			Look.words(sheet, side, y, room, s, `{who.more} more by others`, how)
		end
	end
	at.y += tall
end

-- A thin line up from the place, with who was there on top of it. Not where the
-- words are: they say it too.
local function pointer(sheet: Sheet.Sheet, view: View, s: number, open: number)
	local mark = view.mark
	local words = px(EDGE + WIDE + 24, s)
	if mark == nil or open <= 0 or mark.x < words then
		return
	end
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

local function died(sheet: Sheet.Sheet, view: View, s: number, result: Result?, death: Death)
	-- It goes black, and then you see where you lie.
	local open = view.open or 0
	local dark = if death.shown < 1 then death.shown else 0.95 * (1 - open)
	pointer(sheet, view, s, open)
	local at = title(sheet, view, s, "died", death.reason, dark, death.shown)
	if death.shown < 1 or result == nil then
		return
	end
	at.y += px(30, s)
	local tale = death.tale
	if tale then
		rows(sheet, at, s, {
			{ "Killed by", tale.name },
			{ "With", tale.weapon or "Bare hands" },
			{ "Distance", if tale.metres == 1 then "1 metre" else `{tale.metres} metres` },
			{ "From", tale.from },
		})
		at.y += px(26, s)
		bodies(sheet, at, s, tale)
		at.y += px(34, s)
	end
	strip(sheet, view, at, s, result)
end

-- What was found, the best on top, and the sum of what lies there already.
local function finds(sheet: Sheet.Sheet, view: View, at: Column, s: number, result: Result)
	local all = result.haul
	local laid, last = EndLayout.laid(view.since, #all, view.ride)
	local most = math.min(#all, EndLayout.MOST)
	local worth = 0
	for i = most - laid + 1, most do
		worth += all[i].worth * (if i == most - laid + 1 then last else 1)
	end
	if laid == most and last >= 1 then
		worth = result.found -- with the ones that found no room
	end
	at.y = Look.words(
		sheet,
		at.x,
		at.y,
		at.w,
		s,
		"Found and brought out",
		{ size = Look.head, colour = Look.dim }
	)
	at.y = Look.words(sheet, at.x, at.y, at.w, s, `{Sheet.number(math.floor(worth))} Marks`, {
		size = 64,
		bold = true,
		colour = if #all > 0 then Look.good else Look.dim,
	}) + px(10, s)
	if #all == 0 then
		local words = "Nothing new this time, but you're alive and so is your gear"
		Look.words(sheet, at.x, at.y, at.w, s, words)
		return
	end
	local line = px(40, s)
	local lines = math.min(laid, LINES)
	local more = #all - lines
	for i = 1, lines do
		local find = all[most - laid + i]
		local def = Items.get(find.id)
		local name = if def then def.name else find.id
		if find.count > 1 then
			name = `{name} x{Sheet.number(find.count)}`
		end
		local fade = if i == 1 then 1 - last else 0
		local y = at.y + (i - 1) * line
		Look.words(sheet, at.x, y, at.w - px(130, s), s, name, { fade = fade })
		Look.words(sheet, at.x, y, at.w, s, Sheet.number(find.worth), {
			bold = true,
			align = "right",
			fade = fade,
		})
	end
	if laid == most and last >= 1 and more > 0 then
		local words = `and {more} more {if more == 1 then "thing" else "things"}`
		Look.words(sheet, at.x, at.y + lines * line, at.w, s, words, { colour = Look.dim })
	end
end

local function out(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	if result.outcome ~= "extracted" then
		local since = view.since or math.huge
		local dark = if since < EndLayout.LOST then smooth(since / EndLayout.LOST) else 1 - (view.open or 0)
		local shown = smooth((since - EndLayout.LOST * 0.6) / 0.5)
		local at = title(sheet, view, s, result.outcome, "Nobody got out after that", dark, shown)
		if shown < 1 then
			return
		end
		at.y += px(40, s)
		strip(sheet, view, at, s, result)
		return
	end
	local since = view.since or math.huge
	local leave = EndLayout.leave(view.ride)
	local shown = smooth((since - leave) / TITLE)
	local dark = 1 - (view.open or 0)
	if since < leave then
		dark = if view.ride then Ride.dark(since) else smooth(since / leave)
	end
	local at = title(sheet, view, s, result.outcome, result.exit or "", dark, shown)
	if shown < 1 then
		return
	end
	at.y += px(30, s)
	strip(sheet, view, at, s, result)
	at.y += px(36, s)
	finds(sheet, view, at, s, result)
end

-- What to press: the way home, and the squad beside it.
local function foot(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local left = math.max(0, math.ceil(result.backAt - view.now))
	local keys = { `[F]  Back to the lobby ({left})` }
	if result.mates > 0 then
		table.insert(keys, "[R]  Watch your squad")
	end
	for i, text in keys do
		local x = px(EDGE + 165 + (i - 1) * 360, s)
		local y = view.height - px(74, s)
		Look.prompt(sheet, x, y, s, if view.keys then view.keys(text) else text, nil, true)
	end
end

-- Whether the page is up, so that its keys do something.
function EndLayout.ready(result: Result, since: number, ride: boolean?): boolean
	return result.outcome ~= "extracted" or since >= EndLayout.leave(ride) + TITLE
end

function EndLayout.draw(sheet: Sheet.Sheet, view: View, s: number)
	local result = view.result
	if result == nil or result.outcome == "died" then
		local death: Death = view.death or { reason = "", shown = 1 }
		died(sheet, view, s, result, death)
		if death.shown < 1 then
			return
		end
	else
		out(sheet, view, s, result)
	end
	if result and (view.since == nil or EndLayout.ready(result, view.since, view.ride)) then
		foot(sheet, view, s, result)
	end
end

return EndLayout
