--!strict
-- The main menu, on top of your soldier (Menu/Set): what you can do on the left,
-- who you are and what waits for you on the right. "Enter the raid" opens a
-- second step on the same screen: how you go, when, and with whom.
local Injuries = require("../Health/Injuries")
local Levels = require("../Progress/Levels")
local Look = require("../Menu/Look")
local Rules = require("./Rules")
local Sheet = require("../Menu/Sheet")
local Sky = require("../Sky")
local Standing = require("./Standing")

export type Person = { id: number, name: string }
-- `soldier` is what their soldier is called, once they have one.
export type Member = { id: number, name: string, soldier: string?, ready: boolean, away: boolean }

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
	name: string?, -- yours
	money: number?,
	xp: number?, -- your experience, once it's loaded
	raid: boolean?, -- the second step is open
	drifts: boolean?, -- you want to go as a drifter
	late: boolean, -- the time of day you picked
	notes: { [string]: string }, -- page id: something waits there
	injuries: { state: Injuries.State, speed: number }?, -- as the server saved them
}

local LobbyLayout = {}

local WEATHER: { [string]: string } = {
	clear = "Clear sky",
	cloudy = "Light cloud",
	overcast = "Dark clouds",
	rain = "Rain",
	fog = "Fog",
}

local EDGE = 84 -- free on both sides
local LEFT, RIGHT = 600, 440 -- how wide the two columns are

-- One column of the screen, at scale `s`.
type Column = { x: number, y: number, w: number, bottom: number, s: number }

local function box(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, more: any)
	more.x, more.y, more.w, more.h = x, y, w, h
	table.insert(sheet, more :: Sheet.Element)
end

local function going(view: View, now: number): boolean
	local queue = view.queue
	return queue ~= nil and (queue.going or queue.leavesAt - now <= Rules.LOCK)
end

-- The first step: every page, big.
local function home(sheet: Sheet.Sheet, view: View?, screen: Screen, at: Column)
	local s = at.s
	local x = at.x
	Look.words(sheet, x, 74 * s, at.w, s, "GREYLINE", { size = 92, bold = true })
	local queue = view and view.queue
	local y, tall = 256 * s, 92 * s
	local text, note = "ENTER THE RAID", nil :: string?
	if queue then
		text = if going(view :: View, screen.now)
			then "LEAVING NOW"
			else `RAID LEAVES IN {Sheet.clock(queue.leavesAt - screen.now)}`
	elseif view and #view.squad > 1 then
		note = `Squad of {#view.squad}`
	end
	Look.button(sheet, x, y, at.w - 60 * s, tall, s, {
		text = text,
		note = note,
		noteColour = Look.ink,
		size = 48,
		main = true,
		action = { name = "raid", arg = true },
	})
	y += tall + 22 * s
	for _, page in Look.pages do
		Look.button(sheet, x, y, at.w - 60 * s, 72 * s, s, {
			text = page.text,
			size = 44,
			bare = true,
			action = { name = "go", arg = page.page },
		})
		local waits = screen.notes[page.page]
		if waits then
			local after = x + 40 * s + Look.width(page.text, 44, s)
			Look.words(sheet, after, y + 24 * s, 200 * s, s, waits, { size = 26, colour = Look.amber })
		end
		y += 76 * s
	end
	local wide = 134 * s
	y = at.bottom - 48 * s
	for i, page in Look.more do
		local waits = screen.notes[page.page]
		if waits then
			Look.words(sheet, x + (i - 1) * wide + 18 * s, y - 24 * s, wide, s, waits, {
				size = Look.small,
				colour = Look.amber,
			})
		end
		Look.button(sheet, x + (i - 1) * wide, y, wide - 6 * s, 48 * s, s, {
			text = page.text,
			size = 26,
			bare = true,
			quiet = true,
			action = { name = "go", arg = page.page },
		})
	end
end

-- The two ways to go. A squad only goes as itself.
local function ways(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column, y: number): number
	local s = at.s
	local state = view.drifter
	if state == nil or #view.squad > 1 then
		return y
	end
	local gap, h = 12 * s, 104 * s
	local half = math.floor((at.w - gap) / 2)
	local left = state.readyAt - screen.now
	local lines = {
		{ text = "Your soldier", note = "Your gear. Die and it's gone", drifts = false },
		{
			text = "Drifter",
			note = if left > 0
				then `Ready in {Sheet.clock(math.ceil(left))}`
				else "Their gear. Keep what you find",
			drifts = true,
		},
	}
	for i, way in lines do
		local on = (screen.drifts == true) == way.drifts
		local x = at.x + (i - 1) * (half + gap)
		Look.choice(sheet, x, y, half, h, s, on, { name = "way", arg = way.drifts })
		Look.words(sheet, x + 24 * s, y + 14 * s, half - 36 * s, s, way.text, {
			size = 34,
			bold = true,
			colour = if on then Look.text else Look.dim,
		})
		Look.words(sheet, x + 24 * s, y + 62 * s, half - 30 * s, s, way.note, {
			size = 22,
			colour = if on then Look.text else Look.dim,
		})
	end
	y += h + 12 * s
	if screen.drifts then
		local words =
			`The drifters: {Standing.word(state.standing)}. Standing {Standing.show(state.standing)}`
		y = Look.words(sheet, at.x, y, at.w, s, words, { size = 22, colour = Look.dim }) + 8 * s
	end
	return y
