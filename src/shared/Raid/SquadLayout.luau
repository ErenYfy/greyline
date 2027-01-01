--!strict
-- The squad before a raid: who is in it, who wants you in theirs, and who is here
-- to be asked.
local Friends = require("./Friends")
local Going = require("./Going")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Rules = require("./Rules")
local Set = require("../Menu/Set")
local Sheet = require("../Menu/Sheet")

type View = Going.View

local SquadLayout = {}

local GAP = 8

-- "Mika" with how far they are in front of it. Returns where the name starts.
local function level(sheet: Sheet.Sheet, x: number, y: number, h: number, s: number, of: number?): number
	if of == nil then
		return x
	end
	Page.word(sheet, x, y, 44 * s, h, s, tostring(of), { size = Look.small, colour = Look.dim })
	return x + 40 * s
end

-- Returns where the next thing can start, like the others here.
function SquadLayout.draw(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	x: number,
	y: number,
	w: number,
	seen: number? -- whose card is open
): number
	local s, px = area.s, area.px
	local h = px(56)
	y = Look.heading(sheet, x, y, w, s, "Squad", `{#view.squad} of {Rules.SQUAD}`)
	for i = 1, Rules.SQUAD do
		local member = view.squad[i]
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = Look.panel,
				fade = if member then 0.1 else 0.5,
				line = if member and member.id == seen then Look.bone else Look.line,
				action = if member and not member.away then { name = "look", arg = member.id } else nil,
			} :: Sheet.Element
		)
		if member == nil then
			Page.word(
				sheet,
				x + px(18),
				y,
				w - px(36),
				h,
				s,
				"Free place",
				{ colour = Look.dim, fade = 0.35 }
			)
			y += h + px(GAP)
			continue
		end
		local note, colour = "Not ready", Look.amber
		if member.away then
			note = if member.elsewhere then "In another lobby" else "In a raid"
		elseif member.id == view.leader then
			note, colour = "Leader", Look.text
		elseif member.ready then
			note, colour = "Ready", Look.good
		end
		local go = view.follow == member.id and view.queue == nil
		local kick = not go and view.leader == view.me and member.id ~= view.me and view.queue == nil
		local room = if kick or go then px(118) else 0
		if member.ready or member.id == view.leader then
			Sheet.box(sheet, x, y, px(5), h, colour)
		end
		local from = level(sheet, x + px(18), y, h, s, member.level)
		local free = x + w - from - room - px(26) - Look.width(note, Look.body, s)
		-- The soldier first, and small beside it whose it is on Roblox.
		local first = member.soldier or member.name
		local long = Look.width(first, Look.body, s) * 1.05
		local rest = free - long - px(10)
		local both = first ~= member.name and rest > px(60)
		Page.word(sheet, from, y, if both then long else free, h, s, first, {
			size = if long > free then 21 else nil,
			bold = true,
		})
		if both then
			Page.word(
				sheet,
				from + px(10) + long,
				y,
				rest,
				h,
				s,
				member.name,
				{ size = 20, colour = Look.dim }
			)
		end
		Page.word(sheet, x + px(18), y, w - room - px(34), h, s, note, { colour = colour, align = "right" })
		if kick then
			Look.button(sheet, x + w - px(112), y + px(8), px(104), h - px(16), s, {
				text = "Remove",
				size = 22,
				middle = true,
				quiet = true,
				action = { name = "kick", arg = member.id },
			})
		elseif go then
			Look.button(sheet, x + w - px(112), y + px(8), px(104), h - px(16), s, {
				text = "Go there",
				size = 22,
				middle = true,
				action = { name = "follow", arg = nil },
			})
		end
		y += h + px(GAP)
	end
	return y
end

-- Who it is that stands beside you, at their feet.
function SquadLayout.names(sheet: Sheet.Sheet, view: View, screen: Going.Screen, s: number)
	local stage = Going.stage(view, screen)
	for _, mate in stage.mates or {} do
		if mate.back > 4 then
			continue -- whoever stands behind the others has no feet to be seen
		end
		local x, y = Set.feet(stage.shot, screen.width / screen.height, mate.side, mate.back)
		local member = mate.member
		local name = member.soldier or member.name
		local w, h = math.min(260 * s, Look.width(name, Look.body, s) * 1.1 + 8 * s), 30 * s
		local left, top = x * screen.width - w / 2, y * screen.height + 6 * s
		Look.shade(sheet, left + w / 2, top, Look.width(name, Look.body, s) + 40 * s, h, "middle", 0.3)
		Page.fit(sheet, left, top, w, h, s, name, { bold = true, align = "middle" })
	end
end

local function asks(person: Going.Person, short: boolean?): string
	local who = `{person.name}{if person.level then `, level {person.level},` else ""}`
	return `{who} {if short then "invites you" else "wants you in their squad"}`
end

-- The first of them in one row, for the pages where there's no room for more.
function SquadLayout.invite(
	sheet: Sheet.Sheet,
	view: View,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number
)
	local person = view.invites[1]
	if person == nil then
		return
	end
	local button, gap = 96 * s, 6 * s
	local middle, high = y + gap, h - gap * 2
	Sheet.box(sheet, x, y, w, h, Look.back)
	Look.surface(sheet, x, y, w, h)
	Sheet.box(sheet, x, y, math.max(3, 5 * s), h, Look.amber)
	Page.fit(sheet, x + 18 * s, y, w - (button + gap) * 2 - 24 * s, h, s, asks(person, true), { bold = true })
	for i, answer in { { text = "Join", name = "accept" }, { text = "No", name = "decline" } } do
		Look.button(sheet, x + w - (button + gap) * (3 - i), middle, button, high, s, {
			text = answer.text,
			middle = true,
			quiet = i == 2,
			action = { name = answer.name, arg = person.id },
		})
	end
