--!strict
-- You got out: pages one after the other, as a raid ends in Tarkov. First you and
-- how it went, then whom you killed, what it taught you and what you brought out.
-- The last page leads home. client/Ending shows your soldier behind the first.
local Haul = require("./Haul")
local Items = require("../Items")
local Kills = require("./Kills")
local Levels = require("../Progress/Levels")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("../Menu/Sheet")
local Standing = require("./Standing")
local Zones = require("../Health/Zones")

export type Result = {
	exit: string?,
	time: number,
	players: number,
	enemies: number,
	kills: { Kills.Kill }?,
	found: number,
	haul: { Haul.Find },
	backAt: number,
	mates: number,
	standing: number?, -- after a drifter run
}

export type View = {
	width: number,
	height: number,
	keys: ((text: string) -> string)?,
	now: number,
	name: string?, -- what your soldier is called
	gained: number,
	xp: number,
	page: number?, -- the one that is open, 1 at first
	turned: number?, -- seconds since it opened; without it everything is there
}

export type Kind = "you" | "kills" | "experience" | "haul"

local OutLayout = {}

local EDGE, SIDE = 84, 470 -- the columns beside your soldier
local HEAD = 250 -- where a list begins
local FOOT = 150 -- what the button takes
local ROW = 54
local TILE, GAP, EACH_ROW = 176, 14, 8
local WORTH = 34 -- the strip under a tile
OutLayout.EACH, OutLayout.LAND = 0.11, 0.25 -- seconds between two finds, and until one is there
local COUNTS = 1.2 -- seconds the experience takes to fill the bar

function OutLayout.pages(result: Result): { Kind }
	-- A drifter learns nothing.
	return if result.standing then { "you", "kills", "haul" } else { "you", "kills", "experience", "haul" }
end

-- How many finds are there, and how far the newest is, 0 to 1.
function OutLayout.shown(turned: number?, finds: number): (number, number)
	if turned == nil then
		return finds, 1
	end
	local passed = (turned - 0.2) / OutLayout.EACH
	local count = math.clamp(math.floor(passed) + 1, 0, finds)
	local last = (passed - (count - 1)) * OutLayout.EACH / OutLayout.LAND
	return count, if count == 0 then 0 else math.clamp(last, 0, 1)
end

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function dark(sheet: Sheet.Sheet, x: number, w: number, h: number, fade: number, fades: string?)
	table.insert(sheet, { x = x, y = 0, w = w, h = h, fill = Look.back, fade = fade, fades = fades } :: any)
end

-- Over the whole width, or one side of your soldier.
local function title(sheet: Sheet.Sheet, view: View, s: number, small: string, big: string, fade: number)
	local y = Look.words(sheet, 0, px(52, s), view.width, s, small, {
		size = Look.head,
		colour = Look.dim,
		align = "middle",
		fade = fade,
	})
	Look.words(sheet, 0, y - px(6, s), view.width, s, big, {
		size = 88,
		bold = true,
		align = "middle",
		fade = fade,
	})
end

local function fact(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	name: string,
	value: string,
	fade: number
): number
	local line = px(ROW, s)
	local at = y + math.floor((line - Look.head * s * 1.2) / 2)
	Look.words(sheet, x, at, w, s, name, { size = Look.head, colour = Look.dim, fade = fade })
	Look.words(sheet, x, at, w, s, value, { size = Look.head, bold = true, align = "right", fade = fade })
	Sheet.box(sheet, x, y + line - 1, w, 1, Look.line, 0.4 + 0.6 * fade)
	return y + line
end

