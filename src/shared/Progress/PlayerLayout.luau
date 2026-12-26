--!strict
-- The profile page of the lobby: how the raids went, your records and the last
-- raids, with your soldier between them for real (Menu/Set); and as pages of
-- their own what you are good at, awards, and how you stand among everybody.
local Awards = require("./Awards")
local Boards = require("./Boards")
local Levels = require("./Levels")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Quests = require("./Quests")
local Record = require("./Record")
local Sheet = require("../Menu/Sheet")
local Skills = require("./Skills")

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

export type Tab = "raids" | "skills" | "awards" | "boards"

type Column = { x: number, y: number, w: number, bottom: number, s: number }

local PlayerLayout = {}

PlayerLayout.tabs = {
	{ id = "raids", name = "Overview" },
	{ id = "skills", name = "Skills" },
	{ id = "awards", name = "Awards" },
	{ id = "boards", name = "Best players" },
} :: { { id: Tab, name: string } }

function PlayerLayout.time(seconds: number): string
	local minutes = seconds // 60
	return if minutes >= 60 then `{minutes // 60} h {minutes % 60} min` else `{minutes} min`
end

-- What the multiplier means in words, such as "+12%".
local function percent(effect: number): string
	local change = math.floor(math.abs(effect - 1) * 100 + 0.5)
	return `{if effect < 1 then "-" else "+"}{change} %`
end

local function bar(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, share: number)
	local thick = math.max(2, math.floor(5 * s))
	Sheet.box(sheet, x, y, w, thick, Look.line, 0.3)
	Sheet.box(sheet, x, y, w * math.clamp(share, 0, 1), thick, Look.bone)
end

local function line(sheet: Sheet.Sheet, at: Column, y: number, h: number, name: string, value: string?)
	local s = at.s
	Page.word(sheet, at.x, y, at.w, h, s, name, { colour = if value then Look.text else Look.dim })
	Page.word(sheet, at.x, y, at.w, h, s, value or "Not yet", {
		bold = value ~= nil,
		colour = if value then Look.text else Look.dim,
		align = "right",
	})
	Sheet.box(sheet, at.x, y + h - 1, at.w, 1, Look.line, 0.5)
end

-- Who you are, and the raids in six numbers.
local function who(sheet: Sheet.Sheet, view: View, progress: Quests.Progress, at: Column): number
	local s, record = at.s, progress.record
	local now = Levels.of(progress.xp)
	local y = Look.words(sheet, at.x, at.y, at.w * 0.72, s, view.name, { size = 44, bold = true })
	Look.words(sheet, at.x, at.y + 12 * s, at.w, s, `Level {now.level}`, {
		size = 34,
		bold = true,
		align = "right",
	})
	y += 6 * s
	bar(sheet, at.x, y, at.w, s, if now.needed > 0 then now.into / now.needed else 1)
	y = Look.words(
		sheet,
		at.x,
		y + 12 * s,
		at.w,
		s,
		if now.needed > 0
			then `{Sheet.number(now.needed - now.into)} experience to level {now.level + 1}`
			else "The highest level there is",
		{ size = Look.small, colour = Look.dim }
	) + 20 * s
	local enemies, players = Record.killed(record)
	local out = if record.raids > 0 then math.floor(record.outs / record.raids * 100 + 0.5) else 0
	local done = 0
	for _, quest in Quests.list do
		done += if Quests.done(progress, quest.id) then 1 else 0
	end
	local figures = {
		{ Sheet.number(record.raids), "Raids" },
		{ `{out} %`, "Got out alive" },
		{ PlayerLayout.time(record.seconds), "In raids" },
		{ Sheet.number(enemies), "Enemies killed" },
		{ Sheet.number(players), "Players killed" },
		{ `{done}`, "Quests finished" },
	}
	local gap, h = math.floor(8 * s), math.floor(96 * s)
	local w = (at.w - gap * 2) // 3
	for i, one in figures do
		local x = at.x + (i - 1) % 3 * (w + gap)
		local top = math.floor(y) + (i - 1) // 3 * (h + gap)
		Look.surface(sheet, x, top, w, h)
		Look.words(sheet, x + 18 * s, top + 8 * s, w - 24 * s, s, one[1], { size = 38, bold = true })
		Look.words(sheet, x + 18 * s, top + 58 * s, w - 24 * s, s, one[2], {
			size = Look.small,
			colour = Look.dim,
		})
	end
	return math.floor(y) + 2 * (h + gap)
