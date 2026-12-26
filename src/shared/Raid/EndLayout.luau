--!strict
-- How a raid ended. After dying: who did it, with what, from where, and where
-- the two of you were hit. After getting out: what you found, laid out one by
-- one, and what it's worth.
local Haul = require("./Haul")
local Items = require("../Items")
local Levels = require("../Progress/Levels")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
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
	death: Death?,
	gained: number,
	xp: number,
}

local EndLayout = {}

-- Seconds after getting out.
EndLayout.LEAVE = 3.4 -- the world is still there, going dark
local TITLE = 0.6 -- the title comes up
local FIRST, EACH, LAND = 1.1, 0.17, 0.25 -- the first find, the next ones, and how long one takes

local WIDE = 1200
local COLUMNS, ROWS = 6, 2
local GAP, TILE = 12, 132
local FIGURE = 54 -- one arm's width

local TITLES: { [string]: string } =
	{ extracted = "YOU GOT OUT", missing = "MISSING IN ACTION", died = "YOU DIED" }

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function smooth(share: number): number
	share = math.clamp(share, 0, 1)
	return share * share * (3 - 2 * share)
end

local function columns(finds: number): number
	return math.min(finds, COLUMNS * ROWS)
end

-- How many finds lie there already, and how far the next one is.
function EndLayout.laid(since: number?, finds: number): (number, number)
	local most = columns(finds)
	if since == nil then
		return most, 0
	end
	local passed = (since - EndLayout.LEAVE - FIRST) / EACH
	local laid = math.clamp(math.floor(passed) + 1, 0, most)
	local last = (passed - (laid - 1)) * EACH / LAND
	return laid, if laid == 0 then 0 else math.clamp(last, 0, 1)
end

-- The title, the same place for every way it can end and the same as on the
-- waiting screen. Returns the left edge, the width and where the rest starts.
local function title(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	outcome: string,
	reason: string,
	dark: number,
	shown: number
): (number, number, number)
	Sheet.box(sheet, 0, 0, view.width, view.height, Look.back, 1 - 0.95 * dark)
	local w = px(WIDE, s)
	local x, y = math.floor((view.width - w) / 2), math.floor(view.height * 0.2)
	if shown <= 0 then
		return x, w, y
	end
	local fade = 1 - shown
	y = Look.words(sheet, x, y, w, s, TITLES[outcome], { size = 84, bold = true, fade = fade })
	local how: Look.Words = { size = Look.head, colour = Look.dim, fade = fade }
	return x, w, Look.words(sheet, x, y, w, s, reason, how)
end

local function rows(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	list: { { string } }
): number
	local line = px(52, s)
	for _, row in list do
		Sheet.box(sheet, x, y, w, 1, Look.line, 0.4)
		local at = y + math.floor((line - Look.head * s * 1.2) / 2)
		Look.words(sheet, x, at, w, s, row[1], { size = Look.head, colour = Look.dim })
		Look.words(sheet, x, at, w, s, row[2], { size = Look.head, bold = true, align = "right" })
		y += line
	end
	return y
end

