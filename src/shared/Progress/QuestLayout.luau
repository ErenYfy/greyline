--!strict
-- The quest screen in the lobby: who has quests and their quests on the left,
-- the chosen one on the right. Between them the trader who gives it stands
-- behind their table for real (Menu/Set), with what you get for it on it.
local Daily = require("./Daily")
local Items = require("../Items")
local Levels = require("./Levels")
local Look = require("../Menu/Look")
local LootRoll = require("../Inventory/LootRoll")
local Orders = require("./Orders")
local Page = require("../Menu/Page")
local Quests = require("./Quests")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Traders = require("../Traders")

export type Tab = Quests.Trader | "today"

export type View = {
	width: number,
	height: number,
	unix: number,
	progress: Quests.Progress?,
	stash: Items.Item?,
	more: number?, -- what the hideout adds to the Marks
	tab: Tab,
	chosen: string?, -- quest id
	news: { string },
	notes: { [string]: string }?, -- for the bar
}

local QuestLayout = {}

local TABS: { { id: Tab, name: string } } = {
	{ id = "quartermaster", name = "Quartermaster" },
	{ id = "ilse", name = "Doc Ilse" },
	{ id = "tinker", name = "Tinker" },
	{ id = "broker", name = "Broker" },
	{ id = "today", name = "Today" },
}
QuestLayout.tabs = TABS

local ORDER: { [Quests.Status]: number } = { ready = 1, active = 2, open = 3, locked = 4, done = 5 }
local NOTE: { [Quests.Status]: string } =
	{ ready = "Done, collect", active = "Taken", open = "New", locked = "Locked", done = "Finished" }

local function noteColour(status: Quests.Status): Style.Colour
	return if status == "ready"
		then Look.amber
		elseif status == "active" or status == "open" then Look.text
		else Look.dim
end

local function traderName(id: Quests.Trader): string
	for _, tab in TABS do
		if tab.id == id then
			return tab.name
		end
	end
	return id
end

-- The quests of one tab, those that need something from you first.
function QuestLayout.list(progress: Quests.Progress, tab: Tab, unix: number): { Quests.Quest }
	local list: { Quests.Quest } = if tab == "today" then Daily.offered(unix) else Quests.offered(tab)
	if tab == "today" then
		-- Yesterday's, while they can still be finished.
		for _, quest in Quests.running(progress) do
			local listed = false
			for _, other in list do
				listed = listed or other.id == quest.id
			end
			if not listed and Daily.get(quest.id) then
				table.insert(list, quest)
			end
		end
	end
	local place: { [string]: number } = {}
	for i, quest in list do
		place[quest.id] = i + ORDER[Quests.status(progress, quest)] * 100
	end
	table.sort(list, function(a: Quests.Quest, b: Quests.Quest): boolean
		return place[a.id] < place[b.id]
	end)
	return list
end

-- The quest that is shown: the chosen one, or the first of the list.
function QuestLayout.shown(
	progress: Quests.Progress,
	tab: Tab,
	chosen: string?,
	unix: number
): (Quests.Quest?, { Quests.Quest })
	local list = QuestLayout.list(progress, tab, unix)
	for _, quest in list do
		if quest.id == chosen then
			return quest, list
		end
	end
	return list[1], list
end

-- One column of the screen, at scale `s`.
type Column = { x: number, y: number, w: number, bottom: number, s: number }

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function tile(
	sheet: Sheet.Sheet,
	id: string,
	note: string?,
	x: number,
	y: number,
	size: number,
	s: number
)
	local def = Items.get(id)
	if def then
		Look.tile(sheet, x, y, size, size, s, {
			picture = id,
			sort = LootRoll.sort(def),
			name = if note then def.short else "",
			note = note,
		})
	end
end