end

local function records(sheet: Sheet.Sheet, record: Record.State, at: Column)
	local s = at.s
	local function some(value: number, text: string): string?
		return if value > 0 then text else nil
	end
	local best = {
		{ "Raids survived in a row", some(record.bestStreak, `{record.bestStreak}`) },
		{ "Most brought out", some(record.bestFound, `{Sheet.number(record.bestFound)}`) },
		{ "Most kills in one raid", some(record.bestKills, `{record.bestKills}`) },
		{ "Farthest kill", some(record.farthest, `{record.farthest} m`) },
		{ "Kills with a headshot", some(record.heads, Sheet.number(record.heads)) },
		{ "Drifter runs", some(record.runs, `{record.runs}`) },
	}
	-- Side by side: your best, and the bosses.
	local gap = math.floor(32 * s)
	local w = (at.w - gap) // 2
	local left: Column = { x = at.x, y = at.y, w = w, bottom = at.bottom, s = s }
	local right: Column = { x = at.x + w + gap, y = at.y, w = w, bottom = at.bottom, s = s }
	local y = Look.heading(sheet, left.x, at.y, w, s, "Your best")
	Look.heading(sheet, right.x, at.y, w, s, "Bosses killed")
	local h = math.min(math.floor(52 * s), (at.bottom - y) // math.max(#best, #Record.BOSSES))
	for i, one in best do
		line(sheet, left, y + (i - 1) * h, h, one[1] :: string, one[2])
	end
	for i, boss in Record.BOSSES do
		local name = string.gsub(Quests.who[boss][1], "^the ", "The ")
		local count = record.kills[boss] or 0
		line(sheet, right, y + (i - 1) * h, h, name, some(count, `{count}`))
	end
end

local WORDS: { [Record.Outcome]: string } =
	{ extracted = "Got out", died = "Died", missing = "Ran out of time" }

local function last(sheet: Sheet.Sheet, record: Record.State, at: Column)
	local s = at.s
	local y = Look.heading(sheet, at.x, at.y, at.w, s, "Last raids", "Marks brought out")
	if #record.last == 0 then
		Look.words(sheet, at.x, y, at.w, s, "Your raids show up here", { colour = Look.dim })
		return
	end
	local gap = math.floor(6 * s)
	local h = math.min(math.floor(76 * s), (at.bottom - y) // Record.LAST - gap)
	for _, raid in record.last do
		local out = raid.outcome == "extracted"
		Look.surface(sheet, at.x, y, at.w, h)
		Sheet.box(sheet, at.x, y, math.max(3, math.floor(5 * s)), h, if out then Look.good else Look.bad)
		local x, w = at.x + math.floor(20 * s), at.w - math.floor(38 * s)
		Look.words(
			sheet,
			x,
			y + h // 2 - 31 * s,
			w,
			s,
			if out and raid.exit then raid.exit else WORDS[raid.outcome],
			{
				bold = true,
				colour = if out then Look.text else Look.dim,
			}
		)
		local kills = if raid.kills == 1 then "1 kill" else `{raid.kills} kills`
		Look.words(sheet, x, y + h // 2 + 1 * s, w, s, `{PlayerLayout.time(raid.time)}, {kills}`, {
			size = Look.small,
			colour = Look.dim,
		})
		if out then
			Page.word(sheet, x, y, w, h, s, Sheet.number(raid.found), {
				size = Look.head,
				bold = true,
				align = "right",
			})
		end
		y += h + gap
	end
end

local function skills(sheet: Sheet.Sheet, saved: Skills.Saved, at: Column)
	local s = at.s
	local y = Look.heading(sheet, at.x, at.y, at.w, s, "Skills", "They get better by using them") + 6 * s
	local gap = math.floor(14 * s)
	local rows = math.ceil(#Skills.list / 2)
	local w = (at.w - gap) // 2
	local h = math.floor(math.min(200 * s, (at.bottom - y - 50 * s) / rows - gap))
	for i, def in Skills.list do
		local level = Skills.level(saved, def.id)
		local points = if saved[def.id] then saved[def.id].points else 0
		local from, to = Skills.start(level), Skills.start(level + 1)
		local share = if level < Skills.MAX then math.clamp((points - from) / (to - from), 0, 1) else 1
		local left, top = at.x + (i - 1) % 2 * (w + gap), y + (i - 1) // 2 * (h + gap)
		Look.surface(sheet, left, top, w, h)
		local x, room = left + 26 * s, w - 52 * s
		Look.words(sheet, x, top + 18 * s, room, s, def.name, { size = 34, bold = true })
		Look.words(sheet, x, top + 10 * s, room, s, tostring(level), {
			size = 48,
			bold = true,
			align = "right",
			colour = if level > 0 then Look.text else Look.dim,
		})
		local effect = if level > 0 then `{def.what}, {percent(Skills.effect(saved, def.id))}` else def.what
		Look.words(sheet, x, top + 70 * s, room, s, effect, {
			colour = if level > 0 then Look.good else Look.text,
		})
		local how = string.lower(string.sub(def.how, 1, 1)) .. string.sub(def.how, 2)
		Look.words(
			sheet,
			x,
			top + 106 * s,
			room,
			s,
			`To train it: {how}`,
			{ size = Look.small, colour = Look.dim }
		)
		bar(sheet, x, top + h - 28 * s, room, s, share)
	end
	local under = y + rows * (h + gap)
	local rust = "Skills you don't use for a few days get rusty. Every tenth level stays."
	Look.words(sheet, at.x, under + 4 * s, at.w, s, rust, { size = Look.small, colour = Look.dim })
end

local ACROSS = 3

local function awards(sheet: Sheet.Sheet, progress: Quests.Progress, at: Column)
	local s = at.s
	local got = 0
	for _, award in Awards.list do
		local _, done = Awards.at(award, progress)
		got += if done then 1 else 0
	end
	local top = Look.heading(sheet, at.x, at.y, at.w, s, "Awards", `{got} of {#Awards.list}`) + 6 * s
	local gap = math.floor(10 * s)
	local rows = math.ceil(#Awards.list / ACROSS)
	local w = (at.w - gap * (ACROSS - 1)) // ACROSS
	local h = math.floor(math.min(112 * s, (at.bottom - top + gap) / rows - gap))
	for i, award in Awards.list do
		local x = at.x + (i - 1) % ACROSS * (w + gap)
		local y = top + (i - 1) // ACROSS * (h + gap)
		local now, done = Awards.at(award, progress)
		Look.surface(sheet, x, y, w, h)
		if done then
			Sheet.box(sheet, x, y, math.max(3, math.floor(5 * s)), h, Look.good)
		end
		local left, inner = x + 22 * s, w - 40 * s
		local middle = y + (h - 10 * s) / 2
		Look.words(sheet, left, middle - 30 * s, inner, s, award.name, {
			bold = true,
			colour = if now > 0 then Look.text else Look.dim,
		})
		local count = if done then "Done" else `{Sheet.number(now)} / {Sheet.number(award.goal)}`
		Look.words(sheet, left, middle - 30 * s, inner, s, count, {
			bold = done,
			colour = if done then Look.good else Look.dim,
			align = "right",
		})
		Look.words(sheet, left, middle, inner, s, award.words, { size = Look.small, colour = Look.dim })
		if not done then
			bar(sheet, left, y + h - 10 * s, inner, s, now / award.goal)
		end
	end
end

local function board(sheet: Sheet.Sheet, one: Boards.Board, rows: { Boards.Row }?, mine: number, at: Column)
	local s = at.s
	local y = Look.heading(sheet, at.x, at.y, at.w, s, one.name, one.words)
	local foot = math.floor(56 * s)
	local h = math.min(math.floor(48 * s), (at.bottom - y - foot - 8 * s) // Boards.ROWS)
	if rows == nil or #rows == 0 then
		local words = if rows then "Nobody is on this board yet" else "Loading"
		Look.words(sheet, at.x, y + 8 * s, at.w, s, words, { colour = Look.dim })
	end
	for i, row in rows or {} do
		if i > Boards.ROWS then
			break
		end
		if row.me then
			Sheet.box(sheet, at.x, y, at.w, h, Look.bone)
		end
		local colour = if row.me then Look.ink else Look.text
		local x, w = at.x + math.floor(12 * s), at.w - math.floor(24 * s)
		local numberW = math.floor(48 * s)
		Page.word(sheet, x, y, numberW, h, s, tostring(i), {
			colour = if row.me then Look.ink else Look.dim,
			bold = i <= 3,
		})
		Page.word(sheet, x + numberW, y, w * 0.6, h, s, row.name, {
			bold = row.me == true,
			colour = colour,
		})
		Page.word(sheet, x, y, w, h, s, Sheet.number(row.value), {
			bold = true,
			colour = colour,
			align = "right",
		})
		Sheet.box(sheet, at.x, y + h - 1, at.w, 1, Look.line, 0.5)
		y += h
	end
	local top = at.bottom - foot
	Look.surface(sheet, at.x, top, at.w, foot)
	local inner: Column =
		{ x = at.x + math.floor(12 * s), y = top, w = at.w - math.floor(24 * s), bottom = at.bottom, s = s }
	Page.word(sheet, inner.x, top, inner.w, foot, s, "You")
	Page.word(sheet, inner.x, top, inner.w, foot, s, Sheet.number(mine), { bold = true, align = "right" })
end

function PlayerLayout.solve(view: View): Sheet.Sheet
	local progress, tab = view.progress, view.tab or "raids"
	local sheet, area = Page.start(
		view.width,
		view.height,
		if progress and tab == "raids" then { 800, 1272 } else nil,
		Page.VEIL
	)
	local s, px = area.s, area.px
	if progress then
		local tabs, on = {}, 1
		for i, one in PlayerLayout.tabs do
			table.insert(
				tabs,
				{ text = one.name, action = { name = "playerTab", arg = one.id } :: Sheet.Action }
			)
			on = if one.id == tab then i else on
		end
		local y = Page.tabs(sheet, area.x, area.y, px(790), s, tabs, on) + px(24)
		local function column(from: number, w: number, top: number?): Column
			return { x = area.x + px(from), y = top or y, w = px(w), bottom = area.bottom, s = s }
		end
		if tab == "skills" then
			skills(sheet, progress.skills, column(0, Page.WIDTH))
		elseif tab == "awards" then
			awards(sheet, progress, column(0, Page.WIDTH))
		elseif tab == "boards" then
			local gap = 40
			local w = (Page.WIDTH - gap * (#Boards.list - 1)) / #Boards.list
			for i, one in Boards.list do
				local rows = if view.boards then view.boards[one.id] else nil
				board(sheet, one, rows, one.value(progress), column((i - 1) * (w + gap), w))
			end
		else
			local under = who(sheet, view, progress, column(0, 790))
			records(sheet, progress.record, column(0, 790, under + px(20)))
			last(sheet, progress.record, column(1214, 634, area.y))
		end
	else
		Page.loading(sheet, area)
	end
	Page.finish(sheet, view.width, view.height, {
		page = "player",
		title = "Profile",
		marks = view.marks,
		notes = view.notes,
		news = view.news,
	})
	return sheet
end

return PlayerLayout