local function level(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, xp: number)
	local now = Levels.of(xp)
	local most = now.needed == 0
	local value = if most then "Highest" else `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
	local share = if most then 1 else now.into / now.needed
	Look.meter(sheet, x, y, w, s, `Level {now.level}`, value, share, Look.bone)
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
local function bodies(sheet: Sheet.Sheet, right: number, y: number, s: number, tale: Story.Tale): number
	local w, gap = px(4 * FIGURE, s), px(56, s)
	local tall = px(5.93 * FIGURE, s)
	for i, who in
		{
			{ name = "You", hits = tale.you, more = tale.others },
			{ name = tale.name, hits = tale.them, more = 0 },
		}
	do
		local x = right - w - (2 - i) * (w + gap)
		-- A long name goes over the edges of its figure, up to the next one.
		local room = px(26, s)
		Look.words(sheet, x - room, y, w + room * 2, s, who.name, {
			size = Look.head,
			bold = true,
			align = "middle",
		})
		figure(sheet, x, y + px(46, s), s, who.hits)
		local under = y + px(46 + 12, s) + tall
		local words = times(total(who.hits))
		if who.more > 0 then
			words = `{words}, plus {who.more} by others`
		end
		Look.words(sheet, x - room, under, w + room * 2, s, words, {
			size = Look.small,
			colour = Look.dim,
			align = "middle",
		})
	end
	return w * 2 + gap
end

local function died(sheet: Sheet.Sheet, view: View, s: number, result: Result?, death: Death)
	local x, w, y = title(sheet, view, s, "died", death.reason, death.shown, death.shown)
	if death.shown < 1 or result == nil then
		return
	end
	y += px(44, s)
	local list = numbers(view, result)
	local tale = death.tale
	if tale then
		w -= bodies(sheet, x + w, y, s, tale) + px(80, s)
		local told: { { string } } = {
			{ "Killed by", tale.name },
			{ "With", tale.weapon or "Bare hands" },
			{ "Distance", if tale.metres == 1 then "1 metre" else `{tale.metres} metres` },
			{ "From", tale.from },
		}
		table.move(list, 1, #list, #told + 1, told)
		list = told
	end
	y = rows(sheet, x, y, w, s, list)
	if result.standing == nil then
		level(sheet, x, y + px(14, s), w, s, view.xp)
	end
end

-- What was found, one after the other, and the sum of what lies there already.
local function finds(
	sheet: Sheet.Sheet,
	view: View,
	x: number,
	y: number,
	w: number,
	s: number,
	result: Result
)
	local all = result.haul
	local laid, last = EndLayout.laid(view.since, #all)
	local worth = 0
	for i = 1, laid do
		worth += all[i].worth * (if i == laid and view.since then last else 1)
	end
	if laid == columns(#all) and (view.since == nil or last >= 1) then
		worth = result.found -- with the ones that found no room
	end
	Look.words(sheet, x, y, w, s, "Found and brought out", { size = 34, bold = true })
	Look.words(sheet, x, y, w, s, `{Sheet.number(math.floor(worth))} Marks`, {
		size = 34,
		bold = true,
		align = "right",
		colour = if #all > 0 then Look.good else Look.dim,
	})
	y += px(56, s)
	if #all == 0 then
		Look.words(sheet, x, y, w, s, "Nothing new this time, but what you took in is safe", {
			size = Look.head,
			colour = Look.dim,
		})
		return
	end
	local gap = px(GAP, s)
	local wide, high = math.floor((w - gap * (COLUMNS - 1)) / COLUMNS), px(TILE, s)
	local more = #all - COLUMNS * ROWS
	for i = 1, laid do
		local find = all[i]
		local def = Items.get(find.id)
		local tx = x + (i - 1) % COLUMNS * (wide + gap)
		local ty = y + (i - 1) // COLUMNS * (high + gap)
		local fade = if i == laid and view.since then 1 - last else 0
		if i == COLUMNS * ROWS and more > 0 then
			local rest = `{more + 1} more things`
			Sheet.box(sheet, tx, ty, wide, high, Look.panel, fade)
			Look.words(sheet, tx, ty + math.floor(high / 2) - px(15, s), wide, s, rest, {
				colour = Look.dim,
				align = "middle",
				fade = fade,
			})
		elseif def then
			local name = if find.count > 1 then `{def.short} x{Sheet.number(find.count)}` else def.short
			Look.tile(sheet, tx, ty, wide, high, s, {
				picture = find.id,
				sort = LootRoll.sort(def),
				name = name,
				note = Sheet.number(find.worth),
				fade = fade,
			})
		end
	end
end

local function out(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local since = view.since or math.huge
	local reason = if result.outcome == "extracted" then result.exit or "" else "Nobody got out after that"
	local shown = if result.outcome == "extracted" then smooth((since - EndLayout.LEAVE) / TITLE) else 1
	local dark = if result.outcome == "extracted" then smooth(since / EndLayout.LEAVE) else 1
	local x, w, y = title(sheet, view, s, result.outcome, reason, dark, shown)
	if shown < 1 then
		return
	end
	y += px(40, s)
	local list = numbers(view, result)
	if result.outcome ~= "extracted" then
		y = rows(sheet, x, y, w, s, list)
		if result.standing == nil then
			level(sheet, x, y + px(14, s), w, s, view.xp)
		end
		return
	end
	-- The numbers beside each other: what was found is what counts here.
	local column = math.floor(w / #list)
	for i, row in list do
		local cx = x + (i - 1) * column
		Look.words(sheet, cx, y, column, s, row[1], { size = Look.small, colour = Look.dim })
		Look.words(sheet, cx, y + px(26, s), column, s, row[2], { size = 34, bold = true })
	end
	y += px(82, s)
	if result.standing == nil then
		level(sheet, x, y, w, s, view.xp)
		y += px(62, s)
	end
	finds(sheet, view, x, y, w, s, result)
end

-- What to press, where the eye ends up: the way home, and the squad beside it.
local function foot(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local left = math.max(0, math.ceil(result.backAt - view.now))
	local keys = { `[F]  Back to the lobby ({left})` }
	if result.mates > 0 then
		table.insert(keys, 1, "[R]  Watch your squad")
	end
	for i, text in keys do
		local middle = view.width / 2 + (i - (#keys + 1) / 2) * px(460, s)
		local y = view.height - px(78, s)
		Look.prompt(sheet, middle, y, s, if view.keys then view.keys(text) else text, nil, true)
	end
end

-- Whether the page is up, so that its keys do something.
function EndLayout.ready(result: Result, since: number): boolean
	return result.outcome ~= "extracted" or since >= EndLayout.LEAVE + TITLE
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
	if result and (view.since == nil or EndLayout.ready(result, view.since)) then
		foot(sheet, view, s, result)
	end
end

return EndLayout
