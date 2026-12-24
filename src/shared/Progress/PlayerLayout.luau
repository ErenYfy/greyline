--!strict
-- The player page of the lobby: how the raids went, what you are good at, your
-- records and the last raids.
local Awards = require("./Awards")
local Boards = require("./Boards")
local Levels = require("./Levels")
local Page = require("../Menu/Page")
local Quests = require("./Quests")
local Record = require("./Record")
local Sheet = require("../Menu/Sheet")
local Skills = require("./Skills")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

export type View = {
	width: number,
	height: number,
	name: string,
	progress: Quests.Progress?,
	marks: number?,
	notes: { [string]: string }?,
	news: { string }?,
	tab: Tab?,
	boards: { [string]: { Boards.Row } }?, -- nil until the server answered
}

export type Tab = "raids" | "awards" | "boards"

type Column = { x: number, y: number, w: number, bottom: number, s: number }

local PlayerLayout = {}

local GAP = 40

function PlayerLayout.time(seconds: number): string
	local minutes = seconds // 60
	return if minutes >= 60 then `{minutes // 60} h {minutes % 60} min` else `{minutes} min`
end

-- What the multiplier means in words, such as "+12%".
local function percent(effect: number): string
	local change = math.floor(math.abs(effect - 1) * 100 + 0.5)
	return `{if effect < 1 then "-" else "+"}{change}%`
end

-- A big number with a word under it.
local function figure(sheet: Sheet.Sheet, at: Column, value: string, word: string)
	local s = at.s
	Sheet.text(sheet, at.x, at.y, at.w, value, { size = 34 * s, bold = true })
	Sheet.text(sheet, at.x, at.y + 52 * s, at.w, word, { size = 14 * s, colour = Style.dim })
end

