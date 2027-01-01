--!strict
-- How a raid went: pages one after the other, as a raid ends in Tarkov. First you
-- and how it ended, then whom you killed, what it taught you and what you brought
-- out, or what dying cost. The last page leads home. client/Ending shows your
-- soldier behind the first. What is seen before it is in Raid/EndLayout.
local Ahead = require("../Progress/Ahead")
local Fate = require("./Fate")
local Growth = require("../Progress/Growth")
local Haul = require("./Haul")
local Items = require("../Items")
local Kills = require("./Kills")
local Levels = require("../Progress/Levels")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local People = require("../Traders/People")
local PeopleLayout = require("../Traders/PeopleLayout")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")
local Standing = require("./Standing")
local StatusLayout = require("./StatusLayout")
local Story = require("./Story")
local Style = require("../Menu/Style")
local Zones = require("../Health/Zones")

export type Result = {
	outcome: "extracted" | "died" | "missing",
	gaveUp: boolean?,
	exit: string?,
	time: number,
	players: number,
	enemies: number,
	kills: { Kills.Kill }?,
	found: number,
	through: boolean?, -- only ran through (Progress/Levels)
	haul: { Haul.Find },
	new: { string }?, -- kinds among it they never brought out before (Progress/Collection)
	loss: Haul.Loss?, -- what dying cost
	place: string?, -- where that was
	backAt: number,
	mates: number, -- of the squad, still in the raid
	squad: { Fate.Fate }?, -- what became of the others
	standing: number?, -- after a drifter run
	practice: boolean?, -- nothing of it counts
}

export type Growth = Growth.Growth
export type Death = {
	reason: string,
	zone: Zones.Zone?, -- where the last hit was
	shown: number, -- how far it has gone dark, 0 to 1
	tale: Story.Tale?,
}

export type View = {
	width: number,
	height: number,
	now: number,
	name: string?, -- what your soldier is called
	death: Death?,
	gained: number,
	xp: number,
	grown: Growth.Growth?, -- what else got better
	page: number?, -- the one that is open, 1 at first
	turned: number?, -- seconds since it opened; without it everything is there
}

export type Kind = "you" | "kills" | "experience" | "haul" | "loss"

local ResultLayout = {}

local EDGE, SIDE = 84, 470 -- the columns beside your soldier
local HEAD = 250 -- where a list begins
local FOOT = 150 -- what the button takes
local ROW, TALL = 54, 76 -- a line of a list, and one with pictures while there is room
local SEEN = 150 -- how wide such a picture is
local TILE, GAP, EACH_ROW = 176, 14, 8
local WORTH = 34 -- the strip under a tile
local SMALL, LARGE, WIDE = 136, 200, 8 -- tiles of what is lost, and how many of them beside each other
local NEXT = 60 -- room between two groups of things
local GROWS = 58 -- a line of a list of what got better
local WHO, GOODS = 84, 104 -- pictures of who has more at the next level, and of what
local FIGURE = 38 -- one arm's width of the body with the hits on it
ResultLayout.EACH, ResultLayout.LAND = 0.11, 0.25 -- seconds between two finds, and until one is there
local COUNTS = 1.2 -- seconds the experience takes to fill the bar

-- For whoever wasn't out when the raid ended, or didn't want to go on.
function ResultLayout.missing(result: Result): string
	return if result.gaveUp and result.practice then "PRACTICE OVER" else "MISSING"
end

-- `gained` is the experience: a death that brought none has no page about it. Nobody
-- clicks through a page with nothing on it: the first one says so in numbers.
function ResultLayout.pages(result: Result, gained: number?): { Kind }
	local out, loss = result.outcome == "extracted", result.loss
	local pages: { Kind } = { "you" }
	-- What was learned and found is gone again: only how the fights went is left.
	if result.practice then
		if #(result.kills or {}) > 0 then
			table.insert(pages, "kills" :: Kind)
		end
		return pages
	end
	if #(result.kills or {}) > 0 then
		table.insert(pages, "kills" :: Kind)
	end
	-- A drifter learns nothing.
	if result.standing == nil and (out or gained ~= 0) then
		table.insert(pages, "experience" :: Kind)
	end
	if out and #result.haul > 0 then
		table.insert(pages, "haul" :: Kind)
	elseif loss and #loss.gone + #loss.insured + #loss.kept > 0 then
		table.insert(pages, "loss" :: Kind)
	end
	return pages
