--!strict
-- The lobby screen: your squad on the left, the raid and what you take into it
-- in the middle, who else is here on the right.
local Injuries = require("../Health/Injuries")
local InventoryLayout = require("../Menu/InventoryLayout")
local Items = require("../Items")
local LobbyBar = require("../Menu/LobbyBar")
local QuestLayout = require("../Progress/QuestLayout")
local Rules = require("./Rules")
local Sheet = require("../Menu/Sheet")
local Sky = require("../Sky")
local Standing = require("./Standing")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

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
	person: Items.Item?, -- you, with all you take into the raid
	money: number?,
	xp: number?, -- your experience, once it's loaded
	late: boolean, -- the time of day you picked
	notes: { [string]: string }, -- page id: something waits there
	injuries: { state: Injuries.State, speed: number }?, -- as the server saved them
	clear: boolean?, -- the hideout stands behind the page
}

local CLEAR = 0.22 -- how much of the hideout comes through

local LobbyLayout = {}

local WEATHER: { [string]: string } = {
	clear = "Clear sky",
	cloudy = "Light cloud",
	overcast = "Dark clouds",
	rain = "Rain",
	fog = "Fog",
}

-- What you take, in three lines; `w` is the share of the line. An empty one
-- shows the ghost of what could be there.
local GEAR: { { { slot: string, label: string, w: number, ghost: string } } } = {
	{ { slot = "primary", label = "PRIMARY", w = 1, ghost = "ar556_sentry" } },
	{
		{ slot = "secondary", label = "SECONDARY", w = 0.6, ghost = "vk47_bastion" },
		{ slot = "holster", label = "SIDEARM", w = 0.4, ghost = "k45p_thorn" },
	},
	{
		{ slot = "helmet", label = "HEAD", w = 0.2, ghost = "helmet_varrow_hc" },
		{ slot = "armor", label = "BODY ARMOR", w = 0.2, ghost = "vest_soft" },
		{ slot = "rig", label = "RIG", w = 0.2, ghost = "rig_grimwald_t56" },
		{ slot = "backpack", label = "BACKPACK", w = 0.2, ghost = "daypack" },
		{ slot = "secure", label = "SECURE", w = 0.2, ghost = "secure_box_s" },
	},
}

-- One column of the screen, at scale `s`.
type Column = { x: number, y: number, w: number, bottom: number, s: number }

local function times(sheet: Sheet.Sheet, screen: Screen, at: Column, y: number)
	local s = at.s
	local gap, h = 10 * s, 104 * s
	local half = math.floor((at.w - gap) / 2)
	local leaves = screen.now + Rules.GATHER
	for i, late in { false, true } do
		local x = at.x + (i - 1) * (half + gap)
		local on = screen.late == late
		Widgets.row(sheet, x, y, half, h, s, {
			text = "",
			chosen = on,
			quiet = not on,
			action = { name = "late", arg = late },
		})
		Sheet.text(sheet, x + 18 * s, y + 16 * s, half - 36 * s, Sky.clock(Sky.hour(leaves, late)), {
			size = 30 * s,
			bold = true,
			colour = if on then Style.text else Style.dim,
		})
		Sheet.text(sheet, x + 18 * s, y + 64 * s, half - 36 * s, WEATHER[Sky.weather(leaves).kind], {
			size = 14 * s,
			colour = Style.dim,
		})
	end
end