end

local function times(sheet: Sheet.Sheet, screen: Screen, at: Column, y: number): number
	local s = at.s
	local gap, h = 12 * s, 104 * s
	local half = math.floor((at.w - gap) / 2)
	local leaves = screen.now + Rules.GATHER
	for i, late in { false, true } do
		local x = at.x + (i - 1) * (half + gap)
		local on = screen.late == late
		Look.choice(sheet, x, y, half, h, s, on, { name = "late", arg = late })
		Look.words(sheet, x + 24 * s, y + 8 * s, half - 36 * s, s, Sky.clock(Sky.hour(leaves, late)), {
			size = 44,
			bold = true,
			colour = if on then Look.text else Look.dim,
		})
		Look.words(sheet, x + 24 * s, y + 63 * s, half - 36 * s, s, WEATHER[Sky.weather(leaves).kind], {
			size = 23,
			colour = if on then Look.text else Look.dim,
		})
	end
	return y + h + 26 * s
end

-- What the squad waits for: its leader, or the others in the same raid.
local function waiting(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column, y: number): number
	local queue = view.queue
	local s = at.s
	local h = 126 * s
	local x, w = at.x + 18 * s, at.w - 36 * s
	Look.surface(sheet, at.x, y, at.w, h)
	if queue == nil then
		Look.words(sheet, x, y + 46 * s, w, s, "Your leader picks the time and starts the raid", {
			colour = Look.dim,
		})
		return y + h + 26 * s
	end
	local left = queue.leavesAt - screen.now
	local leaving = going(view, screen.now)
	local half = w * 0.5
	Look.words(
		sheet,
		x,
		y + 12 * s,
		half,
		s,
		if leaving then "Leaving for Halvard" else "The raid leaves in",
		{
			colour = Look.dim,
		}
	)
	if not leaving then
		Look.words(sheet, x, y + 44 * s, half, s, Sheet.clock(left), { size = 56, bold = true })
	end
	Look.words(sheet, x + half, y + 12 * s, half, s, `{queue.players} of {Rules.PLAYERS} players`, {
		align = "right",
	})
	local clock = Sky.clock(Sky.hour(queue.leavesAt, queue.late))
	local sky = string.lower(WEATHER[Sky.weather(queue.leavesAt).kind])
	Look.words(sheet, x + half, y + 58 * s, half, s, `{clock}, {sky}`, { colour = Look.dim, align = "right" })
	local share, thick = 1 - math.clamp(left / Rules.GATHER, 0, 1), math.max(3, 6 * s)
	Sheet.box(sheet, at.x, y + h - thick, at.w, thick, Look.line, 0.3)
	Sheet.box(sheet, at.x, y + h - thick, at.w * share, thick, Look.bone)
	return y + h + 26 * s
end

local function squad(sheet: Sheet.Sheet, view: View, at: Column, y: number): number
	local s = at.s
	local x, w, h = at.x, at.w, 54 * s
	y = Look.heading(sheet, x, y, w, s, "Squad", `{#view.squad} of {Rules.SQUAD}`)
	for i = 1, Rules.SQUAD do
		local member = view.squad[i]
		box(sheet, x, y, w, h, {
			fill = Look.panel,
			fade = if member then 0.1 else 0.5,
			line = Look.line,
		})
		if member then
			local note, colour = "Not ready", Look.dim
			if member.away then
				note = "In a raid"
			elseif member.id == view.leader then
				note, colour = "Leader", Look.text
			elseif member.ready then
				note, colour = "Ready", Look.good
			end
			local kick = view.leader == view.me and member.id ~= view.me and view.queue == nil
			local room = if kick then 124 * s else 0
			-- The soldier first, and small beside it whose it is on Roblox.
			local first = member.soldier or member.name
			local free = w - room - 54 * s - Look.width(note, 23, s)
			local long = math.min(free, Look.width(first, Look.body, s) * 1.05)
			local rest = free - long - 10 * s
			Look.words(
				sheet,
				x + 18 * s,
				y + 12 * s,
				if rest > 60 * s then long else free,
				s,
				first,
				{ bold = true }
			)
			if member.soldier and member.soldier ~= member.name and rest > 60 * s then
				Look.words(sheet, x + 28 * s + long, y + 16 * s, rest, s, member.name, {
					size = 20,
					colour = Look.dim,
				})
			end
			Look.words(sheet, x + w * 0.55, y + 12 * s, w * 0.45 - room - 18 * s, s, note, {
				size = 23,
				colour = colour,
				align = "right",
			})
			if kick then
				Look.button(sheet, x + w - 118 * s, y + 7 * s, 110 * s, h - 14 * s, s, {
					text = "Remove",
					size = 22,
					middle = true,
					quiet = true,
					action = { name = "kick", arg = member.id },
				})
			end
		else
			Look.words(
				sheet,
				x + 18 * s,
				y + 12 * s,
				w - 36 * s,
				s,
				"Free",
				{ size = 23, colour = Look.dim, fade = 0.3 }
			)
		end
		y += h + 6 * s
	end
	return y
