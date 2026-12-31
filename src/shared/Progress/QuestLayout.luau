--!strict
-- The quest page of the lobby: on the left a table of all quests with filters over
-- it and the daily ones under it, on the right the chosen one with its goals and
-- what it pays, and where it leads on a piece of the map. The trader who gives it looks out of a small frame there: the page
-- has a hole, and behind it they stand for real (Menu/Set).
local Charts = require("../Map/Charts")
local Daily = require("./Daily")
local Extracts = require("../Raid/Extracts")
local Gunsmith = require("../Gunsmith")
local Here = require("../Map/Here")
local Items = require("../Items")
local Levels = require("./Levels")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local MapPiece = require("../Menu/MapPiece")
local Orders = require("./Orders")
local Page = require("../Menu/Page")
local Quests = require("./Quests")
local Set = require("../Menu/Set")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")
local Spots = require("./Spots")
local Style = require("../Menu/Style")
local Traders = require("../Traders")
local Zones = require("./Zones")

export type Filter = "all" | "active" | "open" | "done"

export type View = {
	width: number,
	height: number,
	unix: number,
	progress: Quests.Progress?,
	stash: Items.Item?,
	more: number?, -- what the hideout adds to the Marks
	filter: Filter,
	trader: Quests.Trader?, -- only their quests are in the table
	chosen: string?, -- quest id
	scroll: number,
	gun: string?, -- the uid of the gun picked for an order
	sure: boolean?, -- they were asked whether it should go
	chart: Charts.Chart?, -- the map of what is outside
	news: { string },
	notes: { [string]: string }?, -- for the bar
}

-- Where the table is, and how far it can be scrolled.
export type Table = { x: number, y: number, w: number, h: number, most: number }

local QuestLayout = {}

local FILTERS: { { id: Filter, name: string } } = {
	{ id = "all", name = "All" },
	{ id = "active", name = "Active" },
	{ id = "open", name = "Available" },
	{ id = "done", name = "Finished" },
}
QuestLayout.filters = FILTERS

local TRADERS: { { id: Quests.Trader, name: string } } = {
	{ id = "quartermaster", name = "Quartermaster" },
	{ id = "ilse", name = "Doc Ilse" },
	{ id = "tinker", name = "Tinker" },
	{ id = "broker", name = "Broker" },
}
QuestLayout.traders = TRADERS

local ORDER: { [Quests.Status]: number } = { ready = 1, active = 2, open = 3, locked = 4, done = 5 }
local STATUS: { [Quests.Status]: string } = {
	ready = "Goals done",
	active = "Active",
	open = "Available",
	locked = "Locked",
	done = "Finished",
}
local EMPTY: { [Filter]: string } = {
	all = "No quests here.",
	active = "No active quests. Pick one under Available.",
	open = "Nothing to take right now. New ones come with your level.",
	done = "No finished quests yet.",
}

-- At 1080 high: the right part, and the frame for the trader's face at its left
-- end. The table takes what is left of the screen, up to its edges.
local RIGHT, BETWEEN = 740, 38
local FACE = { y = 84, w = 200, h = 192 }
local ROW = 50
local NARROW = 1070 -- the table on a screen 1920 wide
-- What is more than that goes to the quest's name and its place.
local COLUMNS = {
	{ x = 12, w = 196, name = "Trader", before = 0, more = 0 },
	{ x = 216, w = 278, name = "Quest", before = 0, more = 0.4 },
	{ x = 504, w = 178, name = "Place", before = 0.4, more = 0.3 },
	{ x = 692, w = 212, name = "Progress", before = 0.7, more = 0.3 },
	{ x = 928, w = 116, name = "Status", before = 1, more = 0 },
}

local function statusColour(status: Quests.Status): Style.Colour
	return if status == "ready"
		then Look.amber
		elseif status == "done" then Look.good
		elseif status == "locked" then Look.dim
		else Look.text
end

local function traderName(id: Quests.Trader): string
	for _, trader in TRADERS do
		if trader.id == id then
			return trader.name
		end
	end
	return id
end

local function fits(filter: Filter, status: Quests.Status): boolean
	return filter == "all" or status == filter or (filter == "active" and status == "ready")
end

-- What is in the table: those that need something from you first.
function QuestLayout.list(progress: Quests.Progress, filter: Filter, trader: Quests.Trader?): { Quests.Quest }
	local list: { Quests.Quest }, place: { [string]: number } = {}, {}
	for _, one in TRADERS do
		if trader == nil or trader == one.id then
			for i, quest in Quests.offered(one.id) do
				local status = Quests.status(progress, quest)
				if fits(filter, status) then
					table.insert(list, quest)
					place[quest.id] = ORDER[status] * 1e6 + quest.level * 1e3 + i
				end
			end
		end
	end
	table.sort(list, function(a: Quests.Quest, b: Quests.Quest): boolean
		return if place[a.id] == place[b.id] then a.id < b.id else place[a.id] < place[b.id]
	end)
	return list
