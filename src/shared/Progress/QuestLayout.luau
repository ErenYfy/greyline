--!strict
-- The quest screen in the lobby: a tab for each trader, one for today's quests
-- and one for skills; the list on the left, the chosen quest on the right.
local Daily = require("./Daily")
local Items = require("../Items")
local Levels = require("./Levels")
local Quests = require("./Quests")
local Sheet = require("../Menu/Sheet")
local Skills = require("./Skills")
local Style = require("../Menu/Style")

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

-- "Level 4" with a bar under it; also at the top of the lobby.
function QuestLayout.level(sheet: Sheet.Sheet, x: number, y: number, w: number, xp: number)
	local now = Levels.of(xp)
	Sheet.text(sheet, x, y, w, `Level {now.level}`, { size = 16, bold = true })
	local note = if now.needed > 0 then `{Sheet.number(now.into)} / {Sheet.number(now.needed)}` else "Highest"
	Sheet.text(sheet, x, y + 2, w, note, { size = 13, colour = Style.dim, align = "right" })
	local share = if now.needed > 0 then now.into / now.needed else 1
	Sheet.box(sheet, x, y + 26, w, 4, Style.cell)
	Sheet.box(sheet, x, y + 26, math.floor(w * share), 4, Style.accent)
end

local function itemName(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

local function detail(sheet: Sheet.Sheet, view: View, quest: Quests.Quest, x: number, y: number, w: number)
	local progress = view.progress :: Quests.Progress
	local status = Quests.status(progress, quest)
	Sheet.text(sheet, x, y, w, quest.name, { size = 24, bold = true })
	Sheet.text(
		sheet,
		x,
		y + 6,
		w,
		traderName(quest.trader),
		{ size = 14, colour = Style.dim, align = "right" }
	)
	y += 42
	for _, line in quest.text do
		Sheet.text(sheet, x, y, w, line, { size = 15, colour = Style.dim })
		y += 24
	end
	y += 14
	local taken = progress.quests[quest.id]
	local canGive = false
	for i, task in quest.tasks do
		local needed = Quests.needed(task)
		local count = if taken then math.min(taken.counts[i] or 0, needed) else 0
		local full = count >= needed
		Sheet.box(sheet, x, y, w, 40, Style.panel)
		Sheet.box(sheet, x, y, 3, 40, if full then Style.good else Style.line)
		Sheet.text(sheet, x + 14, y + 10, w - 110, Quests.words(task), { size = 14 })
		Sheet.text(
			sheet,
			x + w - 94,
			y + 10,
			80,
			`{Sheet.number(count)} / {Sheet.number(needed)}`,
			{ size = 14, align = "right", colour = if full then Style.good else Style.text }
		)
		if task.kind == "give" and not full and view.stash then
			canGive = canGive or Quests.has(view.stash, task.item, task.found) > 0
		end
		y += 46
	end
	y += 12
	Sheet.text(sheet, x, y, w, "Reward", { size = 14, colour = Style.dim, bold = true })
	y += 26
	local reward = quest.reward
	local first = { `{Sheet.number(reward.xp)} experience` }
	if reward.marks > 0 then
		table.insert(first, `{Sheet.number(reward.marks)} Marks`)
	end
	table.insert(first, `{reward.trust} trust with {traderName(quest.trader)}`)
	Sheet.text(sheet, x, y, w, table.concat(first, "  ·  "), { size = 14 })
	y += 24
	for _, line in reward.items or {} do
		local count = if line.count > 1 then `{line.count} × ` else ""
		Sheet.text(sheet, x, y, w, count .. itemName(line.id), { size = 14 })
		y += 22
	end
	y += 18
	local half = math.floor((w - 12) / 2)
	if status == "open" then
		Sheet.button(sheet, x, y, w, 48, "Take the quest", { name = "take", arg = quest.id }, {
			size = 17,
			bold = true,
			fill = { 92, 78, 46 },
		})
	elseif status == "active" then
		Sheet.button(
			sheet,
			x,
			y,
			half,
			44,
			"Hand in from stash",
			if canGive then { name = "give", arg = quest.id } else nil,
			{ size = 15 }
		)
	elseif status == "ready" then
		Sheet.button(sheet, x, y, w, 48, "Collect the reward", { name = "finish", arg = quest.id }, {
			size = 17,
			bold = true,
			fill = { 58, 88, 56 },
		})
	elseif status == "locked" then
		local after = quest.after and Quests.get(quest.after)
		local needs = {}
		if Quests.level(progress) < quest.level then
			table.insert(needs, `level {quest.level}`)
		end
		if after and not Quests.done(progress, after.id) then
			table.insert(needs, `"{after.name}" finished`)
		end
		Sheet.text(sheet, x, y, w, `Needs {table.concat(needs, " and ")}`, { size = 15, colour = Style.bad })
	end
end

-- What the multiplier means in words, such as "+12%".
local function percent(effect: number): string
	local change = math.floor(math.abs(effect - 1) * 100 + 0.5)
	return `{if effect < 1 then "-" else "+"}{change}%`
end

local function skills(sheet: Sheet.Sheet, saved: Skills.Saved, x: number, y: number, w: number)
	for _, def in Skills.list do
		local level = Skills.level(saved, def.id)
		local points = if saved[def.id] then saved[def.id].points else 0
		local from, to = Skills.start(level), Skills.start(level + 1)
		local share = if level < Skills.MAX then (points - from) / (to - from) else 1
		Sheet.box(sheet, x, y, w, 74, Style.panel)
		Sheet.text(sheet, x + 16, y + 10, 220, def.name, { size = 17, bold = true })
		Sheet.text(sheet, x + 16, y + 38, w * 0.45, def.how, { size = 13, colour = Style.dim })
		Sheet.text(
			sheet,
			x + w * 0.5,
			y + 12,
			w * 0.5 - 16,
			`Level {level} of {Skills.MAX}`,
			{ size = 14, align = "right" }
		)
		Sheet.text(
			sheet,
			x + w * 0.5,
			y + 38,
			w * 0.5 - 16,
			`{def.what}  {percent(Skills.effect(saved, def.id))}`,
			{ size = 13, align = "right", colour = Style.dim }
		)
		Sheet.box(sheet, x, y + 71, w, 3, Style.cell)
		Sheet.box(sheet, x, y + 71, math.floor(w * share), 3, Style.accent)
		y += 82
	end
	Sheet.text(
		sheet,
		x,
		y + 6,
		w,
		"Skills you don't use for a few days get rusty. Every tenth level stays.",
		{ size = 13, colour = Style.dim }
	)
end

function QuestLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local width, height = view.width, view.height
	Sheet.box(sheet, 0, 0, width, height, Style.back)
	local edge = math.clamp(math.floor(width * 0.06), 20, 120)
	local top = math.clamp(math.floor(height * 0.06), 30, 70)
	local w = math.min(1180, width - edge * 2)
	Sheet.text(sheet, edge, top, 300, "QUESTS", { size = 30, bold = true })
	Sheet.button(sheet, edge + w - 110, top + 2, 110, 36, "Back", { name = "back", arg = nil }, { size = 15 })
	local progress = view.progress
	if progress == nil then
		Sheet.text(sheet, edge, top + 60, 400, "Loading", { size = 16, colour = Style.dim })
		return sheet
	end
	QuestLayout.level(sheet, edge + w - 400, top + 4, 260, progress.xp)
	local y = top + 62
	local tabW = math.floor((w - 8 * (#TABS - 1)) / #TABS)
	for i, tab in TABS do
		local waiting = false
		for _, quest in QuestLayout.list(progress, tab.id, view.unix) do
			waiting = waiting or Quests.status(progress, quest) == "ready"
		end
		local x = edge + (i - 1) * (tabW + 8)
		local mine = tab.id == view.tab
		Sheet.button(
			sheet,
			x,
			y,
			tabW,
			36,
			tab.name,
			{ name = "tab", arg = tab.id },
			{ size = 14, bold = mine, fill = if mine then Style.cell else Style.panel }
		)
		if mine or waiting then
			Sheet.box(sheet, x, y + 34, tabW, 2, if waiting then Style.good else Style.accent)
		end
	end
	y += 52
	if view.tab == "skills" then
		skills(sheet, progress.skills, edge, y, w)
	end
	if view.tab == "today" then
		local day, week = Daily.left(view.unix)
		local days = week // 86400
		Sheet.text(
			sheet,
			edge,
			y,
			w,
			`New ones in {day // 3600} h {day % 3600 // 60} min  ·  the weekly one in {days} days {week % 86400 // 3600} h`,
			{ size = 13, colour = Style.dim }
		)
		y += 30
	end
	local listW = math.clamp(math.floor(w * 0.36), 260, 420)
	local list = QuestLayout.list(progress, view.tab, view.unix)
	local chosen: Quests.Quest? = nil
	for _, quest in list do
		if quest.id == view.chosen then
			chosen = quest
		end
	end
	local shown = chosen or list[1]
	local rowY = y
	local rowH = math.clamp(math.floor((height - y - 40) / math.max(1, #list)) - 6, 28, 46)
	for _, quest in list do
		local status = Quests.status(progress, quest)
		local quiet = status == "locked" or status == "done"
		Sheet.button(
			sheet,
			edge,
			rowY,
			listW,
			rowH,
			"",
			{ name = "choose", arg = quest.id },
			{ size = 14, fill = if quest == shown then Style.cell else Style.panel }
		)
		local textY = rowY + (rowH - 21) / 2
		Sheet.text(
			sheet,
			edge + 14,
			textY,
			listW - 140,
			quest.name,
			{ size = 15, colour = if quiet then Style.dim else Style.text }
		)
		local note = if status == "locked" and Quests.level(progress) < quest.level
			then `Level {quest.level}`
			else NOTE[status]
		Sheet.text(
			sheet,
			edge + listW - 134,
			textY,
			120,
			note,
			{ size = 13, align = "right", colour = noteColour(status) }
		)
		rowY += rowH + 6
	end
	if shown then
		detail(sheet, view, shown, edge + listW + 32, y, w - listW - 32)
	end
	for i, line in view.news do
		Sheet.text(
			sheet,
			edge,
			height - 14 - (#view.news - i + 1) * 24,
			w,
			line,
			{ size = 15, colour = Style.accent }
		)
	end
	return sheet
end

return QuestLayout