local function level(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, xp: number): number
	local now = Levels.of(xp)
	local most = now.needed == 0
	local value = if most then "Highest" else `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
	local share = if most then 1 else now.into / now.needed
	return Look.meter(sheet, x, y, w, s, `Level {now.level}`, value, share, Look.bone)
end

local function you(sheet: Sheet.Sheet, view: View, s: number, result: Result, fade: number)
	title(sheet, view, s, result.exit or "", "SURVIVED", fade)
	if fade >= 1 then
		return
	end
	local w, top = px(SIDE, s), px(330, s)
	local left, right = px(EDGE, s), view.width - px(EDGE, s) - w
	local y = Look.words(sheet, left, top, w, s, view.name or "You", { size = 46, bold = true, fade = fade })
	y += px(8, s)
	local standing = result.standing
	if standing then
		y = Look.words(sheet, left, y, w, s, "Drifter run", { colour = Look.dim, fade = fade }) + px(24, s)
		fact(
			sheet,
			left,
			y,
			w,
			s,
			"The drifters",
			`{Standing.word(standing)} ({Standing.show(standing)})`,
			fade
		)
	else
		y = level(sheet, left, y, w, s, view.xp) + px(24, s)
		fact(sheet, left, y, w, s, "Experience", `+{Sheet.number(view.gained)}`, fade)
	end
	y = Look.words(sheet, right, top, w, s, "The raid", { size = 46, bold = true, fade = fade }) + px(8, s)
	for _, row in
		{
			{ "Time", Sheet.clock(math.floor(result.time)) },
			{ "Players killed", tostring(result.players) },
			{ "Enemies killed", tostring(result.enemies) },
			{ "Brought out", `{Sheet.number(result.found)} Marks` },
		}
	do
		y = fact(sheet, right, y, w, s, row[1], row[2], fade)
	end
end

type Column = { name: string, w: number, right: boolean? }

-- A list with a line of names on top. Cells of a row that begin with a dash are dim.
local function list(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	columns: { Column },
	rows: { { string } }
): number
	local whole = 0
	for _, column in columns do
		whole += column.w
	end
	-- Closer together on a narrow screen.
	local wide = s * math.min(1, (view.width - px(40, s)) / (whole * s))
	local left, line = math.floor((view.width - whole * wide) / 2), px(ROW, s)
	local y = px(HEAD, s)
	local pad = px(18, s)
	local function put(cells: { string }, at: number, head: boolean)
		local x = left
		for i, column in columns do
			local size = if head then Look.small else Look.body
			Look.words(
				sheet,
				x + pad,
				at + math.floor((line - size * s * 1.2) / 2),
				px(column.w, wide) - pad * 2,
				s,
				cells[i],
				{
					size = size,
					colour = if head or cells[i] == "-" then Look.dim else nil,
					bold = not head and (i == #columns or column.name == "Name"),
					align = if column.right then "right" else "left",
				}
			)
			x += px(column.w, wide)
		end
	end
	local names = {}
	for i, column in columns do
		names[i] = column.name
	end
	put(names, y, true)
	y += line
	Sheet.box(sheet, left, y, px(whole, wide), 1, Look.line)
	for i, cells in rows do
		if i % 2 == 1 then
			Sheet.box(sheet, left, y, px(whole, wide), line, Look.cell, 0.45)
		end
		put(cells, y, false)
		y += line
	end
	return y
end

local function kills(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local all = result.kills or {}
	local none = #all == 0
	local who = {}
	for _, count in { { result.players, "player" }, { result.enemies, "enemy" } } :: { any } do
		if count[1] > 0 then
			local many = if count[2] == "enemy" then "enemies" else "players"
			table.insert(who, `{count[1]} {if count[1] == 1 then count[2] else many}`)
		end
	end
	title(
		sheet,
		view,
		s,
		if none then "Kills" else table.concat(who, ", "),
		if none then "NOBODY" else "KILLS",
		0
	)
	if none then
		Look.words(sheet, 0, px(HEAD + 60, s), view.width, s, "You got through without killing anybody", {
			size = Look.head,
			colour = Look.dim,
			align = "middle",
		})
		return
	end
	local room = math.floor((view.height - px(HEAD + FOOT + 30, s)) / px(ROW, s)) - 1
	local most = if #all > room then room - 1 else #all
	local rows: { { string } } = {}
	for i = 1, most do
		local kill = all[i]
		local cells: { string } = {
			tostring(i),
			Sheet.clock(math.floor(kill.at)),
			Kills.short(kill.name),
			if kill.weapon then kill.weapon else "-",
			if kill.zone then Zones.name[kill.zone] else "-",
			if kill.metres then `{kill.metres} m` else "-",
			if kill.xp > 0 then `+{kill.xp}` else "-",
		}
		table.insert(rows, cells)
	end
	local y = list(sheet, view, s, {
		{ name = "#", w = 80 },
		{ name = "Time", w = 120 },
		{ name = "Name", w = 340 },
		{ name = "Weapon", w = 420 },
		{ name = "Hit", w = 180 },
		{ name = "Distance", w = 150, right = true },
		{ name = "Experience", w = 190, right = true },
	}, rows)
	if most < #all then
		Look.words(sheet, 0, y + px(14, s), view.width, s, `and {#all - most} more`, {
			colour = Look.dim,
			align = "middle",
		})
	end
