--!strict
-- The lobby screen: your squad on the left, who else is here on the right, and
-- the button that starts the raid.
local QuestLayout = require("../Progress/QuestLayout")
local Rules = require("./Rules")
local Sheet = require("../Menu/Sheet")
local Sky = require("../Sky")
local Standing = require("./Standing")
local Style = require("../Menu/Style")

export type Person = { id: number, name: string }
export type Member = { id: number, name: string, ready: boolean, away: boolean }

-- What the server tells each player.
export type View = {
	me: number,
	leader: number?,
	squad: { Member },
	invites: { Person }, -- squads that want you
	others: { { id: number, name: string, asked: boolean } }, -- people here to invite
	queue: { leavesAt: number, players: number, going: boolean, late: boolean }?,
	drifter: Standing.State?, -- once your save is there
}

export type Screen = {
	width: number,
	height: number,
	now: number, -- Unix time
	loaded: boolean, -- your gear is there
	notice: string?,
	xp: number?, -- your experience, once it's loaded
	late: boolean, -- the time of day you picked
	notes: { [string]: string }, -- page id: something waits there
}

local LobbyLayout = {}

-- Everything there is besides the raid. client/LobbyScreen opens them.
local PAGES: { { id: string, name: string } } = {
	{ id = "stash", name = "Stash and gear [Tab]" },
	{ id = "traders", name = "Traders" },
	{ id = "hideout", name = "Hideout" },
	{ id = "guns", name = "Build your gun" },
	{ id = "quests", name = "Quests and skills" },
	{ id = "market", name = "Market" },
	{ id = "insurance", name = "Insurance and parcels" },
	{ id = "uniform", name = "Uniform" },
}
local IN_ROW = 4 -- page buttons

local WEATHER: { [string]: string } = {
	clear = "clear sky",
	cloudy = "light cloud",
	overcast = "dark clouds",
	rain = "rain",
	fog = "fog",
}

-- "14:20, rain" for a raid that starts then.
local function outside(unix: number, late: boolean): string
	return `{Sky.clock(Sky.hour(unix, late))}, {WEATHER[Sky.weather(unix).kind]}`
end

local function start(sheet: Sheet.Sheet, view: View, screen: Screen, x: number, y: number, w: number)
	local mine: Member? = nil
	local allReady = true
	for _, member in view.squad do
		if member.id == view.me then
			mine = member
		end
		if member.away or (member.id ~= view.leader and not member.ready) then
			allReady = false
		end
	end
	local queue = view.queue
	if queue then
		local left = queue.leavesAt - screen.now
		local going = queue.going or left <= Rules.LOCK
		local text = if going then "Leaving for Halvard" else `Raid leaves in {Sheet.clock(left)}`
		Sheet.text(sheet, x, y, w, text, { size = 22, bold = true, colour = Style.accent })
		Sheet.text(
			sheet,
			x,
			y + 32,
			w,
			`{queue.players} of {Rules.PLAYERS} players  ·  {outside(queue.leavesAt, queue.late)}`,
			{ size = 14, colour = Style.dim }
		)
		local share = 1 - math.clamp(left / Rules.GATHER, 0, 1)
		Sheet.box(sheet, x, y + 60, w, 4, Style.cell)
		Sheet.box(sheet, x, y + 60, math.floor(w * share), 4, Style.accent)
		Sheet.button(
			sheet,
			x,
			y + 80,
			w,
			44,
			"Stop",
			if view.leader == view.me and not going then { name = "stop", arg = nil } else nil,
			{ size = 16 }
		)
		return
	end
	if view.leader == view.me then
		local half = (w - 8) // 2
		for i, late in { false, true } do
			local at = x + (i - 1) * (half + 8)
			local on = screen.late == late
			Sheet.button(
				sheet,
				at,
				y,
				half,
				36,
				outside(screen.now + Rules.GATHER, late),
				{ name = "late", arg = late },
				{ size = 14, bold = on, colour = if on then nil else Style.dim }
			)
			if on then
				Sheet.box(sheet, at, y + 34, half, 2, Style.accent)
			end
		end
		y += 46
		local text = if not screen.loaded
			then "Loading your gear"
			elseif allReady then "Start raid"
			else "Waiting for your squad"
		Sheet.button(
			sheet,
			x,
			y,
			w,
			58,
			text,
			if allReady and screen.loaded then { name = "start", arg = screen.late } else nil,
			{ size = 20, bold = true, fill = { 92, 78, 46 } }
		)
		Sheet.text(
			sheet,
			x,
			y + 70,
			w,
			"You take what you're wearing. Die, and it stays there.",
			{ size = 13, colour = Style.dim }
		)
	else
		local ready = mine ~= nil and mine.ready
		Sheet.button(
			sheet,
			x,
			y,
			w,
			58,
			if not screen.loaded then "Loading your gear" elseif ready then "Not ready after all" else "Ready",
			if screen.loaded then { name = "ready", arg = not ready } else nil,
			{ size = 20, bold = true, fill = if ready then Style.cell else { 58, 88, 56 } }
		)
		Sheet.text(
			sheet,
			x,
			y + 70,
			w,
			if ready then "Your leader starts the raid" else "",
			{ size = 13, colour = Style.dim }
		)
	end