end

-- Whether your soldier is seen on this page.
function ResultLayout.stands(kind: Kind): boolean
	return kind == "you" or kind == "experience"
end

-- How many finds are there, and how far the newest is, 0 to 1.
function ResultLayout.shown(turned: number?, finds: number): (number, number)
	if turned == nil then
		return finds, 1
	end
	local passed = (turned - 0.2) / ResultLayout.EACH
	local count = math.clamp(math.floor(passed) + 1, 0, finds)
	local last = (passed - (count - 1)) * ResultLayout.EACH / ResultLayout.LAND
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
	fade: number,
	colour: Style.Colour?
): number
	local line = px(ROW, s)
	local at = y + math.floor((line - Look.head * s * 1.2) / 2)
	Look.words(sheet, x, at, w, s, name, { size = Look.head, colour = Look.dim, fade = fade })
	-- A long name with a level behind it gets a little smaller.
	local room = w - Look.width(name, Look.head, s) - px(20, s)
	local size = Look.head * math.min(1, room / math.max(1, Look.width(value, Look.head, s) * 1.05))
	Look.words(
		sheet,
		x,
		at,
		w,
		s,
		value,
		{ size = size, bold = true, align = "right", fade = fade, colour = colour }
	)
	Sheet.box(sheet, x, y + line - 1, w, 1, Look.line, 0.4 + 0.6 * fade)
	return y + line
end

