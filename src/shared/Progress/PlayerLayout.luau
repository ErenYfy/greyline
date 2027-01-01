--!strict
-- The profile page of the lobby: your soldier on the left for real (Menu/Set) with
-- who they are, and beside them everything your raids came to; and as pages of
-- their own what you are good at, awards, and how you stand among everybody. It
-- uses a wide screen up to its edges.
local Awards = require("./Awards")
local Boards = require("./Boards")
local Features = require("../Features")
local Items = require("../Items")
local Levels = require("./Levels")
local Letters = require("../Menu/Letters")
local Look = require("../Menu/Look")
local Mastery = require("./Mastery")
local Page = require("../Menu/Page")
local Quests = require("./Quests")
local Record = require("./Record")
local Set = require("../Menu/Set")
local Sheet = require("../Menu/Sheet")
local Shown = require("../Inventory/Shown")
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
	day: number?, -- days since 1970
	boards: { [string]: { Boards.Row } }?, -- nil until the server answered
	slow: boolean?, -- it should have by now
}

export type Tab = "raids" | "skills" | "guns" | "awards" | "boards"

type Column = { x: number, y: number, w: number, bottom: number, s: number }

local PlayerLayout = {}

PlayerLayout.tabs = {
	{ id = "raids", name = "Overview" },
	{ id = "skills", name = "Skills" },
	{ id = "guns", name = "Guns" },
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
	return `{if effect < 1 then "−" else "+"}{change} %`
end

local function bar(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, share: number)
	local thick = math.max(2, math.floor(5 * s))
	Sheet.box(sheet, x, y, w, thick, Look.line, 0.3)
	Sheet.box(sheet, x, y, w * math.clamp(share, 0, 1), thick, Look.bone)
end

local function line(
	sheet: Sheet.Sheet,
	at: Column,
	y: number,
	h: number,
	name: string,
	value: string?,
	none: string
)
	local s = at.s
	Page.word(sheet, at.x, y, at.w, h, s, name, { colour = if value then Look.text else Look.dim })
	Page.word(sheet, at.x, y, at.w, h, s, value or none, {
		bold = value ~= nil,
		colour = if value then Look.text else Look.dim,
		align = "right",
	})
	Sheet.box(sheet, at.x, y + h - 1, at.w, 1, Look.line, 0.5)
end

-- Under your soldier: name, level and how far it is to the next one.
local function who(sheet: Sheet.Sheet, view: View, progress: Quests.Progress, at: Column)
	local s = at.s
	local now = Levels.of(progress.xp)
	local h = at.bottom - at.y
	Look.surface(sheet, at.x, at.y, at.w, h)
	Sheet.box(sheet, at.x, at.y, h, h, Look.cell, 0.1)
	Look.words(sheet, at.x, at.y + 8 * s, h, s, "Level", {
		size = Look.small,
		colour = Look.dim,
		align = "middle",
	})
	Look.words(sheet, at.x, at.y + 34 * s, h, s, tostring(now.level), {
		size = 66,
		bold = true,
		align = "middle",
	})
	local pad = math.floor(22 * s)
	local x, w = at.x + h + pad, at.w - h - pad * 2
	Page.fit(sheet, x, at.y + 10 * s, w, 50 * s, s, view.name, { size = 40, bold = true })
	bar(sheet, x, at.y + 70 * s, w, s, if now.needed > 0 then now.into / now.needed else 1)
	Look.words(
		sheet,
		x,
		at.y + 84 * s,
		w,
		s,
		if now.needed > 0
			then `{Sheet.number(now.needed - now.into)} experience to level {now.level + 1}`
			else "The highest level there is",
		{ size = Look.small, colour = Look.dim }
	)
end

-- The raids in six numbers, side by side.
local function figures(sheet: Sheet.Sheet, progress: Quests.Progress, at: Column): number
	local s, record = at.s, progress.record
	local enemies, players = Record.killed(record)
	local out = if record.raids > 0 then math.floor(record.outs / record.raids * 100 + 0.5) else 0
	local done = 0
	if Features.quests then
		for _, quest in Quests.list do
			done += if Quests.done(progress, quest.id) then 1 else 0
		end
	else
		for _ in Awards.reached(progress) do
			done += 1
		end
	end
	local list = {
		{ Sheet.number(record.raids), "Raids" },
		{ `{out} %`, "Survived" },
		{ PlayerLayout.time(record.seconds), "In raids" },
		{ Sheet.number(enemies), "Enemies killed" },
		{ Sheet.number(players), "Players killed" },
		{ `{done}`, if Features.quests then "Quests finished" else "Awards" },
	}
	local gap, h = math.floor(8 * s), math.floor(104 * s)
	local w = (at.w - gap * (#list - 1)) // #list
	for i, one in list do
		local x = at.x + (i - 1) * (w + gap)
		Look.surface(sheet, x, at.y, w, h)
		Page.fit(sheet, x + 16 * s, at.y + 8 * s, w - 24 * s, 54 * s, s, one[1], { size = 40, bold = true })
		Look.words(sheet, x + 16 * s, at.y + 66 * s, w - 20 * s, s, one[2], {
			size = Look.small,
			colour = Look.dim,
		})
	end
	return at.y + h
end

type Fact = { string? }

-- What came of the raids, the fights and the bosses, in three lists.
local function facts(sheet: Sheet.Sheet, record: Record.State, at: Column): number
	local s = at.s
	local function some(value: number, text: string?): string?
		return if value > 0 then text or Sheet.number(value) else nil
	end
	local enemies, players = Record.killed(record)
	local through = record.through or 0
	local kills, died = enemies + players, record.raids - record.outs - record.missing - through
	local function share(value: number, of: number): string
		return `{Sheet.number(value)}  ·  {math.floor(value / math.max(1, of) * 100 + 0.5)} %`
	end
	local function each(value: number, of: number): string
		return string.format("%.1f", value / math.max(1, of))
	end
	local bosses: { Fact } = {}
	for _, boss in Record.BOSSES do
		local name = string.gsub(Quests.who[boss][1], "^the ", "The ")
		table.insert(bosses, { name, some(record.kills[boss] or 0) })
	end
	local lists: { { name: string, facts: { Fact } } } = {
		{
			name = "Raids",
			facts = {
				{ "Survived", some(record.outs) },
				{ "Died", some(died) },
				{ "Missing", some(record.missing) },
				{ "Run through", some(through) },
				{ "Most survived in a row", some(record.bestStreak) },
				{ "Most brought out", some(record.bestFound) },
				{ "Drifter runs", some(record.runs) },
			},
		},
		{
			name = "Fights",
			facts = {
				{ "Kills in a raid", some(kills, each(kills, record.raids)) },
				{ "Kills for each death", some(kills, each(kills, died)) },
				{ "With a headshot", some(record.heads, share(record.heads, kills)) },
				{ "Most in one raid", some(record.bestKills) },
				{ "Farthest kill", some(record.farthest, `{record.farthest} m`) },
				{ "Drifters killed", some(record.kills.drifter or 0) },
			},
		},
		{ name = "Bosses killed", facts = bosses },
	}
	local gap = math.floor(32 * s)
	local w = (at.w - gap * 2) // 3
	local most = #lists[1].facts
	local h = math.floor(264 * s / most)
	local y = at.y
	for i, list in lists do
		local column: Column = { x = at.x + (i - 1) * (w + gap), y = at.y, w = w, bottom = at.bottom, s = s }
		y = Look.heading(sheet, column.x, at.y, w, s, list.name)
		for n, fact in list.facts do
			line(
				sheet,
				column,
				y + (n - 1) * h,
				h,
				fact[1] :: string,
				fact[2],
				if list.facts == bosses then "Not yet" else "0"
			)
		end
	end
	return y + most * h
end

local WORDS: { [Record.Outcome]: string } = { extracted = "Survived", died = "Died", missing = "Missing" }

-- The last raids as a table, the newest on top.
local function last(sheet: Sheet.Sheet, area: Page.Area, record: Record.State, at: Column)
	local s, px = at.s, area.px
	local y = Look.heading(sheet, at.x, at.y, at.w, s, "Last raids")
	local pad = px(16)
	-- Where each column ends, in shares of the table.
	local names = { "Result", "Way out", "Time", "Kills", "Brought out" }
	local starts, ends = { 0, 0.25, 0.52, 0.68, 0.79 }, { 0.25, 0.52, 0.67, 0.78, 1 }
	local titles: { Page.Title } = {}
	for i, name in names do
		local from = pad + (at.w - pad * 2) * starts[i]
		table.insert(
			titles,
			{
				at = from,
				w = pad + (at.w - pad * 2) * ends[i] - from,
				text = name,
				align = if i > 2 then "right" else "left",
			} :: Page.Title
		)
	end
	local top = px(36)
	Page.titles(sheet, area, at.x, y, at.w, top, titles)
	y += top
	local h = (at.bottom - y) // Record.LAST
	for i = 1, Record.LAST do
		local raid = record.last[i]
		Page.row(sheet, at.x, y, at.w, h, i % 2 == 1)
		if raid then
			local out = raid.outcome == "extracted"
			Sheet.box(
				sheet,
				at.x,
				y,
				math.max(3, px(5)),
				h - 1,
				if raid.through then Look.dim elseif out then Look.good else Look.bad
			)
			local words = {
				if raid.through then "Run through" else WORDS[raid.outcome],
				if out and raid.exit then raid.exit else "",
				PlayerLayout.time(raid.time),
				tostring(raid.kills),
				if out then Sheet.number(raid.found) else "Nothing",
			}
			for n, title in titles do
				Page.fit(sheet, at.x + title.at, y, title.w, h, s, words[n], {
					size = math.min(Look.body, h / s * 0.66),
					bold = n == 1 or n == 5 and out,
					colour = if out or n == 1 then Look.text else Look.dim,
					align = title.align,
				})
			end
		elseif i == 1 then
			Page.word(sheet, at.x + pad, y, at.w - pad * 2, h, s, "Your raids show up here", {
				colour = Look.dim,
			})
		end
		y += h
	end
end

type Near = { award: Awards.Award, now: number, place: number }

-- How far it is, with thousands and millions kept short.
local function far(award: Awards.Award, now: number): string
	local goal = award.goal
	if goal < 100000 then
		return `{Sheet.number(now)} / {Sheet.number(goal)}`
	end
	return `{now // 1000}k / {if goal >= 1e6 then `{goal / 1e6}m` else `{goal // 1000}k`}`
end

-- The picture of an award, square, at the left of its row.
local function sign(sheet: Sheet.Sheet, award: Awards.Award, x: number, y: number, h: number, bright: boolean)
	Sheet.box(sheet, x + 1, y + 1, h - 2, h - 2, Look.cell, 0.1)
	table.insert(
		sheet,
		{
			x = x,
			y = y,
			w = h,
			h = h,
			picture = Awards.pictures[award.id],
			pad = 0.12,
			fade = if bright then nil else 0.3,
		} :: Sheet.Element
	)
end

-- The awards you are closest to, and the way to all of them.
local function nearest(sheet: Sheet.Sheet, progress: Quests.Progress, at: Column)
	local s = at.s
	local got = 0
	local open: { Near } = {}
	for i, award in Awards.all() do
		local now, done = Awards.at(award, progress)
		if done then
			got += 1
		else
			table.insert(open, { award = award, now = now, place = i })
		end
	end
	table.sort(open, function(a: Near, b: Near)
		local one, two = a.now / a.award.goal, b.now / b.award.goal
		return if one == two then a.place < b.place else one > two
	end)
	local y = Look.heading(sheet, at.x, at.y, at.w, s, "Next awards", `{got} of {#Awards.all()}`)
	local button, gap = math.floor(48 * s), math.floor(6 * s)
	-- A taller screen shows more of them, not bigger ones.
	local rows = math.max(4, math.floor((at.bottom - button - y) / (100 * s + gap)))
	local h = (at.bottom - button - y) // rows - gap
	for i = 1, math.min(rows, #open) do
		local award, now = open[i].award, open[i].now
		Look.surface(sheet, at.x, y, at.w, h)
		local square = math.floor(math.min(h, 96 * s))
		sign(sheet, award, at.x, y + (h - square) // 2, square, true)
		local x, w = at.x + square + 14 * s, at.w - square - 28 * s
		local top = y + (h - 72 * s) / 2
		local count = far(award, now)
		local countW = Look.width(count, Look.small, s)
		Page.fit(sheet, x, top, w - countW, 30 * s, s, award.name, { bold = true })
		Page.word(
			sheet,
			x,
			top,
			w,
			30 * s,
			s,
			count,
			{ size = Look.small, colour = Look.dim, align = "right" }
		)
		Page.fit(sheet, x, top + 31 * s, w, 25 * s, s, award.words, { size = Look.small, colour = Look.dim })
		bar(sheet, x, top + 65 * s, w, s, now / award.goal)
		y += h + gap
	end
	Look.button(sheet, at.x, at.bottom - button, at.w, button, s, {
		text = "All awards",
		middle = true,
		action = { name = "playerTab", arg = "awards" },
	})
end

-- What of it changes, where that isn't clear from the skill's words.
local OF: { [string]: string } = { medic = " time", hands = " time", search = " time" }

-- What everybody knows of each skill.
local LIKE: { [string]: string } = {
	endurance = "energy_voltra",
	strength = "fuel_canister",
	recoil = "ar556_sentry",
	medic = "medkit_field",
	hands = "mag_ar556_30",
	search = "case_items",
}

-- Fifty steps in groups of ten: the end of each group is never lost again.
local function steps(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, s: number, level: number)
	local between = math.max(2, math.floor(8 * s))
	local group = (w - between * (Skills.MAX // Skills.KEEP - 1)) / (Skills.MAX // Skills.KEEP)
	local thin = math.max(1, math.floor(2 * s))
	local each = (group + thin) / Skills.KEEP
	for i = 0, Skills.MAX - 1 do
		local left = x + i // Skills.KEEP * (group + between) + i % Skills.KEEP * each
		local on = i < level
		Sheet.box(
			sheet,
			math.floor(left),
			y,
			math.max(1, math.floor(each - thin)),
			h,
			if on then Look.bone else Look.line,
			if on then nil else 0.4
		)
	end
end

local function skills(sheet: Sheet.Sheet, view: View, saved: Skills.Saved, at: Column)
	local s = at.s
	local gap, across = math.floor(14 * s), 3
	local y = Look.heading(
		sheet,
		at.x,
		at.y,
		at.w,
		s,
		"Skills",
		"They get better by using them, and rusty without. Every tenth level stays."
	) + 4 * s
	local rows = math.ceil(#Skills.list / across)
	local w = (at.w - gap * (across - 1)) // across
	local h = math.floor((at.bottom - y + gap) / rows - gap)
	for i, def in Skills.list do
		local level = Skills.level(saved, def.id)
		local points = if saved[def.id] then saved[def.id].points else 0
		local from, to = Skills.start(level), Skills.start(level + 1)
		local top = level >= Skills.MAX
		local left, up = at.x + (i - 1) % across * (w + gap), math.floor(y) + (i - 1) // across * (h + gap)
		Look.surface(sheet, left, up, w, h)
		local pad = math.floor(22 * s)
		local x, room = left + pad, w - pad * 2
		local picture = math.floor(112 * s)
		Look.slot(sheet, x, up + pad, picture, picture, s, { label = "" })
		table.insert(
			sheet,
			{
				x = x,
				y = up + pad,
				w = picture,
				h = picture,
				picture = LIKE[def.id],
				pad = 0.14,
				fade = if level > 0 then nil else 0.5,
			} :: Sheet.Element
		)
		local beside = x + picture + math.floor(20 * s)
		local levelW = math.floor(120 * s)
		local words = left + w - pad - levelW - beside
		Page.fit(sheet, beside, up + pad, words, 44 * s, s, def.name, { size = 34, bold = true })
		for n, text in Look.lines(def.what, words, Look.body, s) do
			Look.words(sheet, beside, up + pad + (46 + (n - 1) * 29) * s, words, s, text)
		end
		Look.words(sheet, left + w - pad - levelW, up + pad - 10 * s, levelW, s, tostring(level), {
			size = 72,
			bold = true,
			align = "right",
			colour = if level > 0 then Look.text else Look.dim,
		})
		Look.words(sheet, left + w - pad - levelW, up + pad + 74 * s, levelW, s, `of {Skills.MAX}`, {
			size = Look.small,
			align = "right",
			colour = Look.dim,
		})
		-- What stands under it keeps to the bottom, however high a tile is.
		local low = up + h - pad
		local how = string.lower(string.sub(def.how, 1, 1)) .. string.sub(def.how, 2)
		Page.fit(sheet, x, low - 26 * s, room, 26 * s, s, `To train it: {how}`, {
			size = Look.small,
			colour = Look.dim,
		})
		local rest = if view.day then Skills.rest(saved, def.id, view.day) else nil
		local note = if top
			then "The highest level"
			else `{Sheet.number(to - points)} points to level {level + 1}`
		bar(
			sheet,
			x,
			low - 46 * s,
			room,
			s,
			if top then 1 else math.clamp((points - from) / (to - from), 0, 1)
		)
		Look.words(sheet, x, low - 78 * s, room, s, note, { size = Look.small })
		if rest then
			local days = if rest == 1 then "1 day" else `{rest} days`
			Look.words(
				sheet,
				x,
				low - 78 * s,
				room,
				s,
				if rest > 0 then `Rusty in {days}` else "Getting rusty",
				{
					size = Look.small,
					align = "right",
					colour = if rest > 0 then Look.dim else Look.amber,
				}
			)
		end
		steps(sheet, x, low - 112 * s, room, math.floor(18 * s), s, level)
		-- In the middle: what it does now, and what it can do.
		local best: Skills.Saved = { [def.id] = { points = Skills.start(Skills.MAX), day = 0 } }
		-- The next level that is never lost again.
		local step = math.min(Skills.MAX, (level // Skills.KEEP + 1) * Skills.KEEP)
		local after: Skills.Saved = { [def.id] = { points = Skills.start(step), day = 0 } }
		local of = OF[def.id] or ""
		local values = {
			{ "Now", if level > 0 then `{percent(Skills.effect(saved, def.id))}{of}` else "Nothing yet" },
			{ `At level {step}`, `{percent(Skills.effect(after, def.id))}{of}` },
			{ `At level {Skills.MAX}`, `{percent(Skills.effect(best, def.id))}{of}` },
		}
		local first = up + pad + picture
		local middle = first + (low - 112 * s - first - 62 * s) / 2
		if step == Skills.MAX then
			table.remove(values)
		end
		for n, value in values do
			local px = x + (n - 1) * room / 3
			Look.words(sheet, px, middle, room / 3, s, value[1], { size = Look.small, colour = Look.dim })
			Look.words(sheet, px, middle + 26 * s, room / 3, s, value[2], {
				size = 30,
				bold = true,
				colour = if n > 1 then Look.dim elseif level > 0 then Look.good else Look.dim,
			})
		end
	end
end

local ACROSS = 3

local function awards(sheet: Sheet.Sheet, progress: Quests.Progress, at: Column)
	local s = at.s
	local got = 0
	for _, award in Awards.all() do
		local _, done = Awards.at(award, progress)
		got += if done then 1 else 0
	end
	local top = Look.heading(sheet, at.x, at.y, at.w, s, "Awards", `{got} of {#Awards.all()}`) + 6 * s
	local gap = math.floor(10 * s)
	local rows = math.ceil(#Awards.all() / ACROSS)
	local w = (at.w - gap * (ACROSS - 1)) // ACROSS
	local h = math.floor(math.min(112 * s, (at.bottom - top + gap) / rows - gap))
	for i, award in Awards.all() do
		local x = at.x + (i - 1) % ACROSS * (w + gap)
		local y = top + (i - 1) // ACROSS * (h + gap)
		local now, done = Awards.at(award, progress)
		Look.surface(sheet, x, y, w, h)
		sign(sheet, award, x, y, h, done)
		if done then
			Sheet.box(sheet, x, y, math.max(3, math.floor(5 * s)), h, Look.good)
		end
		local left, inner = x + h + 16 * s, w - h - 34 * s
		local middle = y + (h - 10 * s) / 2
		Look.words(sheet, left, middle - 30 * s, inner, s, award.name, {
			bold = true,
			colour = if now > 0 then Look.text else Look.dim,
		})
		local count = if done then "Done" else far(award, now)
		Look.words(sheet, left, middle - 30 * s, inner, s, count, {
			bold = done,
			colour = if done then Look.good else Look.dim,
			align = "right",
		})
		Page.fit(
			sheet,
			left,
			middle - 2 * s,
			inner,
			28 * s,
			s,
			award.words,
			{ size = Look.small, colour = Look.dim }
		)
		if not done then
			bar(sheet, left, y + h - 10 * s, inner, s, now / award.goal)
		end
	end
end

type Known = { id: string, name: string, kills: number }

local all: { Items.Def } = {}
for _, def in Items.list do
	if def.gun then
		table.insert(all, def)
	end
end

-- Every gun there is, the ones they fought with most first.
local function known(record: Record.State): { Known }
	local list: { Known } = {}
	for _, def in all do
		table.insert(list, { id = def.id, name = def.short, kills = Mastery.kills(record, def.id) })
	end
	table.sort(list, function(a: Known, b: Known): boolean
		if a.kills ~= b.kills then
			return a.kills > b.kills
		end
		return a.name < b.name
	end)
	return list
end

local GUNS_ACROSS = 6

local function guns(sheet: Sheet.Sheet, record: Record.State, at: Column)
	local s = at.s
	local list = known(record)
	local used = 0
	for _, gun in list do
		used += if gun.kills > 0 then 1 else 0
	end
	local top = Look.heading(sheet, at.x, at.y, at.w, s, "Guns", `{used} of {#list} used`) + 6 * s
	local parts = {}
	for i, level in Mastery.LEVELS do
		if i > 1 then
			table.insert(parts, `{level.kills} kills {percent(level.time)}`)
		end
	end
	Look.words(
		sheet,
		at.x,
		at.y + 5 * s,
		at.w,
		s,
		`Time to reload and to clear a jam:  {table.concat(parts, "  ·  ")}`,
		{ size = Look.small, colour = Look.dim, align = "middle" }
	)
	local gap = math.floor(8 * s)
	local rows = math.ceil(#list / GUNS_ACROSS)
	local w = (at.w - gap * (GUNS_ACROSS - 1)) // GUNS_ACROSS
	local h = math.floor(math.min(160 * s, (at.bottom - top + gap) / rows - gap))
	for i, gun in list do
		local x = at.x + (i - 1) % GUNS_ACROSS * (w + gap)
		local y = top + (i - 1) // GUNS_ACROSS * (h + gap)
		local level = Mastery.levelOf(gun.kills)
		local on, pad = gun.kills > 0, math.floor(12 * s)
		if on then
			Sheet.box(sheet, x, y, w, h, Look.sorts.gun)
		else
			Look.surface(sheet, x, y, w, h)
		end
		local side = math.floor(w * 0.36) -- for the words
		table.insert(
			sheet,
			{
				x = x + side,
				y = y,
				w = w - side - pad // 2,
				h = h - 4 * s,
				picture = gun.id,
				gun = Shown.new(gun.id),
				pad = 0.02,
				fade = if on then nil else 0.65,
			} :: Sheet.Element
		)
		local middle = y + h / 2
		local colour = if on then Look.text else Look.dim
		local inner = side - pad
		Page.fit(
			sheet,
			x + pad,
			middle - 31 * s,
			inner,
			30 * s,
			s,
			gun.name,
			{ bold = true, colour = colour }
		)
		local next = Mastery.LEVELS[level + 1]
		local count = if next then `{gun.kills}/{next.kills}` else tostring(gun.kills)
		local known = `Level {level}`
		-- In a small window there is no room for both.
		if Letters.width(`{known} {count}`, Look.small * s) > side - pad then
			known = tostring(level)
		end
		Look.words(sheet, x + pad, middle, w, s, if on then known else "Not used", {
			size = Look.small,
			colour = if level > 1 then Look.good else Look.dim,
		})
		if on then
			Look.words(sheet, x, middle, side, s, count, { size = Look.small, align = "right" })
			local from = Mastery.LEVELS[level].kills
			bar(sheet, x, y + h - 5 * s, w, s, if next then (gun.kills - from) / (next.kills - from) else 1)
		end
		Look.lookup(sheet, x, y, w, h, gun.id)
	end
end

local function board(
	sheet: Sheet.Sheet,
	one: Boards.Board,
	rows: { Boards.Row }?,
	slow: boolean,
	mine: number,
	at: Column
)
	local s = at.s
	local y = Look.heading(sheet, at.x, at.y, at.w, s, one.name, one.words)
	local foot = math.floor(56 * s)
	local h = math.min(math.floor(48 * s), (at.bottom - y - foot - 8 * s) // Boards.ROWS)
	if rows == nil or #rows == 0 then
		local words = if rows
			then "Nobody is on this board yet"
			elseif slow then "It can't be reached right now"
			else "Loading"
		for i = 1, Boards.ROWS do -- the places are there, only empty
			Page.row(sheet, at.x, y + (i - 1) * h, at.w, h, i % 2 == 1)
		end
		Page.word(sheet, at.x + math.floor(12 * s), y, at.w, h, s, words, { colour = Look.dim })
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

local GAP = 36 -- free beside your soldier
local PLATE = 124 -- your name under them

-- How much wider than usual the page is, and how wide its left side with your soldier.
local function sides(width: number, height: number): (number, number)
	local wider = Page.wider(width, height)
	return wider, 620 + wider * 0.3
end

-- Where on the screen your soldier stands: over your name.
function PlayerLayout.soldier(width: number, height: number): Set.Shot
	local s = math.min(width / 1920, height / 1080)
	local wider, mine = sides(width, height)
	local top, bottom = (Look.NAV + 40) * s, height - (Look.NAV + 20 + PLATE + 26) * s
	-- No wider than their side: with a gun they are three quarters as wide as they are high.
	local tall = math.min(bottom - top, mine * s / 0.8)
	return {
		x = (width / 2 - (Page.WIDTH + wider) / 2 * s + mine / 2 * s) / width,
		top = (bottom - tall) / height,
		bottom = bottom / height,
		field = 32,
		turn = 3,
		tip = -4,
	}
end

function PlayerLayout.solve(view: View): Sheet.Sheet
	local progress, tab = view.progress, view.tab or "raids"
	local s = math.min(view.width / 1920, view.height / 1080)
	local wider, mine = sides(view.width, view.height)
	local sheet, area = Page.start(
		view.width,
		view.height,
		if progress and tab == "raids" then { 0, Look.EDGE + mine + 30 } else nil,
		Page.VEIL
	)
	local px = area.px
	local whole = Page.WIDTH + wider
	if progress then
		local y = area.y
		local function column(from: number, w: number, top: number?, bottom: number?): Column
			return { x = area.x + px(from), y = top or y, w = px(w), bottom = bottom or area.bottom, s = s }
		end
		if tab == "skills" then
			skills(sheet, view, progress.skills, column(0, whole))
		elseif tab == "guns" then
			guns(sheet, progress.record, column(0, whole))
		elseif tab == "awards" then
			awards(sheet, progress, column(0, whole))
		elseif tab == "boards" then
			local gap = 40
			local w = (whole - gap * (#Boards.list - 1)) / #Boards.list
			for i, one in Boards.list do
				local rows = if view.boards then view.boards[one.id] or {} else nil
				board(
					sheet,
					one,
					rows,
					view.slow == true,
					one.value(progress),
					column((i - 1) * (w + gap), w)
				)
			end
		else
			who(sheet, view, progress, column(0, mine, area.bottom - px(PLATE)))
			local from = mine + GAP
			local w = whole - from
			local under = figures(sheet, progress, column(from, w, area.y))
			under = facts(sheet, progress.record, column(from, w, under + px(22))) + px(22)
			local list = w * 0.64
			last(sheet, area, progress.record, column(from, list, under))
			nearest(sheet, progress, column(from + list + 24, w - list - 24, under))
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
	local tabs, on = {}, 1
	for i, one in PlayerLayout.tabs do
		table.insert(tabs, { text = one.name, action = { name = "playerTab", arg = one.id } :: Sheet.Action })
		on = if one.id == tab then i else on
	end
	if progress then
		Page.chips(sheet, area.x, s, "Profile", tabs, on)
	end
	return sheet
end

return PlayerLayout