end

-- Today's and this week's, and yesterday's while they can still be finished.
function QuestLayout.daily(progress: Quests.Progress, unix: number): { Quests.Quest }
	local list = Daily.offered(unix)
	local today: { [string]: boolean } = {}
	for _, quest in list do
		today[quest.id] = true
	end
	for _, quest in Quests.running(progress) do
		if not today[quest.id] and Daily.get(quest.id) then
			table.insert(list, quest)
		end
	end
	return list
end

local function ids(list: { Quests.Quest }): { string }
	local all = {}
	for i, quest in list do
		all[i] = quest.id
	end
	return all
end

-- The quest that is shown: the chosen one, or the first of the table.
function QuestLayout.shown(
	progress: Quests.Progress,
	filter: Filter,
	trader: Quests.Trader?,
	chosen: string?,
	unix: number
): Quests.Quest?
	local quest = if chosen then Quests.get(chosen) else nil
	if quest and Daily.get(quest.id) and not table.find(ids(QuestLayout.daily(progress, unix)), quest.id) then
		quest = nil -- it ran out while they looked at it
	end
	return quest
		or QuestLayout.list(progress, filter, trader)[1]
		or QuestLayout.list(progress, "all", trader)[1]
		or QuestLayout.daily(progress, unix)[1]
end

-- How the camera has to look for the trader to fill their frame. `panX` and `panY`
-- are how far the page is moved on a screen that is smaller than it.
function QuestLayout.shot(
	width: number,
	height: number,
	pageWidth: number?,
	pageHeight: number?,
	panX: number?,
	panY: number?
): Set.Shot
	local w, h = pageWidth or width, pageHeight or height
	local s = math.min(w / 1920, h / 1080)
	local x = w - (Look.EDGE + RIGHT - FACE.w / 2) * s - (panX or 0)
	local y = FACE.y * s - (panY or 0)
	return Set.portrait(x / width, y / height, (y + FACE.h * s) / height, width / height)
end

-- One part of the page, at scale `s`.
type Column = { x: number, y: number, w: number, bottom: number, s: number }

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

-- Where a column of the table is when the table is `w` wide, and how wide it is.
local function column(index: number, w: number, s: number): (number, number)
	local one = COLUMNS[index]
	local extra = math.max(0, w / s - NARROW)
	return px(one.x + one.before * extra, s), px(one.w + one.more * extra, s)
end

local function add(sheet: Sheet.Sheet, element: any)
	table.insert(sheet, element :: Sheet.Element)
end

-- One line in the middle of a height, with smaller letters if it is too long.
local function word(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number,
	text: string,
	how: Look.Words?
)
	local words: Look.Words = if how then table.clone(how) else {}
	local size = words.size or Look.body
	words.size = math.min(size, size * w / math.max(1, Look.width(text, size, s)))
	Page.word(sheet, x, y, w, h, s, text, words)
end

local function bar(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	s: number,
	share: number,
	colour: Style.Colour
)
	local thick = math.max(3, px(6, s))
	Sheet.box(sheet, x, y, w, thick, Look.line, 0.3)
	if share > 0 then
		Sheet.box(sheet, x, y, w * math.min(1, share), thick, colour)
	end
end

local function face(
	sheet: Sheet.Sheet,
	trader: Quests.Trader,
	x: number,
	y: number,
	size: number,
	fade: number?
)
	add(sheet, { x = x, y = y, w = size, h = size, picture = `trader_{trader}`, fade = fade })
end

-- A box with a tick in it once something is done.
local function tick(sheet: Sheet.Sheet, x: number, y: number, size: number, done: boolean)
	add(sheet, {
		x = x,
		y = y,
		w = size,
		h = size,
		fill = if done then Look.good else Look.panel,
		line = if done then Look.good else Look.dim,
	})
	if done then
		local thick = math.max(2, math.floor(size * 0.13))
		local function stroke(cx: number, cy: number, long: number, turn: number)
			add(sheet, {
				x = x + cx * size - long * size / 2,
				y = y + cy * size - thick / 2,
				w = long * size,
				h = thick,
				fill = Look.ink,
				turn = turn,
			})
		end
		stroke(0.32, 0.6, 0.3, 45)
		stroke(0.59, 0.5, 0.58, -50)
	end
end

local function percent(share: number): string
	return `{math.floor(share * 100)}%`
end

-- What still keeps you from a quest, short.
local function missing(progress: Quests.Progress, quest: Quests.Quest): string
	if Quests.level(progress) < quest.level then
		return `Needs level {quest.level}`
	end
	local before = Quests.before(progress, quest)[1]
	return if before then `After {before.name}` else STATUS.locked