end

-- The one bright button, and why it can't be pressed.
local function start(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column, y: number, h: number)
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
	local text, action, main = "", nil :: Sheet.Action?, true
	local queue, state = view.queue, view.drifter
	if queue then
		text, main = "STOP", false
		action = if leads and not going(view, screen.now) then { name = "stop", arg = nil } else nil
	elseif not screen.loaded then
		text = "LOADING YOUR GEAR"
	elseif screen.drifts and state and #view.squad == 1 then
		text = if state.readyAt > screen.now then "NOT READY YET" else "GO AS A DRIFTER"
		action = if state.readyAt > screen.now then nil else { name = "drift", arg = screen.late }
	elseif leads then
		text = if allReady then "START" else "WAITING FOR YOUR SQUAD"
		action = if allReady then { name = "start", arg = screen.late } else nil
	else
		local ready = mine ~= nil and mine.ready
		text, main = if ready then "NOT READY AFTER ALL" else "READY", not ready
		action = { name = "ready", arg = not ready }
	end
	Look.button(sheet, at.x, y, at.w, h, at.s, {
		text = text,
		size = 40,
		main = main,
		middle = true,
		action = action,
	})
end

-- The second step.
local function raid(sheet: Sheet.Sheet, view: View, screen: Screen, at: Column)
	local s = at.s
	local x, w = at.x, at.w
	local y = Look.words(sheet, x, 74 * s, w, s, "HALVARD", { size = 76, bold = true })
	local about = `{Rules.LENGTH // 60} minutes, up to {Rules.PLAYERS} players`
	y = Look.words(sheet, x, y - 4 * s, w, s, about, { colour = Look.dim }) + 22 * s
	if view.queue == nil then
		y = ways(sheet, view, screen, at, y)
	end
	if view.leader == view.me and view.queue == nil then
		y = times(sheet, screen, at, y)
	else
		y = waiting(sheet, view, screen, at, y)
	end
	squad(sheet, view, at, y)
	local h = 84 * s
	local foot = at.bottom - 48 * s
	if screen.notice then
		Look.words(sheet, x, foot - h - 54 * s, w, s, screen.notice, { colour = Look.bad })
	end
	start(sheet, view, screen, at, foot - h - 14 * s, h)
	Look.button(sheet, x, foot, 180 * s, 48 * s, s, {
		text = "Back",
		size = 28,
		bare = true,
		action = { name = "raid", arg = false },
	})
	if #view.squad > 1 and view.queue == nil then
		Look.button(sheet, x + w - 180 * s, foot, 180 * s, 48 * s, s, {
			text = "Leave squad",
			size = 26,
			bare = true,
			quiet = true,
			action = { name = "leave", arg = nil },
		})
	end
end

-- Who you are, top right. Returns where the next thing can start.
local function you(sheet: Sheet.Sheet, screen: Screen, at: Column): number
	local s = at.s
	local y = 74 * s
	if screen.name then
		y = Look.words(sheet, at.x, y, at.w, s, screen.name, { size = 34, bold = true, align = "right" })
	end
	if screen.money then
		y = Look.words(
			sheet,
			at.x,
			y,
			at.w,
			s,
			`{Sheet.number(screen.money)} Marks`,
			{ size = 28, align = "right" }
		)
	end
	if screen.xp then
		local now = Levels.of(screen.xp)
		local value = if now.needed > 0
			then `{Sheet.number(now.into)} / {Sheet.number(now.needed)}`
			else "Highest"
		local share = if now.needed > 0 then now.into / now.needed else 1
		y = Look.meter(
			sheet,
			at.x + 120 * s,
			y + 6 * s,
			at.w - 120 * s,
			s,
			`Level {now.level}`,
			value,
			share,
			Look.bone
		)
	end
	return y + 40 * s
