--!strict
-- The quest screen in the lobby: who has quests on the left (and your skills),
-- their quests in the middle, the chosen one on the right.
local Daily = require("./Daily")
local Items = require("../Items")
local Levels = require("./Levels")
local LobbyBar = require("../Menu/LobbyBar")
local LootRoll = require("../Inventory/LootRoll")
local Money = require("../Economy/Money")
local Quests = require("./Quests")
local Sheet = require("../Menu/Sheet")
local Skills = require("./Skills")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

export type Tab = Quests.Trader | "today" | "skills"

export type View = {
	width: number,
	height: number,
	unix: number,
	progress: Quests.Progress?,
	stash: Items.Item?,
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
	{ id = "skills", name = "Skills" },
}
QuestLayout.tabs = TABS

local ORDER: { [Quests.Status]: number } = { ready = 1, active = 2, open = 3, locked = 4, done = 5 }
local NOTE: { [Quests.Status]: string } =
	{ ready = "Done, collect", active = "Taken", open = "New", locked = "Locked", done = "Finished" }

local function noteColour(status: Quests.Status): Style.Colour
	return if status == "ready"
		then Style.good
		elseif status == "active" then Style.accent
		elseif status == "open" then Style.text
		else Style.dim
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
	local list: { Quests.Quest } = if tab == "today"
		then Daily.offered(unix)
		elseif tab == "skills" then {}
		else Quests.offered(tab)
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