end

-- News of the squad, on a page where nothing else would say it.
function SquadLayout.news(
	sheet: Sheet.Sheet,
	text: string,
	fine: boolean,
	x: number,
	y: number,
	w: number,
	h: number,
	s: number
)
	Sheet.box(sheet, x, y, w, h, Look.back)
	Look.surface(sheet, x, y, w, h)
	Sheet.box(sheet, x, y, math.max(3, 5 * s), h, if fine then Look.bone else Look.bad)
	Page.fit(sheet, x + 18 * s, y, w - 30 * s, h, s, text, { bold = true })
end

-- Who wants you in their squad. It can't wait, so the main menu shows it too.
function SquadLayout.invites(
	sheet: Sheet.Sheet,
	view: View,
	x: number,
	y: number,
	w: number,
	bottom: number,
	s: number
): number
	local h = 126 * s
	for _, person in view.invites do
		if y + h > bottom then
			break
		end
		Look.surface(sheet, x, y, w, h)
		Sheet.box(sheet, x, y, math.max(3, 5 * s), h, Look.amber)
		Look.words(sheet, x + 18 * s, y + 12 * s, w - 36 * s, s, asks(person), {
			size = 24,
			bold = true,
		})
		local half = (w - 48 * s) / 2
		Look.button(sheet, x + 18 * s, y + 56 * s, half, 54 * s, s, {
			text = "Join",
			middle = true,
			action = { name = "accept", arg = person.id },
		})
		Look.button(sheet, x + 30 * s + half, y + 56 * s, half, 54 * s, s, {
			text = "No",
			middle = true,
			quiet = true,
			action = { name = "decline", arg = person.id },
		})
		y += h + 10 * s
	end
	return y
end

-- Friends who play right now, but not in this lobby. Returns where the next thing starts.
local MOST = 3
function SquadLayout.friends(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	friends: { Friends.Friend },
	x: number,
	y: number,
	w: number,
	bottom: number
): number
	local s, px = area.s, area.px
	local h = px(52)
	local rows = math.min(#friends, MOST, math.floor((bottom - y - px(50)) / (h + px(6))))
	if rows < 1 then
		return y
	end
	y = Look.heading(sheet, x, y, w, s, "Friends playing", tostring(#friends)) + px(4)
	-- Whoever has a squad here would leave it behind.
	local free = Going.alone(view) and view.queue == nil
	for i = 1, rows do
		local friend = friends[i]
		Look.surface(sheet, x, y, w, h)
		local go = free and not friend.raid
		local note = if friend.raid then "In a raid" else "In another lobby"
		local taken = if go then px(124) else Look.width(note, Look.body, s) + px(34)
		Page.fit(sheet, x + px(18), y, w - px(18) - taken, h, s, friend.name)
		if go then
			Look.button(sheet, x + w - px(112), y + px(7), px(104), h - px(14), s, {
				text = "Go there",
				size = 22,
				middle = true,
				action = { name = "visit", arg = friend.id },
			})
		else
			Page.word(sheet, x, y, w - px(16), h, s, note, { colour = Look.dim, align = "right" })
		end
		y += h + px(6)
	end
	return y + px(16)
end

function SquadLayout.people(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	x: number,
	y: number,
	w: number,
	bottom: number,
	seen: number?
)
	local s, px = area.s, area.px
	local h = px(52)
	if y + h * 2 > bottom then
		return
	end
	local top = y
	y = Look.heading(sheet, x, y, w, s, `Players here  {#view.others}`)
	-- Roblox asks them, and they land in this lobby.
	Look.button(sheet, x + w - px(168), top - px(6), px(168), px(38), s, {
		text = "Ask a friend",
		size = 22,
		middle = true,
		action = { name = "friend", arg = nil },
	})
	y += px(4)
	if #view.others == 0 then
		Look.words(sheet, x, y, w, s, "Nobody else yet", { colour = Look.dim })
	end
	local free = #view.squad < Rules.SQUAD and view.queue == nil
	for i, person in view.others do
		if y + h * (if i < #view.others then 2 else 1) > bottom then
			Look.words(sheet, x, y + px(4), w, s, `and {#view.others - i + 1} more`, { colour = Look.dim })
			break
		end
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = h,
				fill = Look.panel,
				fade = 0.1,
				line = if person.id == seen then Look.bone else Look.line,
				action = { name = "look", arg = person.id },
			} :: Sheet.Element
		)
		local from = level(sheet, x + px(18), y, h, s, person.level)
		Page.word(sheet, from, y, x + w - px(124) - from, h, s, person.name)
		Look.button(sheet, x + w - px(112), y + px(7), px(104), h - px(14), s, {
			text = if person.busy then "Leaving" elseif person.asked then "Asked" else "Invite",
			size = 22,
			middle = true,
			action = if free
					and not person.asked
					and not person.busy
				then { name = "invite", arg = person.id }
				else nil,
		})
		y += h + px(6)
	end
end

return SquadLayout