end

local function squad(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number): number
	Sheet.text(
		sheet,
		x,
		y,
		w,
		`Squad  {#view.squad}/{Rules.SQUAD}`,
		{ size = 14, colour = Style.dim, bold = true }
	)
	if #view.squad > 1 and view.queue == nil then
		Sheet.button(
			sheet,
			x + w - 110,
			y - 6,
			110,
			28,
			"Leave squad",
			{ name = "leave", arg = nil },
			{ size = 13 }
		)
	end
	y += 32
	for i = 1, Rules.SQUAD do
		local member = view.squad[i]
		Sheet.box(sheet, x, y, w, 46, if member then Style.panel else Style.back, if member then 0 else 0.4)
		if member then
			local note, colour = "Not ready", Style.dim
			if member.away then
				note = "In a raid"
			elseif member.id == view.leader then
				note, colour = "Leader", Style.accent
			elseif member.ready then
				note, colour = "Ready", Style.good
			end
			Sheet.box(sheet, x, y, 3, 46, colour)
			Sheet.text(sheet, x + 16, y + 11, w - 200, member.name, { size = 17 })
			local canKick = view.leader == view.me and member.id ~= view.me and view.queue == nil
			local right = if canKick then 90 else 16
			Sheet.text(sheet, x + w - 180 - right, y + 13, 180, note, {
				size = 14,
				colour = colour,
				align = "right",
			})
			if canKick then
				Sheet.button(
					sheet,
					x + w - 78,
					y + 9,
					66,
					28,
					"Remove",
					{ name = "kick", arg = member.id },
					{ size = 12 }
				)
			end
		else
			Sheet.text(sheet, x + 16, y + 13, w, "Free place", { size = 14, colour = Style.line })
		end
		y += 52
	end
	return y
end

local function people(sheet: Sheet.Sheet, view: View, x: number, y: number, w: number, bottom: number)
	for _, person in view.invites do
		Sheet.box(sheet, x, y, w, 74, Style.panel)
		Sheet.box(sheet, x, y, 3, 74, Style.accent)
		Sheet.text(sheet, x + 16, y + 9, w - 24, `{person.name} wants you in their squad`, { size = 14 })
		Sheet.button(
			sheet,
			x + 16,
			y + 36,
			100,
			28,
			"Join",
			{ name = "accept", arg = person.id },
			{ size = 13, fill = { 58, 88, 56 } }
		)
		Sheet.button(
			sheet,
			x + 124,
			y + 36,
			100,
			28,
			"No",
			{ name = "decline", arg = person.id },
			{ size = 13 }
		)
		y += 82
	end
	Sheet.text(sheet, x, y, w, "Players here", { size = 14, colour = Style.dim, bold = true })
	y += 32
	if #view.others == 0 then
		Sheet.text(
			sheet,
			x,
			y,
			w,
			"Nobody else yet. Friends can join you here.",
			{ size = 13, colour = Style.dim }
		)
	end
	local free = #view.squad < Rules.SQUAD and view.queue == nil
	for i, person in view.others do
		if y + 74 > bottom and i < #view.others then
			Sheet.text(
				sheet,
				x,
				y + 8,
				w,
				`and {#view.others - i + 1} more`,
				{ size = 13, colour = Style.dim }
			)
			break
		end
		Sheet.box(sheet, x, y, w, 40, Style.panel)
		Sheet.text(sheet, x + 12, y + 9, w - 110, person.name, { size = 15 })
		Sheet.button(
			sheet,
			x + w - 86,
			y + 6,
			78,
			28,
			if person.asked then "Asked" else "Invite",
			if free and not person.asked then { name = "invite", arg = person.id } else nil,
			{ size = 13 }
		)
		y += 46
	end