-- Your level with a bar under it; also at the foot of the lobby.
function QuestLayout.level(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, xp: number)
	local now = Levels.of(xp)
	local value = if now.needed > 0
		then `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
		else "Highest"
	local share = if now.needed > 0 then now.into / now.needed else 1
	Widgets.meter(sheet, x, y, w, 40 * s, s, `LEVEL {now.level}`, value, share, Style.accent)
end

-- One column of the screen, at scale `s`.
type Column = { x: number, y: number, w: number, bottom: number, s: number }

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
		Widgets.tile(sheet, x, y, size, size, s, {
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
	local size = 60 * s
	for i, task in quest.tasks do
		local needed = Quests.needed(task)
		local count = if taken then math.min(taken.counts[i] or 0, needed) else 0
		local full = count >= needed
		local x, w = at.x, at.w
		if task.kind == "give" or task.kind == "place" then
			tile(sheet, task.item, nil, x, y, size, s)
			x += size + 16 * s
			w -= size + 16 * s
		end
		Sheet.text(sheet, x, y + 10 * s, w - 120 * s, Quests.words(task), { size = 16 * s })
		Sheet.text(sheet, x, y + 10 * s, w, `{Sheet.number(count)} / {Sheet.number(needed)}`, {
			size = 16 * s,
			bold = true,
			align = "right",
			colour = if full then Style.good else Style.count,
		})
		local thick = math.max(2, 3 * s)
		Sheet.box(sheet, x, y + 46 * s, w, thick, Style.line, 0.3)
		Sheet.box(sheet, x, y + 46 * s, w * count / needed, thick, if full then Style.good else Style.accent)
		y += size + 14 * s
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
		end
	end
	return false
end

local function detail(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, frame: Column)
	local progress = view.progress :: Quests.Progress
	local status = Quests.status(progress, quest)
	local s = frame.s
	Widgets.panel(sheet, frame.x, frame.y, frame.w, frame.bottom - frame.y, s)
	local inset = 32 * s
	local at: Column = {
		x = frame.x + inset,
		y = frame.y + 24 * s,
		w = frame.w - inset * 2,
		bottom = frame.bottom - inset,
		s = s,
	}
	local x, y, w = at.x, at.y, at.w
	Sheet.text(sheet, x, y, w, quest.name, { size = 28 * s, bold = true })
	Sheet.text(sheet, x, y + 10 * s, w, traderName(quest.trader), {
		size = 15 * s,
		colour = Style.accent,
		align = "right",
	})
	y += 54 * s
	local over = status == "ready" or status == "done"
	for _, line in if over and quest.thanks then { quest.thanks } else quest.text do
		Sheet.text(sheet, x, y, w, line, { size = 16 * s, colour = Style.dim })
		y += 27 * s
	end
	y = Widgets.heading(sheet, x, y + 22 * s, w, s, "TASKS") + 8 * s
	y = tasks(sheet, view, quest, at, y)
	local reward = quest.reward
	local trust = `{reward.trust} trust with {traderName(quest.trader)}`
	y = Widgets.heading(sheet, x, y + 16 * s, w, s, "REWARD", trust) + 8 * s
	local size = 84 * s
	Widgets.slot(sheet, x, y, size * 1.6, size, s, {
		label = "EXPERIENCE",
		note = Sheet.number(reward.xp),
	})
	local tileX = x + size * 1.6 + 10 * s
	if reward.marks > 0 then
		tile(sheet, "marks", Sheet.number(reward.marks), tileX, y, size, s)
		tileX += size + 10 * s
	end
	for _, line in reward.items or {} do
		tile(sheet, line.id, tostring(line.count), tileX, y, size, s)
		tileX += size + 10 * s
	end
	local h = 64 * s
	local buttonY = at.bottom - h
	local gold: Sheet.Look = { size = 19 * s, bold = true, fill = Style.accent }
	if status == "open" then
		Sheet.button(sheet, x, buttonY, w, h, "TAKE THE QUEST", { name = "take", arg = quest.id }, gold)
	elseif status == "ready" then
		Sheet.button(sheet, x, buttonY, w, h, "COLLECT THE REWARD", { name = "finish", arg = quest.id }, gold)
	elseif status == "active" then
		for _, task in quest.tasks do
			if task.kind == "give" then
				local give = if canGive(view, quest) then { name = "give", arg = quest.id } else nil
				Sheet.button(sheet, x, buttonY, w, h, "HAND IN FROM YOUR STASH", give, gold)
				break
			end
		end
	elseif status == "locked" then
		Sheet.text(sheet, x, buttonY + 18 * s, w, missing(progress, quest), {
			size = 16 * s,
			colour = Style.bad,
		})
	end
end

-- What the multiplier means in words, such as "+12%".
local function percent(effect: number): string
	local change = math.floor(math.abs(effect - 1) * 100 + 0.5)
	return `{if effect < 1 then "-" else "+"}{change}%`
end

local function skills(sheet: Sheet.Sheet, saved: Skills.Saved, at: Column)
	local s = at.s
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, "SKILLS", "They get better by using them")
	local gap, h = 16 * s, 132 * s
	local w = (at.w - gap) / 2
	for i, def in Skills.list do
		local level = Skills.level(saved, def.id)
		local points = if saved[def.id] then saved[def.id].points else 0
		local from, to = Skills.start(level), Skills.start(level + 1)
		local share = if level < Skills.MAX then (points - from) / (to - from) else 1
		local x = at.x + (i - 1) % 2 * (w + gap)
		local top = y + (i - 1) // 2 * (h + gap)
		local inset = 20 * s
		Widgets.panel(sheet, x, top, w, h, s)
		Sheet.text(sheet, x + inset, top + 14 * s, w - inset * 2, def.name, { size = 20 * s, bold = true })
		Sheet.text(sheet, x + inset, top + 16 * s, w - inset * 2, percent(Skills.effect(saved, def.id)), {
			size = 18 * s,
			bold = true,
			colour = Style.count,
			align = "right",
		})
		Sheet.text(sheet, x + inset, top + 48 * s, w - inset * 2, def.how, {
			size = 14 * s,
			colour = Style.dim,
		})
		Sheet.text(sheet, x + inset, top + 48 * s, w - inset * 2, def.what, {
			size = 14 * s,
			colour = Style.dim,
			align = "right",
		})
		Widgets.meter(
			sheet,
			x + inset,
			top + 78 * s,
			w - inset * 2,
			40 * s,
			s,
			"LEVEL",
			`{level} / {Skills.MAX}`,
			share,
			Style.accent
		)
	end
	y += math.ceil(#Skills.list / 2) * (h + gap)
	local rust = "Skills you don't use for a few days get rusty. Every tenth level stays."
	Sheet.text(sheet, at.x, y + 6 * s, at.w, rust, { size = 14 * s, colour = Style.dim })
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
	local s = at.s
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, "QUESTS FROM")
	local h = 62 * s
	for _, tab in TABS do
		if tab.id == "skills" then
			y = Widgets.heading(sheet, at.x, y + 28 * s, at.w, s, "YOU")
		end
		local counts = counted(progress, QuestLayout.list(progress, tab.id, view.unix))
		local note: string?, colour = nil, Style.dim
		if counts.ready then
			note, colour = `{counts.ready} done`, Style.good
		elseif counts.open then
			note, colour = `{counts.open} new`, Style.accent
		end
		Widgets.row(sheet, at.x, y, at.w, h, s, {
			text = tab.name,
			note = note,
			colour = colour,
			chosen = tab.id == view.tab,
			action = { name = "tab", arg = tab.id },
		})
		y += h + 8 * s
	end
end

-- The quests of the tab; returns the one to show.
local function quests(sheet: Sheet.Sheet, view: View, progress: Quests.Progress, at: Column): Quests.Quest?
	local s = at.s
	local list = QuestLayout.list(progress, view.tab, view.unix)
	local note = `{#list}`
	if view.tab == "today" then
		local day, week = Daily.left(view.unix)
		note = `New in {day // 3600} h, weekly in {week // 86400} d {week % 86400 // 3600} h`
	end
	local name = if view.tab == "today" then "TODAY" else string.upper(traderName(view.tab :: any))
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, name, note)
	local shown = list[1]
	for _, quest in list do
		if quest.id == view.chosen then
			shown = quest
		end
	end
	local gap = 8 * s
	local h = math.min(62 * s, (at.bottom - y) / math.max(1, #list) - gap)
	for _, quest in list do
		local status = Quests.status(progress, quest)
		local tooLow = status == "locked" and Quests.level(progress) < quest.level
		Widgets.row(sheet, at.x, y, at.w, h, s, {
			text = quest.name,
			note = if tooLow then `Level {quest.level}` else NOTE[status],
			colour = noteColour(status),
			quiet = status == "locked" or status == "done",
			chosen = quest == shown,
			action = { name = "choose", arg = quest.id },
		})
		y += h + gap
	end
	return shown
end

function QuestLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local width, height = view.width, view.height
	local s = math.min(width / 1920, height / 1080)
	Sheet.box(sheet, 0, 0, width, height, Style.back)
	local money = view.stash and Money.has(view.stash)
	LobbyBar.draw(sheet, width, s, "quests", money, view.notes)
	local foot = Widgets.foot(sheet, width, height, s, {})
	local edge, top = 40 * s, (Widgets.BAR + 40) * s
	local progress = view.progress
	if progress == nil then
		Sheet.text(sheet, edge, top, 400 * s, "Loading", { size = 16 * s, colour = Style.dim })
		return sheet
	end
	QuestLayout.level(sheet, edge, foot + 9 * s, 300 * s, s, progress.xp)
	local news = view.news[#view.news]
	if news then
		Sheet.text(sheet, edge + 360 * s, foot + 18 * s, width - (edge + 360 * s) * 2, news, {
			size = 15 * s,
			colour = Style.accent,
		})
	end
	local bottom, gap = foot - 32 * s, 48 * s
	local first = math.floor((width - edge * 2) * 0.17)
	local second = math.floor((width - edge * 2) * 0.29)
	givers(sheet, view, progress, { x = edge, y = top, w = first, bottom = bottom, s = s })
	local x = edge + first + gap
	if view.tab == "skills" then
		skills(sheet, progress.skills, { x = x, y = top, w = width - edge - x, bottom = bottom, s = s })
		return sheet
	end
	local shown = quests(sheet, view, progress, { x = x, y = top, w = second, bottom = bottom, s = s })
	if shown then
		x += second + gap
		detail(sheet, view, shown, { x = x, y = top, w = width - edge - x, bottom = bottom, s = s })
	end
	return sheet
end

return QuestLayout
