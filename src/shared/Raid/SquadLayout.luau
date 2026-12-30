--!strict
-- The squad before a raid: who is in it, who wants you in theirs, and who is here
-- to be asked.
local Going = require("./Going")
local Look = require("../Menu/Look")
local Page = require("../Menu/Page")
local Rules = require("./Rules")
local Sheet = require("../Menu/Sheet")

type View = Going.View

local SquadLayout = {}

local GAP = 8

-- Returns where the next thing can start, like the others here.
function SquadLayout.draw(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	x: number,
	y: number,
	w: number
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
				line = Look.line,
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
			note = "In a raid"
		elseif member.id == view.leader then
			note, colour = "Leader", Look.text
		elseif member.ready then
			note, colour = "Ready", Look.good
		end
		local kick = view.leader == view.me and member.id ~= view.me and view.queue == nil
		local room = if kick then px(118) else 0
		if member.ready or member.id == view.leader then
			Sheet.box(sheet, x, y, px(5), h, colour)
		end
		local free = w - room - px(44) - Look.width(note, Look.body, s)
		-- The soldier first, and small beside it whose it is on Roblox.
		local first = member.soldier or member.name
		local long = Look.width(first, Look.body, s) * 1.05
		local rest = free - long - px(10)
		local both = first ~= member.name and rest > px(60)
		Page.word(sheet, x + px(18), y, if both then long else free, h, s, first, {
			size = if long > free then 21 else nil,
			bold = true,
		})
		if both then
			Page.word(sheet, x + px(28) + long, y, rest, h, s, member.name, { size = 20, colour = Look.dim })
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
		end
		y += h + px(GAP)
	end
	return y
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
		Look.words(sheet, x + 18 * s, y + 12 * s, w - 36 * s, s, `{person.name} wants you in their squad`, {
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

function SquadLayout.people(
	sheet: Sheet.Sheet,
	area: Page.Area,
	view: View,
	x: number,
	y: number,
	w: number,
	bottom: number
)
	local s, px = area.s, area.px
	local h = px(52)
	if y + h * 2 > bottom then
		return
	end
	y = Look.heading(sheet, x, y, w, s, "Players here", tostring(#view.others))
	if #view.others == 0 then
		Look.words(sheet, x, y, w, s, "Nobody else yet. Friends can join you.", { colour = Look.dim })
	end
	local free = #view.squad < Rules.SQUAD and view.queue == nil
	for i, person in view.others do
		if y + h * (if i < #view.others then 2 else 1) > bottom then
			Look.words(sheet, x, y + px(4), w, s, `and {#view.others - i + 1} more`, { colour = Look.dim })
			break
		end
		table.insert(
			sheet,
			{ x = x, y = y, w = w, h = h, fill = Look.panel, fade = 0.1, line = Look.line } :: Sheet.Element
		)
		Page.word(sheet, x + px(18), y, w - px(150), h, s, person.name)
		Look.button(sheet, x + w - px(112), y + px(7), px(104), h - px(14), s, {
			text = if person.asked then "Asked" else "Invite",
			size = 22,
			middle = true,
			action = if free and not person.asked then { name = "invite", arg = person.id } else nil,
		})
		y += h + px(6)
	end
end

return SquadLayout