local function waiting(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column, y: number)
	local queue = view.queue
	local s = at.s
	local x, w = at.x + 18 * s, at.w - 36 * s
	Widgets.panel(sheet, at.x, y, at.w, 104 * s, s)
	if queue == nil then
		Sheet.text(sheet, x, y + 38 * s, w, "Your leader picks the time and starts the raid", {
			size = 15 * s,
			colour = Style.dim,
		})
		return
	end
	local left = queue.leavesAt - screen.now
	local going = queue.going or left <= Rules.LOCK
	Sheet.text(sheet, x, y + 14 * s, w, if going then "Leaving for Halvard" else "The raid leaves in", {
		size = 15 * s,
		colour = Style.dim,
	})
	if not going then
		Sheet.text(sheet, x, y + 32 * s, w, Sheet.clock(left), { size = 32 * s, bold = true })
	end
	Sheet.text(sheet, x, y + 14 * s, w, `{queue.players} of {Rules.PLAYERS} players`, {
		size = 15 * s,
		align = "right",
	})
	local clock = Sky.clock(Sky.hour(queue.leavesAt, queue.late))
	Sheet.text(
		sheet,
		x,
		y + 44 * s,
		w,
		`{clock}, {string.lower(WEATHER[Sky.weather(queue.leavesAt).kind])}`,
		{
			size = 15 * s,
			colour = Style.dim,
			align = "right",
		}
	)
	local share = 1 - math.clamp(left / Rules.GATHER, 0, 1)
	Sheet.box(sheet, x, y + 88 * s, w, math.max(2, 3 * s), Style.line, 0.3)
	Sheet.box(sheet, x, y + 88 * s, w * share, math.max(2, 3 * s), Style.accent)
end