local function tasks(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column, y: number): number
	local s = at.s
	local taken = (view.progress :: Quests.Progress).quests[quest.id]
	local size = px(64, s)
	for i, task in quest.tasks do
		local needed = Quests.needed(task)
		local count = if taken then math.min(taken.counts[i] or 0, needed) else 0
		local full = count >= needed
		local x, w = at.x, at.w
		if task.kind == "give" or task.kind == "place" or task.kind == "fetch" or task.kind == "build" then
			tile(sheet, task.item, nil, x, y, size, s)
			x += size + px(14, s)
			w -= size + px(14, s)
		end
		local value = `{Sheet.number(count)}/{Sheet.number(needed)}`
		local room = w - Look.width(value, Look.body, s) - px(20, s)
		local lines, letters = Look.name(Quests.words(task), room, Look.body * s)
		for l, line in lines do
			local ly = y + size * 0.44 + (l - 1 - #lines / 2) * letters * 1.12
			Look.words(sheet, x, math.floor(ly), room, s, line, { size = letters / s })
		end
		Look.words(sheet, x, y + px(13, s), w, s, value, {
			bold = true,
			align = "right",
			colour = if full then Look.good else Look.text,
		})
		local thick = math.max(2, px(4, s))
		Sheet.box(sheet, x, y + size - thick, w, thick, Look.line, 0.3)
		Sheet.box(
			sheet,
			x,
			y + size - thick,
			w * count / needed,
			thick,
			if full then Look.good else Look.bone
		)
		y += size + px(14, s)
	end
	return y
end

-- What still keeps you from a quest.
local function missing(progress: Quests.Progress, quest: Quests.Quest): string
	local needs = {}
	if Quests.level(progress) < quest.level then
		table.insert(needs, `level {quest.level}`)
	end
	for _, before in Quests.before(progress, quest) do
		table.insert(needs, `"{before.name}" finished`)
	end
	return `Needs {table.concat(needs, " and ")}`
end

-- Whether something in the stash can be handed in now.
local function canGive(view: View, quest: Quests.Quest): boolean
	local taken = (view.progress :: Quests.Progress).quests[quest.id]
	for i, task in quest.tasks do
		if task.kind == "give" and taken and view.stash and (taken.counts[i] or 0) < Quests.needed(task) then
			if Quests.has(view.stash, task.item, task.found, task.any) > 0 then
				return true
			end
		elseif task.kind == "build" and taken and view.stash and (taken.counts[i] or 0) < 1 then
			if Orders.pick(task, view.stash) then
				return true
			end
		end
	end
	return false
end

local function detail(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, at: Column)
	local progress = view.progress :: Quests.Progress
	local status = Quests.status(progress, quest)
	local s, x, y, w = at.s, at.x, at.y, at.w
	local lines, letters = Look.name(quest.name, w, 40 * s)
	for _, line in lines do
		y = Look.words(sheet, x, y, w, s, line, { size = letters / s, bold = true })
	end
	y = Look.words(sheet, x, y, w, s, traderName(quest.trader), { colour = Look.dim }) + px(12, s)
	local over = status == "ready" or status == "done"
	for _, text in if over and quest.thanks then { quest.thanks } else quest.text do
		for _, line in Look.lines(text, w, Look.body, s) do
			y = Look.words(sheet, x, y, w, s, line)
		end
	end
	y = tasks(sheet, view, quest, at, Look.heading(sheet, x, y + px(24, s), w, s, "Tasks") + px(6, s))
	local reward = quest.reward
	y = Look.heading(
		sheet,
		x,
		y + px(16, s),
		w,
		s,
		"Reward",
		`{reward.trust} trust with {traderName(quest.trader)}`
	)
	Look.words(sheet, x, y, w, s, `{Sheet.number(reward.xp)} experience`)
	if reward.marks > 0 then
		Look.words(sheet, x, y, w, s, `{Sheet.number(Quests.marks(quest, view.more))} Marks`, {
			bold = true,
			align = "right",
		})
	end
	y += px(42, s)
	local size, tileX = px(92, s), x
	for _, line in reward.items or {} do
		tile(sheet, line.id, Sheet.number(line.count), tileX, y, size, s)
		tileX += size + px(10, s)
	end
	local told: { [string]: boolean } = {}
	for i, open in Traders.opens(quest.id) do
		-- New in a shop, not a present: set apart, and it says so.
		tileX += if i == 1 and reward.items then px(24, s) else 0
		if not told[open.item] then -- two traders can have the same
			told[open.item] = true
			tile(sheet, open.item, "In the shop", tileX, y, size, s)
			tileX += size + px(10, s)
		end
	end
	local h = px(64, s)
	local buttonY = at.bottom - h
	local function button(text: string, action: Sheet.Action?)
		Look.button(sheet, x, buttonY, w, h, s, {
			text = text,
			size = 32,
			main = true,
			middle = true,
			action = action,
		})
	end
	if status == "open" then
		button("Take the quest", { name = "take", arg = quest.id })
	elseif status == "ready" then
		button("Collect the reward", { name = "finish", arg = quest.id })
	elseif status == "active" then
		for _, task in quest.tasks do
			if task.kind == "give" or task.kind == "build" then
				-- It says which gun goes, because it doesn't come back.
				local gun = if view.stash and task.kind == "build" then Orders.pick(task, view.stash) else nil
				local def = gun and Items.get(gun.id)
				button(
					if def then `Hand in the {def.short}` else "Hand in from your stash",
					if canGive(view, quest) then { name = "give", arg = quest.id } else nil
				)
				break
			end
		end
	elseif status == "locked" then
		local why = Look.lines(missing(progress, quest), w, Look.body, s)
		for i, line in why do
			Look.words(sheet, x, at.bottom - (#why - i + 1) * px(30, s), w, s, line, { colour = Look.bad })
		end
	end
end

-- How many quests of a list have each status.
local function counted(progress: Quests.Progress, list: { Quests.Quest }): { [Quests.Status]: number }
	local counts: { [Quests.Status]: number } = {}
	for _, quest in list do
		local status = Quests.status(progress, quest)
		counts[status] = (counts[status] or 0) + 1
	end
	return counts
end

local function givers(sheet: Sheet.Sheet, view: View, progress: Quests.Progress, at: Column)
	local s, y = at.s, at.y
	local h = px(92, s)
	for _, tab in TABS do
		local list = QuestLayout.list(progress, tab.id, view.unix)
		local counts = counted(progress, list)
		local on = tab.id == view.tab
		Look.choice(sheet, at.x, y, at.w, h, s, on, { name = "tab", arg = tab.id })
		Look.words(sheet, at.x + px(20, s), y + px(12, s), at.w - px(30, s), s, tab.name, {
			size = 30,
			bold = true,
		})
		local note, colour = `{counts.done or 0} of {#list} done`, Look.dim
		if counts.ready then
			note, colour = `{counts.ready} to collect`, Look.amber
		elseif counts.open then
			note, colour = `{counts.open} new`, Look.text
		elseif counts.active then
			note = `{counts.active} taken`
		end
		Look.words(sheet, at.x + px(20, s), y + px(51, s), at.w - px(30, s), s, note, {
			size = Look.small,
			colour = colour,
		})
		y += h + px(10, s)
	end
end

local function quests(
	sheet: Sheet.Sheet,
	view: View,
	progress: Quests.Progress,
	list: { Quests.Quest },
	shown: Quests.Quest?,
	at: Column
)
	local s = at.s
	local y = at.y
	if view.tab == "today" then
		local day, week = Daily.left(view.unix)
		local note = `New ones in {day // 3600} h, weekly in {week // 86400} d {week % 86400 // 3600} h`
		y = Look.words(sheet, at.x, y, at.w, s, note, { size = Look.small, colour = Look.dim }) + px(10, s)
	end
	local gap = px(5, s)
	local h = math.min(px(54, s), math.floor((at.bottom - y) / math.max(1, #list)) - gap)
	for _, quest in list do
		local status = Quests.status(progress, quest)
		local on = quest == shown
		local quiet = status == "locked" or status == "done"
		local tooLow = status == "locked" and Quests.level(progress) < quest.level
		local note = if tooLow then `Level {quest.level}` else NOTE[status]
		local size = math.min(Look.body, h / s * 0.72)
		Look.choice(sheet, at.x, y, at.w, h, s, on, { name = "choose", arg = quest.id })
		local function word(text: string, align: string, letters: number, bold: boolean, colour: Style.Colour)
			table.insert(
				sheet,
				{
					x = at.x + px(20, s),
					y = y,
					w = at.w - px(34, s),
					h = h,
					text = text,
					look = true,
					size = letters * s,
					bold = bold,
					align = align,
					colour = colour,
				} :: any
			)
		end
		word(quest.name, "left", size, not quiet, if quiet and not on then Look.dim else Look.text)
		word(note, "right", math.min(size, Look.small), false, noteColour(status))
		if status == "ready" and not on then
			Sheet.box(sheet, at.x, y, px(5, s), h, Look.amber)
		end
		y += h + gap
	end
end

function QuestLayout.solve(view: View): Sheet.Sheet
	local width, height = view.width, view.height
	local progress = view.progress
	-- Between the two sides the trader is seen.
	local sheet, area = Page.start(width, height, if progress then { 812, 1208 } else nil)
	if progress == nil then
		Page.loading(sheet, area)
		return sheet
	end
	local s, left = area.s, area.x - area.px(Look.EDGE)
	local function column(x: number, w: number): Column
		return { x = left + px(x, s), y = area.y, w = px(w, s), bottom = area.bottom, s = s }
	end
	local shown, list = QuestLayout.shown(progress, view.tab, view.chosen, view.unix)
	givers(sheet, view, progress, column(36, 286))
	quests(sheet, view, progress, list, shown, column(342, 464))
	if shown then
		detail(sheet, view, shown, column(1230, 654))
	end
	local now = Levels.of(progress.xp)
	local level = if now.needed > 0
		then `Level {now.level}   ·   {Sheet.number(now.needed - now.into)} experience to the next`
		else `Level {now.level}`
	Page.finish(sheet, width, height, {
		page = "quests",
		title = "Quests",
		fact = level,
		notes = view.notes,
		news = view.news,
	})
	return sheet
end

return QuestLayout