local function level(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, xp: number): number
	local now = Levels.of(xp)
	local most = now.needed == 0
	local value = if most then "Highest" else `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
	local share = if most then 1 else now.into / now.needed
	y = Look.meter(sheet, x, y, w, s, `Level {now.level}`, value, share, Look.bone)
	local next = Ahead.after(now.level)
	return if next
		then Look.words(sheet, x, y + px(6, s), w, s, next.text, { size = Look.small, colour = Look.dim })
		else y
end

-- A body from the front with the hits on it.
local function figure(sheet: Sheet.Sheet, x: number, y: number, s: number, hits: Story.Hits, fade: number)
	local unit = FIGURE * s
	for _, zone in Zones.list do
		local at, count = StatusLayout.BLOCKS[zone], hits[zone] or 0
		local hit = Style.mix(Look.health, Look.bad, math.clamp((count - 1) / 3, 0, 1))
		table.insert(
			sheet,
			{
				x = math.floor(x + at[1] * unit),
				y = math.floor(y + at[2] * unit),
				w = math.floor(at[3] * unit) - 2,
				h = math.floor(at[4] * unit) - 2,
				fill = if count > 0 then hit else Look.cell,
				fade = fade,
				line = if count > 0 then Look.bad else Look.line,
				text = if count > 0 then tostring(count) else nil,
				look = true,
				size = 36 * s,
				bold = true,
				align = "middle",
				colour = Look.text,
			} :: Sheet.Element
		)
	end
end

local function times(hits: Story.Hits): string?
	local sum = 0
	for _, count in hits do
		sum += count
	end
	return if sum == 0 then nil elseif sum == 1 then "once" elseif sum == 2 then "twice" else `{sum} times`
end

function ResultLayout.metres(metres: number): string
	return if metres == 1 then "1 meter" else `{metres} meters`
end

-- Who killed you, and where you were hit.
local function killer(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	tale: Story.Tale,
	zone: Zones.Zone?,
	fade: number
)
	y = Look.words(sheet, x, y, w, s, "How you died", { size = 46, bold = true, fade = fade }) + px(8, s)
	y = fact(
		sheet,
		x,
		y,
		w,
		s,
		"Killed by",
		if tale.level then `{tale.name}, level {tale.level}` else tale.name,
		fade
	)
	y = fact(sheet, x, y, w, s, "Weapon", tale.weapon or "Bare hands", fade)
	y = fact(sheet, x, y, w, s, "Distance", ResultLayout.metres(tale.metres), fade)
	if zone then
		y = fact(sheet, x, y, w, s, "Last hit", Zones.name[zone], fade)
	end
	y += px(34, s)
	figure(sheet, x, y, s, tale.you, fade)
	local side = px(4 * FIGURE + 28, s)
	y += px(1.3 * FIGURE, s)
	local mine, theirs = times(tale.you), times(tale.them)
	y = Look.words(
		sheet,
		x + side,
		y,
		w - side,
		s,
		`They hit you {mine or "once"}`,
		{ bold = true, fade = fade }
	)
	local how: Look.Words = { colour = Look.dim, fade = fade }
	y = Look.words(
		sheet,
		x + side,
		y + px(6, s),
		w - side,
		s,
		if theirs then `You hit them {theirs}` else "You never hit them",
		how
	)
	if tale.others > 0 then
		local others = if tale.others == 1 then "1 hit" else `{tale.others} hits`
		Look.words(sheet, x + side, y + px(6, s), w - side, s, `{others} by others`, how)
	end
end

local function you(sheet: Sheet.Sheet, view: View, s: number, result: Result, fade: number)
	local out, death = result.outcome == "extracted", view.death
	local tale = if death then death.tale else nil
	title(
		sheet,
		view,
		s,
		result.exit or result.place or "",
		if out
			then (if result.through then "RUN THROUGH" else "SURVIVED")
			elseif result.outcome == "missing" then ResultLayout.missing(result)
			elseif tale then "KILLED"
			else "DIED",
		fade
	)
	if fade >= 1 then
		return
	end
	local w, top = px(SIDE, s), px(330, s)
	local left, right = px(EDGE, s), view.width - px(EDGE, s) - w
	local y = Look.words(sheet, left, top, w, s, view.name or "You", { size = 46, bold = true, fade = fade })
	y += px(8, s)
	local standing = result.standing
	if result.practice then
		y = Look.words(sheet, left, y, w, s, "Practice raid", { colour = Look.dim, fade = fade }) + px(24, s)
		y = fact(sheet, left, y, w, s, "Your gear", "As it was before", fade)
		y = fact(sheet, left, y, w, s, "Experience", "Doesn't count", fade)
	elseif standing then
		y = Look.words(sheet, left, y, w, s, "Drifter run", { colour = Look.dim, fade = fade }) + px(24, s)
		local words = `{Standing.word(standing)} ({Standing.show(standing)})`
		y = fact(sheet, left, y, w, s, "The drifters", words, fade)
		if not out then
			y = fact(sheet, left, y, w, s, "Your own gear", "Safe at home", fade)
		end
	else
		y = level(sheet, left, y, w, s, view.xp) + px(24, s)
		y = fact(sheet, left, y, w, s, "Experience", `+{Sheet.number(view.gained)}`, fade)
	end
	local under = y -- where the left side goes on
	local rows = {
		{ "Time", Sheet.clock(math.floor(result.time)) },
		{ "Players killed", tostring(result.players) },
		{ "Enemies killed", tostring(result.enemies) },
	}
	local x = right
	if tale then
		-- The raid goes under your name: this side belongs to whoever did it.
		killer(sheet, right, top, w, s, tale, death and death.zone, fade)
		x = left
	else
		if out then
			local word = if result.practice then "Found" else "Brought out"
			table.insert(rows, { word, `{Sheet.number(result.found)} Marks` })
		elseif death and death.reason ~= "" then
			table.insert(rows, 1, { "How you died", death.reason })
		end
		y = Look.words(sheet, right, top, w, s, "The raid", { size = 46, bold = true, fade = fade })
			+ px(8, s)
	end
	for _, row in rows do
		y = fact(sheet, x, y, w, s, row[1], row[2], fade)
	end
	if result.through and not result.practice then
		local early = `You left in under {Levels.THROUGH // 60} minutes without a real fight. You keep everything, but `
			.. "you can't sell it on the market, and you learn less."
		local at = y + px(20, s)
		for _, line in Look.lines(early, w, Look.body, s) do
			at = Look.words(sheet, x, at, w, s, line, { colour = Look.dim, fade = fade }) + px(4, s)
		end
	end
	if x == left then
		under = y
	end
	local squad = result.squad or {}
	if #squad > 0 then
		y = Look.words(sheet, left, under + px(26, s), w, s, "Your squad", {
			size = Look.head,
			bold = true,
			fade = fade,
		}) + px(4, s)
		for _, mate in squad do
			local word, colour = Fate.word(mate.how)
			y = fact(sheet, left, y, w, s, mate.name, word, fade, colour)
		end
	end
end

type Column = { name: string, w: number, right: boolean?, pictures: { string }? } -- "" for none

-- A list with a line of names on top. Cells of a row that begin with a dash are dim.
local function list(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	columns: { Column },
	rows: { { string } },
	high: number?
): number
	local whole = 0
	for _, column in columns do
		whole += column.w
	end
	-- Closer together on a narrow screen.
	local wide = s * math.min(1, (view.width - px(40, s)) / (whole * s))
	local left, line = math.floor((view.width - whole * wide) / 2), px(high or ROW, s)
	local y = px(HEAD, s)
	local pad = px(18, s)
	local function put(cells: { string }, at: number, head: boolean, row: number?)
		local x = left
		for i, column in columns do
			local size = if head then Look.small else Look.body
			local seen = if column.pictures and not head then px(SEEN, wide) else 0
			local picture = if column.pictures and row then column.pictures[row] else ""
			if picture ~= "" then
				table.insert(
					sheet,
					{
						x = x + pad,
						y = at + px(3, s),
						w = seen - px(12, s),
						h = line - px(6, s),
						picture = picture,
					} :: Sheet.Element
				)
			end
			Look.words(
				sheet,
				x + pad + seen,
				at + math.floor((line - size * s * 1.2) / 2),
				px(column.w, wide) - pad * 2 - seen,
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
		put(cells, y, false, i)
		y += line
	end
	return y
end

local named: { [string]: string } = {}
for _, def in Items.list do
	named[def.name] = named[def.name] or def.id
end

-- The picture of what somebody was killed with. Nothing for what isn't an item.
function ResultLayout.picture(weapon: string?): string
	return if weapon then named[weapon] or "" else ""
end

local function kills(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local all = result.kills or {}
	local who = {}
	for _, count in { { result.players, "player" }, { result.enemies, "enemy" } } :: { any } do
		if count[1] > 0 then
			local many = if count[2] == "enemy" then "enemies" else "players"
			table.insert(who, `{count[1]} {if count[1] == 1 then count[2] else many}`)
		end
	end
	title(sheet, view, s, table.concat(who, ", "), "KILLS", 0)
	local space = view.height - px(HEAD + FOOT + 30, s)
	local high = if space // px(TALL, s) - 1 >= #all then TALL else ROW
	local room = space // px(high, s) - 1
	local most = if #all > room then room - 1 else #all
	local rows: { { string } }, pictures: { string } = {}, {}
	for i = 1, most do
		local kill = all[i]
		table.insert(pictures, ResultLayout.picture(kill.weapon))
		local cells: { string } = {
			tostring(i),
			Sheet.clock(math.floor(kill.at)),
			Kills.short(kill.name),
			if kill.weapon then kill.weapon else "-",
			if kill.zone then Zones.name[kill.zone] else "-",
			if kill.metres then `{kill.metres} m` else "-",
			if kill.xp > 0 then `+{Sheet.number(kill.xp)}` else "-",
		}
		table.insert(rows, cells)
	end
	local y = list(sheet, view, s, {
		{ name = "#", w = 80 },
		{ name = "Time", w = 120 },
		{ name = "Name", w = 340 },
		{ name = "Weapon", w = 540, pictures = pictures },
		{ name = "Hit", w = 180 },
		{ name = "Distance", w = 150, right = true },
		{ name = "Experience", w = 190, right = true },
	}, rows, high)
	if most < #all then
		Look.words(sheet, 0, y + px(14, s), view.width, s, `and {#all - most} more`, {
			colour = Look.dim,
			align = "middle",
		})
	end
end

-- What got better, one list under the other, those that grew the most first. What
-- is new in a bar is brighter.
type List = { name: string, gains: { Growth.Gain } }
local function grown(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	lists: { List },
	bottom: number,
	share: number
)
	local line, head = px(GROWS, s), px(50, s)
	for i, one in lists do
		if #one.gains == 0 then
			continue
		end
		-- Those that come after it need room for a line too.
		local after = 0
		for j = i + 1, #lists do
			after += if #lists[j].gains > 0 then head + line else 0
		end
		local room = math.max(0, (bottom - after - y - head) // line)
		if room == 0 then
			return
		end
		Look.heading(sheet, x, y, w, s, one.name, if #one.gains > room then tostring(#one.gains) else nil)
		y += head
		for j = 1, math.min(room, #one.gains) do
			local gain = one.gains[j]
			Look.meter(sheet, x, y, w, s, gain.name, gain.value, gain.from, Look.dim, {
				share = gain.from + (gain.to - gain.from) * share,
				colour = if gain.up then Look.good else Look.bone,
			})
			y += line
		end
	end
end

-- What the next level brings: who has more then, and the best of it to look at.
local function opens(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, next: Ahead.Next): number
	y = Look.words(sheet, x, y, w, s, `At level {next.level}`, { size = 46, bold = true }) + px(14, s)
	local size, gap = px(WHO, s), px(8, s)
	for i, one in next.opens do
		if i > 2 then
			break
		end
		local trader = nil
		for _, each in People.list do
			trader = if each.id == one.trader then each else trader
		end
		local box: any = { x = x, y = y, w = size, h = size, fill = Look.cell, line = Look.line }
		table.insert(sheet, box)
		local picture: any = { x = x + 1, y = y + 1, w = size - 2, h = size - 2 }
		picture.picture = if trader then `trader_{trader.id}` else "marks"
		picture.pad = if trader then nil else 0.14
		table.insert(sheet, picture)
		local left, room = x + size + px(16, s), w - size - px(16, s)
		local name = if trader then `More from {(string.gsub(trader.name, "^The ", "the "))}` else "Market"
		local traded = if trader and one.level then trader.traded[one.level] else nil
		Look.words(sheet, left, y + px(10, s), room, s, name, { bold = true, size = Look.head })
		Look.words(
			sheet,
			left,
			y + px(46, s),
			room,
			s,
			if trader == nil
				then "Buy from players and sell to them"
				elseif traded and traded > 0 then `Once you have traded {Sheet.number(traded)} Marks`
				else trader.role,
			{ size = Look.small, colour = Look.dim }
		)
		y += size + gap
		if trader and one.level and #next.opens == 1 then
			local goods = PeopleLayout.from(trader.id, one.level)
			local each, high = (w - gap * 2) // 3, px(GOODS, s)
			for j = 1, math.min(3, #goods) do
				local def = Items.get(goods[j])
				if def then
					Look.tile(sheet, x + (j - 1) * (each + gap), y, each, high, s, {
						picture = def.id,
						gun = if def.gun then Shown.new(def.id) else nil,
						sort = LootRoll.sort(def),
						name = def.short or def.name,
					})
				end
			end
			y += if #goods > 0 then high + gap else 0
		end
	end
	return y
end

-- Your soldier stays where they were. On their left what the raid was worth and the
-- bar it fills, on their right what that leads to.
local function experience(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local time = if result.outcome == "extracted" then result.time else nil
	local gains = Kills.gains(result.kills or {}, time, result.found, view.gained, result.new)
	local sum = 0
	for _, gain in gains do
		sum += gain.xp
	end
	local share = if view.turned then math.clamp((view.turned - 0.3) / COUNTS, 0, 1) else 1
	share = 1 - (1 - share) ^ 3
	title(sheet, view, s, "Experience", `+{Sheet.number(math.floor(sum * share))}`, 0)
	local w, top = px(SIDE, s), px(330, s)
	local left, right = px(EDGE, s), view.width - px(EDGE, s) - w
	-- The bar runs from where you were to where you are.
	local before = math.max(0, view.xp - sum)
	local xp = math.floor(before + (view.xp - before) * share)
	local now = Levels.of(xp)
	local most = now.needed == 0
	Look.words(sheet, left, top, w, s, `Level {now.level}`, { size = 46, bold = true })
	if now.level > Levels.of(before).level then
		Look.words(sheet, left, top + px(16, s), w, s, "Level up", {
			size = Look.head,
			bold = true,
			colour = Look.good,
			align = "right",
		})
	end
	local y = top + px(64, s)
	y = Look.meter(
		sheet,
		left,
		y,
		w,
		s,
		"Experience",
		if most then "Highest" else `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`,
		if most then 1 else now.into / now.needed,
		Look.bone
	) + px(22, s)
	for _, gain in gains do
		local middle = y + math.floor((px(ROW, s) - Look.small * s * 1.2) / 2) + px(3, s)
		if gain.note ~= "" then
			local to = w - px(120, s)
			Look.words(sheet, left, middle, to, s, gain.note, {
				size = Look.small,
				colour = Look.dim,
				align = "right",
			})
		end
		y = fact(sheet, left, y, w, s, gain.text, `+{Sheet.number(gain.xp)}`, 0)
	end
	local next, bottom = Ahead.after(Levels.of(view.xp).level), view.height - px(FOOT + 10, s)
	local got = view.grown
	if got then
		local lists = { { name = "Guns", gains = got.guns }, { name = "Quests", gains = got.quests } }
		grown(sheet, left, y + px(30, s), w, s, lists, bottom, share)
	end
	y = top
	if next then
		y = opens(sheet, right, y, w, s, next) + px(22, s)
	end
	if got then
		grown(sheet, right, y, w, s, { { name = "Skills", gains = got.skills } }, bottom, share)
	end
end

-- One thing with its worth under it.
local function thing(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	size: number,
	s: number,
	find: Haul.Find,
	fade: number,
	new: boolean?
)
	local def, strip = Items.get(find.id), px(WORTH, s)
	Look.tile(sheet, x, y, size, size, s, {
		picture = find.id,
		gun = Shown.text(find.id, find.look),
		sort = if def then LootRoll.sort(def) else "other",
		name = if def then def.name else find.id,
		apart = true,
		note = if find.count > 1 then `× {Sheet.number(find.count)}` else nil,
		fade = fade,
	})
	table.insert(
		sheet,
		{
			x = x + 1,
			y = y + size,
			w = size - 1,
			h = strip,
			fill = Look.panel,
			fade = 0.1 + 0.9 * fade,
			line = Look.line,
		} :: any
	)
	if new then
		local w, h = Look.width("New", Look.small, s) + px(12, s), px(24, s)
		local box = { x = x + 1, y = y + size - h, w = w, h = h, fill = Look.back, fade = 0.2 + 0.8 * fade }
		table.insert(sheet, box :: any)
		Look.words(sheet, x + px(6, s), y + size - h, w, s, "New", {
			size = Look.small,
			colour = Look.amber,
			bold = true,
			fade = fade,
		})
	end
	local free = find.worth == 0
	local under = y + size + math.floor((strip - Look.body * s * 1.2) / 2)
	Look.words(sheet, x, under, size, s, if free then "Free" else Sheet.number(find.worth), {
		colour = if free then Look.dim else nil,
		bold = not free,
		align = "middle",
		fade = fade,
	})
end

local function more(sheet: Sheet.Sheet, x: number, y: number, size: number, s: number, count: number)
	local at = y + (size + px(WORTH - Look.body * 1.2, s)) // 2
	Look.words(sheet, x, at, size, s, `and {count} more`, { colour = Look.dim, align = "middle" })
end

local function haul(sheet: Sheet.Sheet, view: View, s: number, result: Result)
	local all, new = result.haul, result.new or {}
	local small = "Found and brought out"
	if #new > 0 then
		small ..= if #new == 1 then ", one thing for the first time" else `, {#new} things for the first time`
	end
	local tile, gap, strip = px(TILE, s), px(GAP, s), px(WORTH, s)
	local high = tile + strip
	local lines = math.max(1, (view.height - px(HEAD + FOOT, s) + gap) // (high + gap))
	local each = math.clamp((view.width - px(40, s) + gap) // (tile + gap), 1, EACH_ROW)
	local room = lines * each
	local most = if #all > room then room - 1 else #all -- the last place says how many more
	local count, last = ResultLayout.shown(view.turned, most)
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
			more(sheet, x, y, tile, s, #all - most)
			break
		end
		thing(
			sheet,
			x,
			y,
			tile,
			s,
			all[i],
			if i == count then 1 - last else 0,
			table.find(new, all[i].id) ~= nil
		)
	end
end

type Group = { name: string, note: string?, finds: { Haul.Find } }

-- Things under a name, `each` beside each other. Returns where it ends.
local function group(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	s: number,
	of: Group,
	each: number,
	lines: number,
	size: number
): number
	local tile, gap = px(size, s), px(GAP, s)
	local high = tile + px(WORTH, s) + gap
	y = Look.heading(sheet, x, y, each * (tile + gap) - gap, s, of.name, of.note) + px(8, s)
	local room = lines * each
	local most = if #of.finds > room then room - 1 else #of.finds
	for i = 1, math.min(#of.finds, room) do
		local atX, atY = x + (i - 1) % each * (tile + gap), y + (i - 1) // each * high
		if i > most then
			more(sheet, atX, atY, tile, s, #of.finds - most)
		else
			thing(sheet, atX, atY, tile, s, of.finds[i], 0)
		end
	end
	return y + math.min(lines, math.ceil(#of.finds / each)) * high
end

-- What is gone on the left, and what isn't lost for good beside it.
local function loss(sheet: Sheet.Sheet, view: View, s: number, all: Haul.Loss)
	local worth = Haul.worth(all.gone)
	title(
		sheet,
		view,
		s,
		"What you lost",
		if #all.gone == 0
			then "NOTHING"
			elseif worth == 0 then "ONLY FREE GEAR"
			else `{Sheet.number(worth)} MARKS`,
		0
	)
	local safe: { Group } = {}
	if #all.insured > 0 then
		table.insert(
			safe,
			{ name = "Insured", note = "Comes back unless somebody takes it", finds = all.insured }
		)
	end
	if #all.kept > 0 then
		table.insert(safe, { name = "Kept", note = "Safe at home", finds = all.kept })
	end
	-- As big as they can be with everything still there.
	local size = LARGE
	local step, high = 0, 0
	local top, between = px(HEAD, s), px(NEXT, s)
	local columns, beside, each = 0, 0, 0
	local function lines(groups: number): number
		return math.max(groups, (view.height - top - px(FOOT, s) - groups * px(NEXT, s)) // high)
	end
	while true do
		step, high = px(size, s) + px(GAP, s), px(size, s) + px(WORTH, s) + px(GAP, s)
		columns = (view.width - px(EDGE, s) * 2 - between) // step
		if size <= SMALL then
			columns = math.max(7, (view.width - px(EDGE, s) - between) // step)
		end
		beside = if #safe == 0 then 0 elseif columns > 9 then 4 else 3
		each = math.clamp(
			#all.gone,
			math.min(4, columns - beside),
			math.max(1, math.min(columns - beside, WIDE))
		)
		local rows = 0
		for _, of in safe do
			rows += math.ceil(#of.finds / math.max(1, beside))
		end
		if
			size <= SMALL
			or columns - beside >= 4 and #all.gone <= each * lines(1) and rows <= lines(#safe)
		then
			break
		end
		size -= 8
	end
	-- Lines of about the same length, not one with a single thing in it.
	each = math.max(math.min(4, each), math.ceil(#all.gone / math.max(1, math.ceil(#all.gone / each))))
	local whole = (if #all.gone > 0 then each * step else 0)
		+ (if #all.gone > 0 and #safe > 0 then between else 0)
		+ beside * step
		- px(GAP, s)
	local x = (view.width - whole) // 2
	if #all.gone > 0 then
		group(sheet, x, top, s, { name = "Lost", finds = all.gone }, each, lines(1), size)
		x += each * step + between
	end
	local left, y = lines(#safe), top
	for i, of in safe do
		-- The first may take all that the second doesn't need, but half of it at least.
		local other = safe[i + 1]
		local needs = if other then math.ceil(#other.finds / beside) else 0
		local mine = if other then math.max(left - needs, math.ceil(left / 2)) else left
		mine = math.min(mine, math.ceil(#of.finds / beside))
		y = group(sheet, x, y, s, of, beside, mine, size) + px(14, s)
		left -= mine
	end
end

-- That it goes back by itself, which nobody has to be told before it gets short.
function ResultLayout.left(left: number): string?
	local seconds = math.max(0, math.ceil(left))
	return if seconds <= 30 then `Back by itself in {seconds}` else nil
end

-- The way on in the middle, as wide as in Tarkov, and quieter things beside it.
local function foot(sheet: Sheet.Sheet, view: View, s: number, result: Result, page: number, pages: number)
	local w, h = px(380, s), px(68, s)
	local x, y = math.floor((view.width - w) / 2), view.height - px(110, s)
	local key = string.match(Look.named("[F]"), "^%[(.+)%]$") or "F"
	Look.button(sheet, x, y, w, h, s, {
		text = if page < pages then "NEXT" else "MAIN MENU",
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
		Look.prompt(sheet, x - px(110, s), line, s, "[Q]  Back", nil, true, { name = "back" })
	end
	if result.mates > 0 then
		Look.prompt(
			sheet,
			x + w + px(200, s),
			line,
			s,
			"[R]  Watch your squad",
			nil,
			true,
			{ name = "watch" }
		)
	end
	local left = ResultLayout.left(result.backAt - view.now)
	if left then
		local room = px(420, s)
		Look.words(sheet, view.width - px(EDGE, s) - room, line + px(5, s), room, s, left, {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
	end
end

-- `open` is how much of the place behind it is there, `shown` how much of the words.
function ResultLayout.draw(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	result: Result,
	open: number,
	shown: number
)
	local pages = ResultLayout.pages(result, view.gained)
	local page = math.clamp(view.page or 1, 1, #pages)
	local width, height = view.width, view.height
	local kind = pages[page]
	dark(sheet, 0, width, height, if ResultLayout.stands(kind) then open else 0.13 * open)
	if shown <= 0 then
		return
	end
	if ResultLayout.stands(kind) then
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
	end
	if kind == "you" then
		you(sheet, view, s, result, 1 - shown)
	elseif kind == "kills" then
		kills(sheet, view, s, result)
	elseif kind == "experience" then
		experience(sheet, view, s, result)
	elseif kind == "loss" and result.loss then
		loss(sheet, view, s, result.loss)
	else
		haul(sheet, view, s, result)
	end
	if shown >= 1 then
		foot(sheet, view, s, result, page, #pages)
	end
end

return ResultLayout