local function gear(sheet: Sheet.Sheet, screen: Screen, at: Column, y: number, bottom: number)
	local s = at.s
	local gap = 10 * s
	local h = (bottom - y - gap * (#GEAR - 1)) / #GEAR
	local worn = screen.person and screen.person.parts or {}
	for _, line in GEAR do
		local x = at.x
		local room = at.w - gap * (#line - 1)
		for _, place in line do
			local item = worn[place.slot]
			local def = item and Items.get(item.id)
			Widgets.slot(sheet, x, y, room * place.w, h, s, {
				label = place.label,
				picture = if item then item.id else nil,
				ghost = place.ghost,
				name = if def then def.short else nil,
				note = if item then InventoryLayout.note(item) else nil,
				action = if screen.loaded then { name = "go", arg = "stash" } else nil,
			})
			x += room * place.w + gap
		end
		y += h + gap
	end
end

-- The gold button, and why it can't be pressed.
local function start(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column, y: number, h: number)
	local s = at.s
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
	local leads = view.leader == view.me
	local text, action, gold = "", nil :: Sheet.Action?, true
	local queue = view.queue
	if queue then
		local going = queue.going or queue.leavesAt - screen.now <= Rules.LOCK
		text, gold = "STOP", false
		action = if leads and not going then { name = "stop", arg = nil } else nil
	elseif not screen.loaded then
		text = "LOADING YOUR GEAR"
	elseif leads then
		text = if allReady then "START RAID" else "WAITING FOR YOUR SQUAD"
		action = if allReady then { name = "start", arg = screen.late } else nil
	else
		local ready = mine ~= nil and mine.ready
		text, gold = if ready then "NOT READY AFTER ALL" else "READY", not ready
		action = { name = "ready", arg = not ready }
	end
	Sheet.button(sheet, at.x, y, at.w, h, text, action, {
		size = 22 * s,
		bold = true,
		fill = if gold then Style.accent else nil,
	})
end

local function squad(sheet: Sheet.Sheet, view: View, at: Column)
	local s = at.s
	local x, w = at.x, at.w
	local y = Widgets.heading(sheet, x, at.y, w, s, "SQUAD", `{#view.squad} / {Rules.SQUAD}`)
	local h = 78 * s
	for i = 1, Rules.SQUAD do
		local member = view.squad[i]
		if member then
			local note, colour = "Not ready", Style.dim
			if member.away then
				note = "In a raid"
			elseif member.id == view.leader then
				note, colour = "Leader", Style.accent
			elseif member.ready then
				note, colour = "Ready", Style.good
			end
			Widgets.panel(sheet, x, y, w, h, s)
			Sheet.text(
				sheet,
				x + 18 * s,
				y + 14 * s,
				w - 140 * s,
				member.name,
				{ size = 19 * s, bold = true }
			)
			Sheet.text(sheet, x + 18 * s, y + 43 * s, w - 140 * s, note, { size = 14 * s, colour = colour })
			if view.leader == view.me and member.id ~= view.me and view.queue == nil then
				local button = { name = "kick", arg = member.id }
				Sheet.button(
					sheet,
					x + w - 112 * s,
					y + 22 * s,
					96 * s,
					34 * s,
					"Remove",
					button,
					{ size = 13 * s }
				)
			end
		else
			Widgets.slot(sheet, x, y, w, h, s, { label = "FREE PLACE" })
		end
		y += h + 10 * s
	end
	if #view.squad > 1 and view.queue == nil then
		local button = { name = "leave", arg = nil }
		Sheet.button(sheet, x, y + 4 * s, w, 44 * s, "Leave squad", button, { size = 15 * s })
	end
end

local DRIFTER = 196 -- how tall it is

local function drifterRun(sheet: Sheet.Sheet, state: Standing.State, screen: Screen, at: Column)
	local s = at.s
	local left = state.readyAt - screen.now
	local y = at.bottom - DRIFTER * s
	y = Widgets.heading(sheet, at.x, y, at.w, s, "DRIFTER RUN", `Standing {Standing.show(state.standing)}`)
	for _, line in
		{ "Their gear, not yours. Keep what you bring out.", `The drifters: {Standing.word(state.standing)}` }
	do
		Sheet.text(sheet, at.x, y + 4 * s, at.w, line, { size = 15 * s, colour = Style.dim })
		y += 28 * s
	end
	Sheet.button(
		sheet,
		at.x,
		at.bottom - 58 * s,
		at.w,
		58 * s,
		if left > 0 then `Ready in {Sheet.clock(math.ceil(left))}` else "Go as a drifter",
		if left <= 0 and screen.loaded then { name = "drift", arg = screen.late } else nil,
		{ size = 17 * s, bold = true }
	)
end

local HEALTH = 196 -- as tall as the block for drifters across the screen
local SHOWN = 3 -- injuries in words, the worst

local function health(sheet: Sheet.Sheet, screen: Screen, at: Column): boolean
	local hurt = screen.injuries
	if hurt == nil then
		return false
	end
	local state = Injuries.now(hurt.state, screen.now, hurt.speed)
	local words = Injuries.words(state)
	if #words == 0 then
		return false
	end
	local s = at.s
	local minutes = math.ceil(Injuries.left(hurt.state, screen.now, hurt.speed) / 60)
	local y = at.bottom - HEALTH * s
	y = Widgets.heading(sheet, at.x, y, at.w, s, "INJURED", `Heals in {minutes} min`)
	local line = table.concat(words, "  ·  ", 1, math.min(SHOWN, #words))
	Sheet.text(sheet, at.x, y + 4 * s, at.w, line, { size = 15 * s, colour = Style.bad })
	local more = #words - SHOWN
	local rest = if more > 0
		then `and {more} more. You go into the raid like this.`
		else "You go into the raid like this."
	Sheet.text(sheet, at.x, y + 32 * s, at.w, rest, { size = 15 * s, colour = Style.dim })
	local price = Injuries.price(state)
	local can = screen.money ~= nil and screen.money >= price
	Sheet.button(
		sheet,
		at.x,
		at.bottom - 58 * s,
		at.w,
		58 * s,
		`Treat everything  ·  {Sheet.number(price)} Marks`,
		if can then { name = "treat", arg = nil } else nil,
		{ size = 17 * s, bold = true }
	)
	return true
end

local function people(sheet: Sheet.Sheet, view: View, at: Column)
	local s = at.s
	local x, y, w = at.x, at.y, at.w
	if #view.invites > 0 then
		y = Widgets.heading(sheet, x, y, w, s, "INVITES")
	end
	for _, person in view.invites do
		Widgets.panel(sheet, x, y, w, 104 * s, s)
		Sheet.text(sheet, x + 18 * s, y + 12 * s, w - 36 * s, `{person.name} wants you in their squad`, {
			size = 15 * s,
		})
		local half = (w - 46 * s) / 2
		local join, no = { name = "accept", arg = person.id }, { name = "decline", arg = person.id }
		local look: Sheet.Look = { size = 14 * s, bold = true }
		Sheet.button(sheet, x + 18 * s, y + 50 * s, half, 38 * s, "Join", join, look)
		Sheet.button(sheet, x + 28 * s + half, y + 50 * s, half, 38 * s, "No", no, { size = 14 * s })
		y += 114 * s
	end
	if #view.invites > 0 then
		y += 20 * s
	end
	y = Widgets.heading(sheet, x, y, w, s, "PLAYERS HERE", tostring(#view.others))
	if #view.others == 0 then
		Sheet.text(sheet, x, y + 4 * s, w, "Nobody else yet. Friends can join you here.", {
			size = 15 * s,
			colour = Style.dim,
		})
	end
	local free = #view.squad < Rules.SQUAD and view.queue == nil
	local h = 50 * s
	for i, person in view.others do
		if y + h * 2 > at.bottom and i < #view.others then
			Sheet.text(sheet, x, y + 8 * s, w, `and {#view.others - i + 1} more`, {
				size = 14 * s,
				colour = Style.dim,
			})
			break
		end
		Widgets.row(sheet, x, y, w, h, s, { text = person.name })
		Sheet.button(
			sheet,
			x + w - 104 * s,
			y + 8 * s,
			96 * s,
			h - 16 * s,
			if person.asked then "Asked" else "Invite",
			if free and not person.asked then { name = "invite", arg = person.id } else nil,
			{ size = 13 * s }
		)
		y += h + 6 * s
	end
end

function LobbyLayout.solve(view: View?, screen: Screen): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local width, height = screen.width, screen.height
	local s = math.min(width / 1920, height / 1080)
	Sheet.box(sheet, 0, 0, width, height, Style.back, if screen.clear then CLEAR else 0)
	LobbyBar.draw(sheet, width, s, "raid", screen.money, screen.notes)
	local foot = Widgets.foot(sheet, width, height, s, { { key = "[Tab]", text = "Stash and gear" } })
	if screen.xp then
		QuestLayout.level(sheet, 40 * s, foot + 9 * s, 300 * s, s, screen.xp)
	end
	local edge, top = 40 * s, (Widgets.BAR + 40) * s
	if view == nil then
		Sheet.text(sheet, edge, top, 400 * s, "Loading", { size = 16 * s, colour = Style.dim })
		return sheet
	end
	local bottom = foot - 32 * s
	local gap = 56 * s
	local side = math.floor((width - edge * 2 - gap * 2) * 0.255)
	local left: Column = { x = edge, y = top, w = side, bottom = bottom, s = s }
	local middle: Column =
		{ x = edge + side + gap, y = top, w = width - (edge + side + gap) * 2, bottom = bottom, s = s }
	local right: Column = { x = width - edge - side, y = top, w = side, bottom = bottom, s = s }
	squad(sheet, view, left)
	-- A drifter goes alone.
	if view.drifter and #view.squad == 1 and view.queue == nil then
		drifterRun(sheet, view.drifter, screen, left)
	end
	if health(sheet, screen, right) then
		right.bottom -= (HEALTH + 28) * s
	end
	people(sheet, view, right)

	local note = `{Rules.LENGTH // 60} minutes, up to {Rules.PLAYERS} players`
	local y = Widgets.heading(sheet, middle.x, top, middle.w, s, "HALVARD", note)
	if view.leader == view.me and view.queue == nil then
		times(sheet, screen, middle, y)
	else
		waiting(sheet, view, screen, middle, y)
	end
	y += 134 * s
	y = Widgets.heading(sheet, middle.x, y, middle.w, s, "YOU TAKE", "Die, and it stays there")
	local button = 76 * s
	gear(sheet, screen, middle, y, bottom - button - 40 * s)
	if screen.notice then
		Sheet.text(sheet, middle.x, bottom - button - 32 * s, middle.w, screen.notice, {
			size = 15 * s,
			colour = Style.bad,
			align = "middle",
		})
	end
	start(sheet, view, screen, middle, bottom - button, button)
	return sheet
end

return LobbyLayout