end

local DRIFTER = 118 -- how tall it is

local function drifterRun(
	sheet: Sheet.Sheet,
	state: Standing.State,
	screen: Screen,
	x: number,
	y: number,
	w: number
)
	local left = state.readyAt - screen.now
	Sheet.text(sheet, x, y, w, "Drifter run", { size = 14, colour = Style.dim, bold = true })
	Sheet.text(sheet, x, y, w, Standing.show(state.standing), {
		size = 14,
		colour = if state.standing < 0 then Style.bad else Style.good,
		align = "right",
	})
	Sheet.text(sheet, x, y + 24, w, "Their gear, not yours. Keep what you bring out.", {
		size = 13,
		colour = Style.dim,
	})
	Sheet.text(sheet, x, y + 44, w, `The drifters: {Standing.word(state.standing)}`, {
		size = 13,
		colour = Style.dim,
	})
	Sheet.button(
		sheet,
		x,
		y + 70,
		w,
		42,
		if left > 0 then `Ready in {Sheet.clock(math.ceil(left))}` else "Go as a drifter",
		if left <= 0 and screen.loaded then { name = "drift", arg = screen.late } else nil,
		{ size = 15 }
	)
end

function LobbyLayout.solve(view: View?, screen: Screen): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local width, height = screen.width, screen.height
	Sheet.box(sheet, 0, 0, width, height, Style.back)
	local edge = math.clamp(math.floor(width * 0.06), 20, 120)
	local top = math.clamp(math.floor(height * 0.08), 48, 90)
	Sheet.text(sheet, edge, top, 400, "GREYLINE", { size = 34, bold = true })
	if view == nil then
		Sheet.text(sheet, edge, top + 60, 400, "Loading", { size = 16, colour = Style.dim })
		return sheet
	end
	Sheet.button(
		sheet,
		edge + 236,
		top + 6,
		100,
		32,
		"Settings",
		{ name = "settings", arg = nil },
		{ size = 14 }
	)
	Sheet.button(
		sheet,
		edge + 344,
		top + 6,
		120,
		32,
		"How it works",
		{ name = "intro", arg = nil },
		{ size = 14 }
	)
	-- The left side is the wider one, but never so wide that it's hard to read.
	local gap = 48
	local rightW = math.clamp(math.floor(width * 0.24), 250, 340)
	local leftW = math.min(620, width - edge * 2 - gap - rightW)
	local rightX = width - edge - rightW
	local inRow = math.min(#PAGES, IN_ROW)
	local buttonW = math.floor((width - edge * 2 - 8 * (inRow - 1)) / inRow)
	for i, page in PAGES do
		local note = screen.notes[page.id]
		Sheet.button(
			sheet,
			edge + (i - 1) % inRow * (buttonW + 8),
			top + 58 + (i - 1) // inRow * 46,
			buttonW,
			40,
			if note then `{page.name}  ·  {note}` else page.name,
			if screen.loaded then { name = page.id, arg = nil } else nil,
			{ size = 15, colour = if note then Style.good else nil }
		)
	end
	if screen.xp then
		QuestLayout.level(sheet, width - edge - 260, top + 8, 260, screen.xp)
	end
	local y = top + 76 + math.ceil(#PAGES / inRow) * 46
	Sheet.box(sheet, edge, y, leftW, 64, Style.panel)
	Sheet.text(sheet, edge + 16, y + 9, leftW - 32, "HALVARD", { size = 20, bold = true })
	Sheet.text(
		sheet,
		edge + 16,
		y + 36,
		leftW - 32,
		`{Rules.LENGTH // 60} minutes  ·  up to {Rules.PLAYERS} players`,
		{ size = 13, colour = Style.dim }
	)
	local after = squad(sheet, view, edge, y + 92, leftW)
	start(sheet, view, screen, edge, after + 20, leftW)
	-- A drifter goes alone.
	local bottom = height - 40
	if view.drifter and #view.squad == 1 and view.queue == nil then
		bottom -= DRIFTER
		drifterRun(sheet, view.drifter, screen, rightX, bottom, rightW)
	end
	people(sheet, view, rightX, y, rightW, bottom)
	if screen.notice then
		Sheet.text(
			sheet,
			edge,
			math.min(after + 204, height - 30),
			leftW,
			screen.notice,
			{ size = 15, colour = Style.bad }
		)
	end
	return sheet
end

return LobbyLayout