local function top(sheet: Sheet.Sheet, view: View, progress: Quests.Progress, at: Column): number
	local s, record = at.s, progress.record
	local h = 112 * s
	Widgets.panel(sheet, at.x, at.y, at.w, h, s)
	local x, y = at.x + 28 * s, at.y + 18 * s
	local first = 400 * s
	local now = Levels.of(progress.xp)
	Sheet.text(sheet, x, y, first, view.name, { size = 26 * s, bold = true })
	local share = if now.needed > 0 then now.into / now.needed else 1
	local value = if now.needed > 0
		then `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
		else "Highest"
	Widgets.meter(sheet, x, y + 40 * s, first, 40 * s, s, `LEVEL {now.level}`, value, share, Style.accent)
	local enemies, players = Record.killed(record)
	local out = if record.raids > 0 then math.floor(record.outs / record.raids * 100 + 0.5) else 0
	local done = 0
	for _, quest in Quests.list do
		done += if Quests.done(progress, quest.id) then 1 else 0
	end
	local figures = {
		{ Sheet.number(record.raids), "raids" },
		{ if record.raids > 0 then `{out}%` else "0%", "got out alive" },
		{ Sheet.number(enemies), "enemies killed" },
		{ Sheet.number(players), "players killed" },
		{ PlayerLayout.time(record.seconds), "in raids" },
		{ `{done}`, "quests finished" },
	}
	local from = x + first + 70 * s
	local w = (at.x + at.w - from) / #figures
	for i, one in figures do
		local place = { x = from + (i - 1) * w, y = y, w = w - 10 * s, bottom = y, s = s }
		figure(sheet, place, one[1], one[2])
	end
	return at.y + h + 32 * s
end

local function skills(sheet: Sheet.Sheet, saved: Skills.Saved, at: Column)
	local s = at.s
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, "SKILLS", "They get better by using them")
	local gap = 12 * s
	local h = math.min(100 * s, (at.bottom - y - 30 * s) / #Skills.list - gap)
	for _, def in Skills.list do
		local level = Skills.level(saved, def.id)
		local points = if saved[def.id] then saved[def.id].points else 0
		local from, to = Skills.start(level), Skills.start(level + 1)
		local share = if level < Skills.MAX then math.clamp((points - from) / (to - from), 0, 1) else 1
		local x, w = at.x + 20 * s, at.w - 40 * s
		Widgets.panel(sheet, at.x, y, at.w, h, s)
		Sheet.text(sheet, x, y + 10 * s, w, `{def.name}  {level}`, { size = 18 * s, bold = true })
		local effect = if level > 0 then `  {percent(Skills.effect(saved, def.id))}` else ""
		Sheet.text(sheet, x, y + 12 * s, w, def.what .. effect, {
			size = 14 * s,
			colour = if level > 0 then Style.count else Style.dim,
			align = "right",
		})
		Sheet.text(sheet, x, y + 42 * s, w, def.how, { size = 14 * s, colour = Style.dim })
		local thick = math.max(2, 3 * s)
		Sheet.box(sheet, x, y + h - 16 * s, w, thick, Style.line, 0.3)
		Sheet.box(sheet, x, y + h - 16 * s, w * share, thick, Style.accent)
		y += h + gap
	end
	local rust = "Skills you don't use for a few days get rusty. Every tenth level stays."
	Sheet.text(sheet, at.x, y, at.w, rust, { size = 13 * s, colour = Style.dim })
end

local function line(sheet: Sheet.Sheet, at: Column, y: number, h: number, name: string, value: string?)
	local s = at.s
	local colour = if value then Style.text else Style.dim
	Sheet.text(sheet, at.x, y + h * 0.2, at.w, name, { size = 16 * s, colour = colour })
	Sheet.text(sheet, at.x, y + h * 0.2, at.w, value or "not yet", {
		size = 16 * s,
		bold = value ~= nil,
		colour = if value then Style.count else Style.dim,
		align = "right",
	})
	Sheet.box(sheet, at.x, y + h - 1, at.w, 1, Style.line, 0.5)
end

local function records(sheet: Sheet.Sheet, record: Record.State, at: Column)
	local s = at.s
	local h = 38 * s
	local function some(value: number, text: string): string?
		return if value > 0 then text else nil
	end
	local best = {
		{ "Raids survived in a row", some(record.bestStreak, `{record.bestStreak}`) },
		{ "Most brought out of one raid", some(record.bestFound, `{Sheet.number(record.bestFound)} Marks`) },
		{ "Most kills in one raid", some(record.bestKills, `{record.bestKills}`) },
		{ "Farthest kill", some(record.farthest, `{record.farthest} m`) },
		{ "Kills with a headshot", some(record.heads, Sheet.number(record.heads)) },
		{ "Drifter runs", some(record.runs, `{record.runs}`) },
	}
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, "RECORDS")
	for _, one in best do
		line(sheet, at, y, h, one[1] :: string, one[2])
		y += h
	end
	y = Widgets.heading(sheet, at.x, y + 28 * s, at.w, s, "BOSSES KILLED")
	for _, who in Record.BOSSES do
		local name = string.gsub(Quests.who[who][1], "^the ", "The ")
		local count = record.kills[who] or 0
		line(sheet, at, y, h, name, some(count, `{count}`))
		y += h
	end
end

local WORDS: { [Record.Outcome]: string } =
	{ extracted = "Got out", died = "Died", missing = "Ran out of time" }

local function last(sheet: Sheet.Sheet, record: Record.State, at: Column)
	local s = at.s
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, "LAST RAIDS")
	if #record.last == 0 then
		Sheet.text(sheet, at.x, y + 8 * s, at.w, "Your raids show up here.", {
			size = 16 * s,
			colour = Style.dim,
		})
		return
	end
	local h = math.min(62 * s, (at.bottom - y) / Record.LAST)
	for _, raid in record.last do
		local out = raid.outcome == "extracted"
		local name = if out and raid.exit then raid.exit else WORDS[raid.outcome]
		Sheet.text(sheet, at.x, y + h * 0.08, at.w, name, {
			size = 16 * s,
			bold = true,
			colour = if out then Style.good else Style.dim,
		})
		local kills = if raid.kills == 1 then "1 kill" else `{raid.kills} kills`
		Sheet.text(sheet, at.x, y + h * 0.5, at.w, `{PlayerLayout.time(raid.time)}, {kills}`, {
			size = 13 * s,
			colour = Style.dim,
		})
		if out then
			Sheet.text(sheet, at.x, y + h * 0.24, at.w, `{Sheet.number(raid.found)} Marks`, {
				size = 16 * s,
				colour = Style.count,
				align = "right",
			})
		end
		Sheet.box(sheet, at.x, y + h - 1, at.w, 1, Style.line, 0.5)
		y += h
	end
end

PlayerLayout.tabs = {
	{ id = "raids", name = "RAIDS" },
	{ id = "awards", name = "AWARDS" },
	{ id = "boards", name = "BOARDS" },
} :: { { id: Tab, name: string } }

local ACROSS = 3

local function awards(sheet: Sheet.Sheet, progress: Quests.Progress, at: Column)
	local s = at.s
	local got = 0
	for _, award in Awards.list do
		local _, done = Awards.at(award, progress)
		got += if done then 1 else 0
	end
	local top = Widgets.heading(sheet, at.x, at.y, at.w, s, "AWARDS", `{got} of {#Awards.list}`) + 10 * s
	local gap = 14 * s
	local rows = math.ceil(#Awards.list / ACROSS)
	local w = (at.w - gap * (ACROSS - 1)) / ACROSS
	local h = math.min(92 * s, (at.bottom - top) / rows - gap)
	for i, award in Awards.list do
		local x = at.x + (i - 1) % ACROSS * (w + gap)
		local y = top + (i - 1) // ACROSS * (h + gap)
		local now, done = Awards.at(award, progress)
		Widgets.panel(sheet, x, y, w, h, s)
		local left, inner = x + 18 * s, w - 36 * s
		Sheet.text(sheet, left, y + h * 0.1, inner, award.name, {
			size = 17 * s,
			bold = true,
			colour = if done then Style.accentHigh else Style.text,
		})
		local count = if done then "Done" else `{Sheet.number(now)} / {Sheet.number(award.goal)}`
		Sheet.text(sheet, left, y + h * 0.1, inner, count, {
			size = 15 * s,
			bold = done,
			colour = if done then Style.accentHigh else Style.dim,
			align = "right",
		})
		Sheet.text(sheet, left, y + h * 0.44, inner, award.words, { size = 14 * s, colour = Style.dim })
		local thick = math.max(2, 3 * s)
		Sheet.box(sheet, left, y + h - 12 * s, inner, thick, Style.line, 0.3)
		Sheet.box(sheet, left, y + h - 12 * s, inner * now / award.goal, thick, Style.accent)
	end
end

local function board(sheet: Sheet.Sheet, one: Boards.Board, rows: { Boards.Row }?, mine: number, at: Column)
	local s = at.s
	local y = Widgets.heading(sheet, at.x, at.y, at.w, s, one.name, one.words)
	local h = math.min(38 * s, (at.bottom - y - 50 * s) / Boards.ROWS)
	if rows == nil or #rows == 0 then
		local words = if rows then "Nobody is on this board yet" else "Loading"
		Sheet.text(sheet, at.x, y + 8 * s, at.w, words, { size = 16 * s, colour = Style.dim })
	end
	for i, row in rows or {} do
		if i > Boards.ROWS then
			break
		end
		local colour = if row.me then Style.accentHigh else Style.text
		Sheet.text(sheet, at.x, y + h * 0.2, 44 * s, tostring(i), { size = 16 * s, colour = Style.dim })
		Sheet.text(sheet, at.x + 44 * s, y + h * 0.2, at.w * 0.6, row.name, {
			size = 16 * s,
			bold = row.me,
			colour = colour,
		})
		Sheet.text(sheet, at.x, y + h * 0.2, at.w, Sheet.number(row.value), {
			size = 16 * s,
			bold = true,
			colour = if row.me then Style.accentHigh else Style.count,
			align = "right",
		})
		Sheet.box(sheet, at.x, y + h - 1, at.w, 1, Style.line, 0.5)
		y += h
	end
	line(sheet, at, at.bottom - 40 * s, 38 * s, "You", Sheet.number(mine))
end

function PlayerLayout.solve(view: View): Sheet.Sheet
	local sheet, area = Page.start(view.width, view.height)
	local s = area.s
	local progress = view.progress
	if progress then
		local all: Column = { x = area.x, y = area.y, w = area.w, bottom = area.bottom, s = s }
		local chips, on = {}, 1
		for i, tab in PlayerLayout.tabs do
			table.insert(chips, { text = tab.name, action = { name = "playerTab", arg = tab.id } })
			on = if tab.id == view.tab then i else on
		end
		local y = top(sheet, view, progress, all)
		y = Page.chips(sheet, area, area.x, y - 14 * s, math.min(area.w, 480 * s), #chips, chips, on) + 14 * s
		local w = (area.w - GAP * s * 2) / 3
		local function column(i: number): Column
			return { x = area.x + (i - 1) * (w + GAP * s), y = y, w = w, bottom = area.bottom, s = s }
		end
		local tab = view.tab or "raids"
		if tab == "awards" then
			awards(sheet, progress, { x = area.x, y = y, w = area.w, bottom = area.bottom, s = s })
		elseif tab == "boards" then
			for i, one in Boards.list do
				local rows = if view.boards then view.boards[one.id] or {} else nil
				board(sheet, one, rows, one.value(progress), column(i))
			end
		else
			skills(sheet, progress.skills, column(1))
			records(sheet, progress.record, column(2))
			last(sheet, progress.record, column(3))
		end
	else
		Sheet.text(sheet, area.x, area.y, area.w, "Loading", { size = 16 * s, colour = Style.dim })
	end
	Page.finish(sheet, view.width, view.height, {
		page = "player",
		marks = view.marks,
		notes = view.notes,
		news = view.news,
	})
	return sheet
end

return PlayerLayout