end

local function experience(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local gains = Kills.gains(result.kills or {}, result.time, result.found, view.gained)
	local sum, rows: { { string } } = 0, {}
	for _, gain in gains do
		sum += gain.xp
		table.insert(rows, { gain.text, gain.note, `+{Sheet.number(gain.xp)}` })
	end
	local share = if view.turned then math.clamp((view.turned - 0.3) / COUNTS, 0, 1) else 1
	share = 1 - (1 - share) ^ 3
	title(sheet, view, s, "Experience", `+{Sheet.number(math.floor(sum * share))}`, 0)
	local y = list(sheet, view, s, {
		{ name = "", w = 420 },
		{ name = "", w = 260, right = true },
		{ name = "Experience", w = 220, right = true },
	}, rows)
	-- The bar runs from where you were to where you are.
	local before = math.max(0, view.xp - sum)
	local w = math.min(px(900, s), view.width - px(40, s))
	level(sheet, (view.width - w) // 2, y + px(50, s), w, s, math.floor(before + (view.xp - before) * share))
end

local function haul(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local all = result.haul
	local small = "Found and brought out"
	if #all == 0 then
		title(sheet, view, s, small, "NOTHING", 0)
		local words = "Nothing new this time, but you're alive and so is your gear"
		Look.words(sheet, 0, px(HEAD + 60, s), view.width, s, words, {
			size = Look.head,
			colour = Look.dim,
			align = "middle",
		})
		return
	end
	local tile, gap, strip = px(TILE, s), px(GAP, s), px(WORTH, s)
	local high = tile + strip
	local lines = math.max(1, (view.height - px(HEAD + FOOT, s) + gap) // (high + gap))
	local each = math.clamp((view.width - px(40, s) + gap) // (tile + gap), 1, EACH_ROW)
	local room = lines * each
	local most = if #all > room then room - 1 else #all -- the last place says how many more
	local count, last = OutLayout.shown(view.turned, most)
	local worth = 0
	for i = 1, count do
		worth += all[i].worth * (if i == count then last else 1)
	end
	if count == most and last >= 1 then
		worth = result.found
	end
	title(sheet, view, s, small, `{Sheet.number(math.floor(worth))} MARKS`, 0)
	local places = if most < #all then room else most
	for i = 1, if count == most and last >= 1 then places else count do
		local line = (i - 1) // each
		local here = math.min(each, places - line * each)
		local whole = here * (tile + gap) - gap
		local x = math.floor((view.width - whole) / 2) + (i - 1) % each * (tile + gap)
		local y = px(HEAD, s) + line * (high + gap)
		if i > most then
			Look.words(
				sheet,
				x,
				y + (high - px(34, s)) // 2,
				tile,
				s,
				`and {#all - most} more`,
				{ size = Look.head, colour = Look.dim, align = "middle" }
			)
			break
		end
		local find = all[i]
		local def = Items.get(find.id)
		local fade = if i == count then 1 - last else 0
		Look.tile(sheet, x, y, tile, tile, s, {
			picture = find.id,
			sort = if def then LootRoll.sort(def) else "other",
			name = if def then def.name else find.id,
			apart = true,
			note = if find.count > 1 then `x{Sheet.number(find.count)}` else nil,
			fade = fade,
		})
		table.insert(
			sheet,
			{
				x = x + 1,
				y = y + tile,
				w = tile - 1,
				h = strip,
				fill = Look.panel,
				fade = 0.1 + 0.9 * fade,
				line = Look.line,
			} :: any
		)
		Look.words(
			sheet,
			x,
			y + tile + math.floor((strip - Look.body * s * 1.2) / 2),
			tile,
			s,
			Sheet.number(find.worth),
			{
				bold = true,
				align = "middle",
				fade = fade,
			}
		)
	end
end

-- The way on in the middle, as wide as in Tarkov, and quieter things beside it.
local function foot(sheet: Sheet.Sheet, view: View, s: number, result: Result, page: number, pages: number)
	local function keyed(text: string): string
		return if view.keys then view.keys(text) else text
	end
	local w, h = px(380, s), px(68, s)
	local x, y = math.floor((view.width - w) / 2), view.height - px(110, s)
	local key = string.match(keyed("[F]"), "%[(.-)%]") or "F"
	Look.button(sheet, x, y, w, h, s, {
		text = if page < pages then "NEXT" else "BACK TO THE LOBBY",
		size = 34,
		middle = true,
		main = true,
		note = key,
		noteColour = Look.ink,
		action = { name = "next" },
	})
	local bar, gap = px(56, s), px(8, s)
	local left = math.floor((view.width - pages * (bar + gap) + gap) / 2)
	for i = 1, pages do
		Sheet.box(
			sheet,
			left + (i - 1) * (bar + gap),
			y + h + px(16, s),
			bar,
			math.max(2, px(4, s)),
			if i == page then Look.bone else Look.line,
			if i == page then 0 else 0.3
		)
	end
	local line = y + math.floor((h - px(Look.PROMPT, s)) / 2)
	if page > 1 then
		Look.prompt(sheet, x - px(110, s), line, s, keyed("[Q]  Back"), nil, true)
	end
	if result.mates > 0 then
		Look.prompt(sheet, x + w + px(200, s), line, s, keyed("[R]  Watch your squad"), nil, true)
	end
	local seconds = math.max(0, math.ceil(result.backAt - view.now))
	if seconds <= 30 then
		Look.words(
			sheet,
			view.width - px(EDGE + 420, s),
			line + px(5, s),
			px(420, s),
			s,
			`Back by itself in {seconds}`,
			{
				size = Look.small,
				colour = Look.dim,
				align = "right",
			}
		)
	end
end

-- `open` is how much of the place behind it is there, `shown` how much of the words.
function OutLayout.draw(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	result: Result,
	open: number,
	shown: number
)
	local pages = OutLayout.pages(result)
	local page = math.clamp(view.page or 1, 1, #pages)
	local width, height = view.width, view.height
	local kind = pages[page]
	dark(sheet, 0, width, height, if kind == "you" then open else 0.13 * open)
	if shown <= 0 then
		return
	end
	if kind == "you" then
		-- Your soldier in the middle, the words on dark that ends softly.
		local side = px(EDGE + SIDE + 30, s)
		local soft = math.max(px(120, s), math.floor(width / 2 - px(260, s)) - side)
		for _, at in
			{ { 0, side, side, "right" }, { width - side, side, width - side - soft, "left" } } :: { any }
		do
			dark(sheet, at[1], at[2], height, 1 - 0.84 * shown)
			dark(sheet, at[3], soft, height, 1 - 0.84 * shown, at[4])
		end
		-- Under the word on top, where the lamps of the tunnel are.
		table.insert(
			sheet,
			{
				x = 0,
				y = 0,
				w = width,
				h = px(270, s),
				fill = Look.back,
				fade = 1 - 0.9 * shown,
				fades = "down",
			} :: any
		)
		you(sheet, view, s, result, 1 - shown)
	elseif kind == "kills" then
		kills(sheet, view, s, result)
	elseif kind == "experience" then
		experience(sheet, view, s, result)
	else
		haul(sheet, view, s, result)
	end
	if shown >= 1 then
		foot(sheet, view, s, result, page, #pages)
	end
end

return OutLayout