end

local function filters(sheet: Sheet.Sheet, view: View, progress: Quests.Progress, at: Column): number
	local s = at.s
	local tabs: { Page.Tab }, active = {}, 1
	for i, filter in FILTERS do
		local count = #QuestLayout.list(progress, filter.id, view.trader)
		tabs[i] = { text = `{filter.name}   {count}`, action = { name = "filter", arg = filter.id } }
		active = if filter.id == view.filter then i else active
	end
	local y = Page.tabs(sheet, at.x, at.y, at.w, s, tabs, active) + px(8, s)
	-- Whose quests: everybody's, or one of the four.
	local gap, h = px(8, s), px(52, s)
	local each = (at.w + gap) // (#TRADERS + 1) - gap
	local function chip(place: number, trader: { id: Quests.Trader, name: string }?)
		local x = at.x + place * (each + gap)
		local on = view.trader == (trader and trader.id)
		Look.choice(sheet, x, y, each, h, s, on, { name = "trader", arg = trader and trader.id })
		local inset = px(18, s)
		if trader then
			local size = h - px(8, s)
			face(sheet, trader.id, x + px(9, s), y + px(4, s), size)
			inset = px(9, s) + size + px(9, s)
			for _, quest in QuestLayout.list(progress, "active", trader.id) do
				if Quests.status(progress, quest) == "ready" then
					local dot = math.max(5, px(9, s))
					Sheet.box(sheet, x + each - dot - px(7, s), y + px(7, s), dot, dot, Look.amber)
					break
				end
			end
		end
		word(
			sheet,
			x + inset,
			y,
			each - inset - px(14, s),
			h,
			s,
			if trader then trader.name else "All traders",
			{ size = 22, bold = on }
		)
	end
	chip(0, nil)
	for i, trader in TRADERS do
		chip(i, trader)
	end
	return y + h
end