end

local HEALTH = 216 -- how tall the block for injuries is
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
	local x, y, w = at.x, at.bottom - HEALTH * s, at.w
	Look.surface(sheet, x, y, w, HEALTH * s)
	x, w = x + 18 * s, w - 36 * s
	y = Look.heading(sheet, x, y + 12 * s, w, s, "Injured", `Heals in {minutes} min`)
	local line = table.concat(words, ", ", 1, math.min(SHOWN, #words))
	y = Look.words(sheet, x, y, w, s, line, { size = 23, colour = Look.bad })
	local more = #words - SHOWN
	local rest = if more > 0 then `and {more} more. You go in like this` else "You go into the raid like this"
	Look.words(sheet, x, y + 2 * s, w, s, rest, { size = 22, colour = Look.dim })
	local price = Injuries.price(state)
	local can = screen.money ~= nil and screen.money >= price
	Look.button(sheet, x, at.bottom - 74 * s, w, 56 * s, s, {
		text = "Treat everything",
		note = `{Sheet.number(price)} Marks`,
		action = if can then { name = "treat", arg = nil } else nil,
	})
	return true
end

-- Who wants you. Shown in both steps: it can't wait.
local function invites(sheet: Sheet.Sheet, view: View, at: Column, y: number): number
	local s = at.s
	local x, w, h = at.x, at.w, 126 * s
	for i, person in view.invites do
		if y + h > at.bottom then
			break
		end
		Look.surface(sheet, x, y, w, h)
		Look.words(sheet, x + 18 * s, y + 12 * s, w - 36 * s, s, `{person.name} wants you in their squad`, {
			size = 23,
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
		y += h + (if i == #view.invites then 32 else 10) * s
	end
	return y
end

local function people(sheet: Sheet.Sheet, view: View, at: Column, y: number)
	local s = at.s
	local x, w, h = at.x, at.w, 54 * s
	if y + h * 3 > at.bottom then
		return
	end
	y = Look.heading(sheet, x, y, w, s, "Players here", tostring(#view.others))
	if #view.others == 0 then
		Look.words(
			sheet,
			x,
			y,
			w,
			s,
			"Nobody else yet. Friends can join you.",
			{ size = 23, colour = Look.dim }
		)
	end
	local free = #view.squad < Rules.SQUAD and view.queue == nil
	for i, person in view.others do
		if y + h * 2 > at.bottom and i < #view.others then
			Look.words(sheet, x, y + 6 * s, w, s, `and {#view.others - i + 1} more`, {
				size = 23,
				colour = Look.dim,
			})
			break
		end
		box(sheet, x, y, w, h, { fill = Look.panel, fade = 0.1, line = Look.line })
		Look.words(sheet, x + 18 * s, y + 12 * s, w - 150 * s, s, person.name, {})
		Look.button(sheet, x + w - 116 * s, y + 7 * s, 108 * s, h - 14 * s, s, {
			text = if person.asked then "Asked" else "Invite",
			size = 22,
			middle = true,
			action = if free and not person.asked then { name = "invite", arg = person.id } else nil,
		})
		y += h + 6 * s
	end
end

function LobbyLayout.solve(view: View?, screen: Screen): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local width, height = screen.width, screen.height
	local s = math.min(width / 1920, height / 1080)
	-- Darker where the words are; your soldier stands in the light.
	box(sheet, 0, 0, width * 0.56, height, { fill = Look.back, fade = 0.02, fades = "right" })
	box(sheet, 0, 0, width * 0.36, height, { fill = Look.back, fade = 0.35, fades = "right" })
	box(sheet, width * 0.72, 0, width * 0.28, height, { fill = Look.back, fade = 0.15, fades = "left" })
	local left: Column = { x = EDGE * s, y = 74 * s, w = LEFT * s, bottom = height - 56 * s, s = s }
	local right: Column =
		{ x = width - (EDGE + RIGHT) * s, y = 74 * s, w = RIGHT * s, bottom = height - 64 * s, s = s }
	local step = screen.raid == true and view ~= nil
	if step then
		raid(sheet, view :: View, screen, left)
	else
		home(sheet, view, screen, left)
		if screen.notice then
			Look.words(sheet, left.x, 216 * s, left.w, s, screen.notice, { colour = Look.bad })
		end
	end
	local y = you(sheet, screen, right)
	if health(sheet, screen, right) then
		right.bottom -= (HEALTH + 28) * s
	end
	if view then
		y = invites(sheet, view, right, y)
		if step then
			people(sheet, view, right, y)
		end
	end
	return sheet
end

return LobbyLayout