-- One quest across the table.
local function row(
	sheet: Sheet.Sheet,
	progress: Quests.Progress,
	quest: Quests.Quest,
	on: boolean,
	odd: boolean,
	x: number,
	y: number,
	w: number,
	s: number,
	within: { top: number, bottom: number }
)
	local h = px(ROW, s)
	local status = Quests.status(progress, quest)
	local quiet = status == "locked" or status == "done"
	local colour = if quiet and not on then Look.dim else Look.text
	add(sheet, {
		x = x,
		y = y,
		w = w,
		h = h,
		fill = if on then Look.line elseif odd then Look.panel else Look.back,
		fade = if on then 0.25 else nil,
		over = if on then nil else Look.cell,
		action = { name = "choose", arg = quest.id },
		within = within,
	})
	Sheet.box(sheet, x, y + h - 1, w, 1, Look.line, 0.6)
	if on or status == "ready" then
		Sheet.box(sheet, x, y, px(5, s), h - 1, if on then Look.bone else Look.amber)
	end
	local function cell(index: number, text: string, how: Look.Words?, from: number?, room: number?)
		local from_, wide = column(index, w + px(16, s), s)
		local inset = from or 0
		word(sheet, x + from_ + px(inset, s), y, (room or wide) - px(inset, s), h, s, text, how)
	end
	local size = ROW - 10
	face(
		sheet,
		quest.trader,
		x + px(COLUMNS[1].x, s),
		y + px(5, s),
		px(size, s),
		if quiet and not on then 0.45 else nil
	)
	cell(1, traderName(quest.trader), { size = Look.small, colour = colour }, size + 10)
	cell(2, quest.name, { colour = colour, bold = not quiet })
	cell(3, Quests.where(quest), { size = Look.small, colour = colour })
	if status == "locked" then
		-- What it needs stands where the bar would be, up to the end.
		local first = column(4, w + px(16, s), s)
		local last, lastW = column(5, w + px(16, s), s)
		local room = last + lastW - first
		cell(4, missing(progress, quest), { size = Look.small, colour = Look.dim }, 0, room)
		return
	end
	local share = Quests.share(progress, quest)
	local barX, barW = column(4, w + px(16, s), s)
	barW -= px(66, s)
	local full = share >= 1
	bar(sheet, x + barX, y + (h - px(6, s)) // 2, barW, s, share, if full then Look.good else Look.bone)
	cell(4, percent(share), { size = Look.small, colour = colour, align = "right" }, barW / s)
	cell(5, STATUS[status], { size = Look.small, colour = statusColour(status), bold = status == "ready" })
end

local function quests(
	sheet: Sheet.Sheet,
	view: View,
	progress: Quests.Progress,
	shown: Quests.Quest?,
	at: Column
): Table
	local s = at.s
	local list = QuestLayout.list(progress, view.filter, view.trader)
	local head, h = px(36, s), px(ROW, s)
	local top = at.y + head
	local window = at.bottom - top
	local most = math.max(0, #list * h - window)
	local scroll = math.clamp(view.scroll, 0, most)
	local w = at.w - px(16, s)
	for i, quest in list do
		local y = top + (i - 1) * h - math.floor(scroll)
		if y + h > top and y < at.bottom then
			local within = { top = top, bottom = at.bottom }
			row(sheet, progress, quest, quest == shown, i % 2 == 1, at.x, y, w, s, within)
		end
	end
	if #list == 0 then
		Look.words(sheet, at.x + px(12, s), top + px(14, s), w, s, EMPTY[view.filter], { colour = Look.dim })
	end
	-- Hides what is scrolled out of the table; the filters and daily ones come on top.
	Sheet.box(sheet, at.x, top - h, at.w, h, Look.back)
	Sheet.box(sheet, at.x, at.bottom, at.w, h, Look.back)
	for i, one in COLUMNS do
		local from, wide = column(i, at.w, s)
		word(sheet, at.x + from, at.y, wide, head, s, one.name, { size = Look.small, colour = Look.dim })
	end
	Sheet.box(sheet, at.x, top - 1, at.w, 1, Look.line)
	Look.scroll(sheet, at.x + at.w - px(7, s), top, window, s, #list * h, scroll)
	return { x = at.x, y = top, w = at.w, h = window, most = most }
end

local function weekly(quest: Quests.Quest): boolean
	return string.sub(quest.id, 1, 4) == "week"
end

-- How long a daily quest is there. Yesterday's can be finished until today's go too.
local function left(quest: Quests.Quest, unix: number): string
	local day, week = Daily.left(unix)
	for _, one in Daily.offered(unix) do
		if one.id == quest.id and weekly(one) then
			return `{Page.time(week)} left`
		end
	end
	return `{Page.time(day)} left`
end

local CARD, ACROSS = 124, 4

local function dailyHeight(list: { Quests.Quest }, s: number): number
	return px(40, s) + math.ceil(#list / ACROSS) * px(CARD + 10, s) - px(10, s)
end

-- The daily ones have a place of their own under the table.
local function dailies(
	sheet: Sheet.Sheet,
	view: View,
	progress: Quests.Progress,
	list: { Quests.Quest },
	shown: Quests.Quest?,
	at: Column
)
	local s = at.s
	local day = Daily.left(view.unix)
	Look.heading(sheet, at.x, at.y, at.w, s, "Daily quests", `New ones in {Page.time(day)}`)
	local gap, h = px(10, s), px(CARD, s)
	local w = (at.w + gap) // ACROSS - gap
	for i, quest in list do
		local x = at.x + (i - 1) % ACROSS * (w + gap)
		local y = at.y + px(40, s) + (i - 1) // ACROSS * (h + gap)
		local status = Quests.status(progress, quest)
		local on = shown ~= nil and shown.id == quest.id
		local quiet = status == "locked" or status == "done"
		local pad = px(14, s)
		Look.choice(sheet, x, y, w, h, s, on, { name = "choose", arg = quest.id })
		if status == "ready" and not on then
			Sheet.box(sheet, x, y, px(5, s), h, Look.amber)
		end
		local size = px(52, s)
		face(sheet, quest.trader, x + pad, y + px(12, s), size, if quiet and not on then 0.45 else nil)
		local textX = x + pad + size + px(10, s)
		local room = x + w - textX - px(10, s)
		word(sheet, textX, y + px(10, s), room, px(30, s), s, quest.name, {
			bold = not quiet,
			colour = if quiet and not on then Look.dim else Look.text,
		})
		word(sheet, textX, y + px(38, s), room, px(28, s), s, left(quest, view.unix), {
			size = Look.small,
			colour = Look.dim,
		})
		local share = Quests.share(progress, quest)
		local text = if status == "locked" then missing(progress, quest) else STATUS[status]
		if weekly(quest) then
			text = `Weekly, {string.lower(text)}`
		end
		local under = y + px(76, s)
		word(sheet, x + pad, under, w - pad * 2 - px(60, s), px(26, s), s, text, {
			size = Look.small,
			colour = statusColour(status),
			bold = status == "ready",
		})
		if status ~= "locked" then
			word(sheet, x + w - pad - px(60, s), under, px(60, s), px(26, s), s, percent(share), {
				size = Look.small,
				align = "right",
				colour = if quiet then Look.dim else Look.text,
			})
			bar(
				sheet,
				x + pad,
				y + px(106, s),
				w - pad * 2,
				s,
				share,
				if share >= 1 then Look.good else Look.bone
			)
		end
	end
end

local function goals(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column, y: number): number
	local s = at.s
	local progress = view.progress :: Quests.Progress
	local taken = progress.quests[quest.id]
	local active = Quests.status(progress, quest) == "active"
	local size, box = px(60, s), px(30, s)
	for i, task in quest.tasks do
		local needed = Quests.needed(task)
		local count = if taken == nil
			then 0
			elseif taken.done then needed
			else math.min(taken.counts[i] or 0, needed)
		local full = count >= needed
		-- Something that is done at once needs no bar, and no picture less room.
		local item = if task.kind == "give"
				or task.kind == "place"
				or task.kind == "fetch"
				or task.kind == "build"
			then task.item
			else nil
		local bare = needed == 1 and item == nil
		local textH = if bare then px(36, s) else size - px(12, s)
		local x = at.x + box + px(16, s)
		local tall = textH
		if item then
			local def = Items.get(item)
			if def then
				Look.tile(
					sheet,
					x,
					y,
					size,
					size,
					s,
					{ picture = item, sort = LootRoll.sort(def), name = "" }
				)
				Look.lookup(sheet, x, y, size, size, item)
			end
			x += size + px(14, s)
			tall = size
		end
		tick(sheet, at.x, y + (tall - box) // 2, box, full)
		local w = at.x + at.w - x
		local value = `{Sheet.number(count)} / {Sheet.number(needed)}`
		local valueW = Look.width(value, Look.body, s) + px(12, s)
		-- What you could hand in of it now.
		local have = if active
				and not full
				and task.kind == "give"
				and view.stash
			then Quests.has(view.stash, task.item, task.found, task.any)
			else nil
		local room = w - valueW - px(12, s)
		local colour = if full then Look.dim else Look.text
		if have then
			word(sheet, x, y, room, px(28, s), s, Quests.words(task), { colour = colour })
			word(sheet, x, y + px(26, s), room, px(24, s), s, `{Sheet.number(have)} in your stash`, {
				size = Look.small,
				colour = Look.dim,
			})
		else
			local lines, letters = Look.name(Quests.words(task), room, Look.body * s)
			for l, line in lines do
				local high = textH // #lines
				word(
					sheet,
					x,
					y + (l - 1) * high,
					room,
					high,
					s,
					line,
					{ size = letters / s, colour = colour }
				)
			end
		end
		Page.word(sheet, x + w - valueW, y, valueW, textH, s, value, {
			bold = true,
			align = "right",
			colour = if full then Look.good else Look.text,
		})
		if bare then
			y += textH + px(10, s)
			continue
		end
		bar(sheet, x, y + size - px(6, s), w, s, count / needed, if full then Look.good else Look.bone)
		y += size + px(14, s)
	end
	return y
end

-- The gun of the stash that goes for an order: the picked one, or the cheapest.
local function going(view: View, quest: Quests.Quest): (Items.Item?, { Items.Item })
	local taken = (view.progress :: Quests.Progress).quests[quest.id]
	for i, task in quest.tasks do
		if
			task.kind == "build"
			and view.stash
			and taken
			and not taken.done
			and (taken.counts[i] or 0) < 1
		then
			local list = Orders.all(task, view.stash)
			for _, gun in list do
				if gun.uid == view.gun then
					return gun, list
				end
			end
			return list[1], list
		end
	end
	return nil, {}
end

-- What would do for an order, to pick from, and what is on the picked one.
local GUNS = 5
local function guns(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column, y: number): number
	local gun, list = going(view, quest)
	if gun == nil then
		return y
	end
	local s = at.s
	y = Look.heading(sheet, at.x, y, at.w, s, "From your stash", "It doesn't come back")
	local gap, h = px(10, s), px(84, s)
	local w = (at.w + gap) // GUNS - gap
	for i = 1, math.min(#list, GUNS) do
		local one = list[i]
		local def = Items.get(one.id)
		local x = at.x + (i - 1) * (w + gap)
		if def then
			Look.tile(sheet, x, y, w, h, s, {
				picture = one.id,
				gun = Shown.of(one),
				sort = LootRoll.sort(def),
				name = def.short,
			})
		end
		local on = one == gun
		add(sheet, {
			x = x,
			y = y,
			w = w,
			h = h,
			line = if on then Look.bone else nil,
			over = Look.bone, -- only a veil, or it would hide the gun
			fade = 0.86,
			action = { name = "gun", arg = one.uid },
		})
		if on then
			Sheet.box(sheet, x, y + h - px(5, s), w, px(5, s), Look.bone)
		end
	end
	y += h + px(10, s)
	local on: { string } = {}
	for _, spot in Gunsmith.spots(gun) do
		local def = spot.item and Items.get(spot.item.id)
		if def then
			table.insert(on, def.short)
		end
	end
	for i, line in Look.lines(`With {table.concat(on, ", ")}`, at.w, Look.small, s) do
		if i <= 2 then
			y = Look.words(sheet, at.x, y, at.w, s, line, { size = Look.small, colour = Look.dim })
		end
	end
	return y + px(16, s)
end

-- Things and Marks as tiles, then experience and trust as big numbers.
local function rewards(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column, y: number): number
	local s, reward = at.s, quest.reward
	-- First what is new on the shelves, once each: two traders can have the same.
	local opened: { string } = {}
	for _, open in Traders.opens(quest.id) do
		if not table.find(opened, open.item) then
			table.insert(opened, open.item)
		end
	end
	-- Many tiles are smaller, so that the numbers beside them keep their room.
	local count = #opened + #(reward.items or {}) + (if reward.marks > 0 then 1 else 0)
	local gap = px(10, s)
	local size = math.min(px(112, s), (at.w - px(130, s) * 2 - gap) // math.max(1, count) - gap)
	local x = at.x
	local function tile(id: string, note: string)
		local def = Items.get(id)
		if def then
			Look.tile(sheet, x, y, size, size, s, {
				picture = id,
				sort = LootRoll.sort(def),
				name = def.short,
				note = note,
			})
			Look.lookup(sheet, x, y, size, size, id)
			x += size + gap
		end
	end
	for _, id in opened do
		tile(id, if size < px(100, s) then "In shop" else "In the shop")
	end
	if reward.marks > 0 then
		tile("marks", Sheet.number(Quests.marks(quest, view.more)))
	end
	for _, line in reward.items or {} do
		tile(line.id, Sheet.number(line.count))
	end
	local w = (at.x + at.w - x - gap) // 2 -- the rest of the line
	for _, fact in
		{
			{ `+{Sheet.number(reward.xp)}`, "Experience" },
			{ `+{reward.trust}`, "Trust" },
		}
	do
		add(sheet, { x = x + 1, y = y + 1, w = w - 1, h = size - 1, fill = Look.panel, line = Look.line })
		word(
			sheet,
			x,
			y + size // 2 - px(36, s),
			w,
			px(42, s),
			s,
			fact[1],
			{ size = 36, bold = true, align = "middle" }
		)
		word(sheet, x, y + size // 2 + px(8, s), w, px(28, s), s, fact[2], {
			size = Look.small,
			align = "middle",
			colour = Look.dim,
		})
		x += w + gap
	end
	return y + size
end

-- What a locked quest waits for; a quest in it can be looked at.
local function needs(
	sheet: Sheet.Sheet,
	progress: Quests.Progress,
	quest: Quests.Quest,
	at: Column,
	y: number
): number
	local s = at.s
	local h, box = px(38, s), px(26, s)
	local function line(text: string, note: string, action: Sheet.Action?)
		if action then
			add(sheet, {
				x = at.x,
				y = y,
				w = at.w,
				h = h,
				fill = Look.back,
				over = Look.cell,
				action = action,
			})
		end
		tick(sheet, at.x + px(2, s), y + (h - box) // 2, box, false)
		local noteW = Look.width(note, Look.small, s) + px(10, s)
		word(sheet, at.x + px(44, s), y, at.w - noteW - px(56, s), h, s, text)
		word(sheet, at.x + at.w - noteW, y, noteW - px(6, s), h, s, note, {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
		y += h
	end
	y = Look.heading(sheet, at.x, y, at.w, s, "Needed first")
	local level = Quests.level(progress)
	if level < quest.level then
		line(`Level {quest.level}`, `You are level {level}`)
	end
	for _, before in Quests.before(progress, quest) do
		line(
			before.name,
			`{traderName(before.trader)}, {string.lower(STATUS[Quests.status(progress, before)])}`,
			{
				name = "choose",
				arg = before.id,
			}
		)
	end
	return y
end

-- The one thing that can be done with a quest now: its name, and whether it works.
local function step(view: View, quest: Quests.Quest, status: Quests.Status): (string?, Sheet.Action?)
	if status == "open" then
		return "Accept", { name = "take", arg = quest.id }
	elseif status == "ready" then
		return "Finish", { name = "finish", arg = quest.id }
	elseif status ~= "active" then
		return nil, nil
	end
	local taken = (view.progress :: Quests.Progress).quests[quest.id]
	local wanted = false
	for i, task in quest.tasks do
		if task.kind == "give" and (taken.counts[i] or 0) < Quests.needed(task) then
			wanted = true
			if view.stash and Quests.has(view.stash, task.item, task.found, task.any) > 0 then
				return "Hand in", { name = "give", arg = quest.id }
			end
		elseif task.kind == "build" and (taken.counts[i] or 0) < 1 then
			wanted = true
			-- It says which gun goes, because it doesn't come back.
			local gun = going(view, quest)
			local def = gun and Items.get(gun.id)
			if gun and def and view.sure then
				return `Yes, the {def.short} can go`,
					{ name = "hand", arg = { quest = quest.id, gun = gun.uid } }
			elseif def then
				return `Hand in the {def.short}`, { name = "sure" }
			end
		end
	end
	return if wanted then "Hand in" else "Finish", nil
end

-- Where on the map what is still to do leads. In the studs of the map.
function QuestLayout.marks(
	progress: Quests.Progress,
	quest: Quests.Quest,
	chart: Charts.Chart
): { MapPiece.Mark }
	local marks: { MapPiece.Mark } = {}
	local taken = progress.quests[quest.id]
	for i, task in quest.tasks do
		if taken and (taken.done or (taken.counts[i] or 0) >= Quests.needed(task)) then
			continue
		elseif task.kind == "place" or task.kind == "photo" or task.kind == "fetch" then
			local spot = Spots.get(task.spot)
			local there = false
			local at = if spot and Spots.here(spot) then Spots.at(spot) else nil
			for _, mark in marks do -- one ring for a house is enough
				there = there
					or (
						at ~= nil
						and mark.wide == nil
						and math.abs(mark.x - at.X) + math.abs(mark.z - at.Z) < 24
					)
			end
			if at and not there then
				table.insert(marks, { x = at.X, z = at.Z })
			end
		elseif task.kind == "extract" then
			local exit = task.exit and Extracts.get(task.exit)
			for _, way in chart.ways do
				if exit and way.name == exit.name then
					table.insert(marks, { x = way.x, z = way.z })
				end
			end
		elseif task.kind == "kill" then
			local id = task.zone or task.from
			local zone = if id then Zones.get(id) else Zones.home(task.who)
			if zone and Zones.here(zone) then
				local box = zone.box
				local here = Here.at(zone.part)
				local at = here * Vector3.new((box.x[1] + box.x[2]) / 2, 0, (box.z[1] + box.z[2]) / 2)
				local size = here:VectorToWorldSpace(Vector3.new(box.x[2] - box.x[1], 0, box.z[2] - box.z[1]))
				table.insert(marks, { x = at.X, z = at.Z, wide = math.abs(size.X), deep = math.abs(size.Z) })
			end
		end
	end
	return MapPiece.on(chart, marks)
end

-- What this quest opens, each a step further on.
local function after(
	sheet: Sheet.Sheet,
	progress: Quests.Progress,
	quest: Quests.Quest,
	at: Column,
	y: number
)
	local s = at.s
	local list: { Quests.Quest } = {}
	for _, other in Quests.list do
		if
			(other.after == quest.id or (other.also and table.find(other.also, quest.id)))
			and Quests.possible(other.id)
			and Quests.status(progress, other) ~= "done"
		then
			table.insert(list, other)
		end
	end
	local h = px(ROW, s)
	local most = (at.bottom - y - px(40, s)) // (h + px(6, s))
	if #list == 0 or most < 1 then
		return
	end
	y = Look.heading(sheet, at.x, y, at.w, s, "Opens after it")
	for i = 1, math.min(#list, most) do
		local other = list[i]
		Look.choice(sheet, at.x, y, at.w, h, s, false, { name = "choose", arg = other.id })
		local size = h - px(10, s)
		face(sheet, other.trader, at.x + px(5, s), y + px(5, s), size)
		local x = at.x + size + px(18, s)
		word(sheet, x, y, at.w * 0.6, h, s, other.name, { bold = true })
		word(sheet, x, y, at.x + at.w - x - px(14, s), h, s, `Level {other.level}`, {
			size = Look.small,
			colour = Look.dim,
			align = "right",
		})
		y += h + px(6, s)
	end
end

local LEAST, MOST = 150, 420 -- how high the piece of the map may be

-- Under the reward: the place on the map, or what comes after when it leads nowhere.
local function further(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column, y: number)
	local s = at.s
	local progress = view.progress :: Quests.Progress
	local chart = view.chart
	local status = Quests.status(progress, quest)
	local marks = if chart
			and status ~= "done"
			and status ~= "ready"
		then QuestLayout.marks(progress, quest, chart)
		else {}
	local room = at.bottom - y - px(40, s)
	if chart and #marks > 0 and room >= px(LEAST, s) then
		y = Look.heading(sheet, at.x, y, at.w, s, "On the map", chart.name)
		local piece = MapPiece.build(chart, marks, {
			x = at.x,
			y = y,
			w = at.w,
			h = math.min(room, px(MOST, s)),
			s = s,
		})
		table.move(piece, 1, #piece, #sheet + 1, sheet)
	else
		after(sheet, progress, quest, at, y)
	end
end

local function detail(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column)
	local progress = view.progress :: Quests.Progress
	local status = Quests.status(progress, quest)
	local s = at.s
	local frameW, frameH = px(FACE.w, s), px(FACE.h, s)
	add(sheet, { x = at.x, y = at.y, w = frameW, h = frameH, line = Look.line })
	-- Beside the face: the name, and what they say.
	local x = at.x + frameW + px(24, s)
	local w = at.x + at.w - x
	local y = at.y - px(4, s)
	local lines, letters = Look.name(quest.name, w, 40 * s)
	for _, line in lines do
		y = Look.words(sheet, x, y, w, s, line, { size = letters / s, bold = true })
	end
	local place = if Daily.get(quest.id) then left(quest, view.unix) else Quests.where(quest)
	word(sheet, x, y, w, px(28, s), s, `{traderName(quest.trader)}   ·   {place}`, { colour = Look.dim })
	y += px(28 + 14, s)
	local over = status == "ready" or status == "done"
	local said = if over and quest.thanks then quest.thanks else table.concat(quest.text, " ")
	for _, line in Look.lines(said, w, Look.body, s) do
		y = Look.words(sheet, x, y, w, s, line)
	end
	y = math.max(y, at.y + frameH) + px(26, s)
	local done = 0
	for i, task in quest.tasks do
		local taken = progress.quests[quest.id]
		if taken and (taken.done or (taken.counts[i] or 0) >= Quests.needed(task)) then
			done += 1
		end
	end
	y = Look.heading(sheet, at.x, y, at.w, s, "Goals", `{done} of {#quest.tasks} done`)
	y = goals(sheet, view, quest, at, y + px(6, s)) + px(16, s)
	y = guns(sheet, view, quest, at, y)
	y = Look.heading(sheet, at.x, y, at.w, s, if status == "done" then "You got" else "Reward")
	y = rewards(sheet, view, quest, at, y + px(6, s)) + px(24, s)
	if status == "locked" then
		y = needs(sheet, progress, quest, at, y) + px(20, s)
		further(sheet, view, quest, at, y)
		return
	end
	local text, action = step(view, quest, status)
	local h = px(64, s)
	local under = table.clone(at)
	under.bottom = if action then at.bottom - h - px(20, s) else at.bottom
	further(sheet, view, quest, under, y)
	if text and action then -- a dead button would only take the room
		Look.button(sheet, at.x, at.bottom - h, at.w, h, s, {
			text = text,
			size = 32,
			main = true,
			middle = true,
			action = action,
		})
	end
end

-- With the sheet comes where the table can be scrolled.
function QuestLayout.solve(view: View): (Sheet.Sheet, Table?)
	local width, height = view.width, view.height
	local progress = view.progress
	local scale = math.min(width / 1920, height / 1080)
	-- Counted from the left of a page 1920 wide in the middle of the screen.
	local faceX = 1920 + (width / scale - 1920) / 2 - Look.EDGE - RIGHT
	local hole = if progress then { faceX, FACE.y, FACE.w, FACE.h } else nil
	local sheet, area = Page.start(width, height, nil, nil, hole)
	if progress == nil then
		Page.loading(sheet, area)
		return sheet, nil
	end
	local s = area.s
	local x0, x1 = px(Look.EDGE, s), width - px(Look.EDGE + RIGHT, s)
	local at: Column = { x = x0, y = area.y, w = x1 - px(BETWEEN, s) - x0, bottom = area.bottom, s = s }
	local shown = QuestLayout.shown(progress, view.filter, view.trader, view.chosen, view.unix)
	local daily = QuestLayout.daily(progress, view.unix)
	local dailyY = area.bottom - dailyHeight(daily, s)
	-- The filters come after the table, which scrolls under them.
	local under = area.y + px(54 + 8 + 52 + 10, s)
	local window = quests(
		sheet,
		view,
		progress,
		shown,
		{ x = at.x, y = under, w = at.w, bottom = dailyY - px(20, s), s = s }
	)
	filters(sheet, view, progress, at)
	dailies(
		sheet,
		view,
		progress,
		daily,
		shown,
		{ x = at.x, y = dailyY, w = at.w, bottom = at.bottom, s = s }
	)
	if shown then
		detail(sheet, view, shown, {
			x = x1,
			y = px(FACE.y, s),
			w = width - px(Look.EDGE, s) - x1,
			bottom = area.bottom,
			s = s,
		})
	end
	local now = Levels.of(progress.xp)
	local level = if now.needed > 0
		then `Level {now.level}   ·   {Sheet.number(now.needed - now.into)} experience to the next`
		else `Level {now.level}`
	Page.finish(sheet, width, height, {
		page = "quests",
		title = "Quests",
		fact = level,
		side = x0,
		notes = view.notes,
		news = view.news,
	})
	return sheet, window
end

return QuestLayout
