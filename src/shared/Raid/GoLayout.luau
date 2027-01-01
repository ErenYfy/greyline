--!strict
-- Going into a raid, one question after the other: who goes in, where and when,
-- and then the squad and what one has on. After Start the same page counts down.
-- Only the leader is asked; the others see what was picked and say they're ready.
local ArriveLayout = require("./ArriveLayout")
local CarryLayout = require("./CarryLayout")
local Going = require("./Going")
local Grounds = require("./Grounds")
local Look = require("../Menu/Look")
local PersonLayout = require("./PersonLayout")
local Packed = require("./Packed")
local Night = require("./Night")
local Page = require("../Menu/Page")
local Rules = require("./Rules")
local Set = require("../Menu/Set")
local Sheet = require("../Menu/Sheet")
local Sky = require("../Sky")
local Standing = require("./Standing")
local SquadLayout = require("./SquadLayout")
local ValleySheet = require("../Menu/ValleySheet")

type View = Going.View
type Screen = Going.Screen
type Step = Going.Step

local GoLayout = {}
local STEPS: { { id: Step, text: string } } = {
	{ id = "who", text = "Who goes in" },
	{ id = "where", text = "Where and when" },
	{ id = "ready", text = "Ready" },
}
GoLayout.FOOT = 108 -- how high the strip with the buttons is
local LEFT, RIGHT = 500, 520 -- the two columns beside your soldier
local PRACTICE = 76 -- and the tick for a practice raid
local TIMES, BLIND = 152, 76 -- how high a time of day is, and the warning over it
local SHADES = 60 -- steps in the strip of the sky

-- The strip along the bottom: back, what went wrong, and the one bright button.
type Main = { text: string, action: Sheet.Action?, main: boolean?, ahead: string? } -- ahead: note of "Ready"
local function foot(sheet: Sheet.Sheet, area: Page.Area, view: View, screen: Screen, main: Main)
	local s, px = area.s, area.px
	local h, y = px(GoLayout.FOOT), screen.height - px(GoLayout.FOOT)
	table.insert(
		sheet,
		{ x = 0, y = y, w = screen.width, h = h, fill = Look.back, cover = true } :: Sheet.Element
	)
	Sheet.box(sheet, 0, y, screen.width, 1, Look.line)
	local high = px(72)
	local top = y + (h - high) // 2
	Look.button(sheet, area.x, top, px(190), high, s, {
		text = if view.queue then "Main menu" else "Back",
		size = 30,
		middle = true,
		action = { name = "step", arg = Going.back(view, screen) },
	})
	local wide = px(RIGHT)
	local left = area.x + area.w - wide
	if main.ahead then
		-- As in Tarkov: with nothing to change, straight to the last step.
		left -= px(320 + 12)
		Look.button(sheet, left, top, px(320), high, s, {
			text = "Ready",
			size = 30,
			note = main.ahead,
			action = { name = "step", arg = "ready" },
		})
	end
	local said = screen.notice
	if said == nil and view.queue == nil then
		said = Going.squad(view) -- why it can't start yet, or that it can
	end
	if said then
		Page.word(sheet, area.x + px(230), y, left - area.x - px(270), h, s, said, {
			size = Look.head,
			colour = if screen.notice == nil then Look.dim elseif screen.news then Look.text else Look.bad,
		})
	end
	Look.button(sheet, area.x + area.w - wide, top, wide, high, s, {
		text = main.text,
		size = 40,
		main = main.main ~= false,
		middle = true,
		action = main.action,
	})
end

-- Which question this is, in the middle of the top strip. Who has been in a raid can
-- jump to each, others only back.
local function head(sheet: Sheet.Sheet, area: Page.Area, view: View, screen: Screen, step: Step)
	local s, px = area.s, area.px
	Page.finish(sheet, screen.width, screen.height, { title = "Enter the raid", marks = screen.money })
	if view.queue or view.leader ~= view.me then
		return
	end
	local w, h = px(300), px(Look.NAV)
	local x = (screen.width - w * #STEPS) // 2
	local passed = true
	for i, each in STEPS do
		local on = each.id == step
		passed = passed and not on
		local open = not on and (passed or screen.knows == true)
		if on then
			Sheet.box(sheet, x, h - px(5), w, px(5), Look.bone)
		end
		table.insert(
			sheet,
			{
				x = x,
				y = 0,
				w = w,
				h = h,
				text = `{i}  {each.text}`,
				look = true,
				size = Look.body * s,
				bold = on,
				colour = if on then Look.text else Look.dim,
				fade = if on or open then nil else 0.4,
				align = "middle",
				action = if open then { name = "step", arg = each.id } else nil,
			} :: Sheet.Element
		)
		x += w
	end
end

-- 1: two people side by side.
local function who(sheet: Sheet.Sheet, area: Page.Area, view: View, screen: Screen)
	local s, px = area.s, area.px
	local y, bottom = px(Look.NAV + 28), screen.height - px(GoLayout.FOOT + 28)
	local state = view.drifter
	local left = if state then state.readyAt - screen.now else 0
	local wait = if not Going.alone(view)
		then "Only alone, not with a squad"
		elseif state == nil then "Loading"
		elseif left > 0 then `Ready in {Sheet.clock(math.ceil(left))}`
		else nil
	local worth = if screen.person then Packed.worth(screen.person) else nil
	local people = {
		{
			drifts = false,
			name = "Your soldier",
			lines = { "Your own gear. If you die it's gone.", "What you find is yours once you're out." },
			fact = if worth then "What you carry is worth" else "",
			value = if worth == nil
				then "Loading"
				elseif worth > 0 then `{Sheet.number(worth)} Marks`
				else "Free start gear",
			colour = Look.text,
		},
		{
			drifts = true,
			name = "Drifter",
			lines = { "Their gear, different each time.", "Nothing to lose. Keep what you bring out." },
			fact = if state then `Drifters: {Standing.word(state.standing)}` else "",
			value = wait or "Ready",
			colour = if wait then Look.amber else Look.good,
		},
	}
	local aspect = screen.width / screen.height
	local gap = px(20)
	for _, each in people do
		local side = if each.drifts then Set.APART else -Set.APART
		local middle = screen.width * Set.beside(Set.WHO, aspect, side)
		local w = math.floor(math.min(px(660), screen.width / 2 - gap - area.x))
		local x = math.floor(middle - w / 2)
		-- On a narrow screen the two would run into each other.
		x = if each.drifts
			then math.max(x, math.ceil((screen.width + gap) / 2))
			else math.min(x, math.floor((screen.width - gap) / 2) - w)
		x = math.clamp(x, area.x, area.x + area.w - w)
		local on = Going.drifts(view, screen) == each.drifts
		local can = not each.drifts or Going.alone(view) and state ~= nil
		table.insert(
			sheet,
			{
				x = x,
				y = y,
				w = w,
				h = bottom - y,
				fill = Look.back,
				fade = if on then 1 else 0.84,
				line = if on then Look.bone else Look.line,
				action = if can then { name = "way", arg = each.drifts } else nil,
			} :: Sheet.Element
		)
		local tall, pad = px(214), px(28)
		local ty = bottom - tall
		table.insert(
			sheet,
			{ x = x, y = ty - px(110), w = w, h = px(110), fill = Look.back, fade = 0.12, fades = "up" } :: Sheet.Element
		)
		Sheet.box(sheet, x, ty, w, tall, Look.back, 0.12)
		if on then
			Sheet.box(sheet, x, bottom - px(7), w, px(7), Look.bone)
		end
		local colour = if on then Look.text else Look.dim
		local inside = w - pad * 2
		ty = Look.words(
			sheet,
			x + pad,
			ty - px(10),
			inside,
			s,
			each.name,
			{ size = 50, bold = true, colour = colour }
		) + px(4)
		for _, line in each.lines do
			ty = Look.words(sheet, x + pad, ty, inside, s, line, { size = Look.head, colour = colour })
		end
		ty = bottom - px(56)
		Sheet.box(sheet, x + pad, ty - px(8), inside, 1, Look.line)
		Look.words(sheet, x + pad, ty, inside * 0.68, s, each.fact, { colour = Look.dim })
		Look.words(
			sheet,
			x + pad,
			ty,
			inside,
			s,
			each.value,
			{ bold = true, colour = each.colour, align = "right" }
		)
	end
	-- Who has to wait can still pick a time and see the place.
	local hour = Sky.hour(screen.now + Rules.GATHER, screen.late)
	foot(sheet, area, view, screen, {
		text = "NEXT",
		action = { name = "step", arg = "where" },
		ahead = if screen.knows then `{Sky.clock(hour)}, {string.lower(Night.word(hour))}` else nil,
	})
end

-- The sky from the first minute of a raid to the last, as a strip.
local function sky(sheet: Sheet.Sheet, x: number, y: number, w: number, h: number, hour: number, fade: number)
	for i = 0, SHADES - 1 do
		local from, to = w * i // SHADES, w * (i + 1) // SHADES
		Sheet.box(sheet, x + from, y, to - from, h, Night.sky(Night.at(hour, (i + 0.5) / SHADES)), fade)
	end
end

local function warning(view: View, screen: Screen): string?
	-- A drifter's things are borrowed, nobody knows yet what they are.
	if Going.drifts(view, screen) then
		return nil
	end
	return Night.blind(screen.person, Sky.hour(screen.now + Rules.GATHER, screen.late))
end

-- A line that warns who would walk into the dark and see nothing.
local function blind(sheet: Sheet.Sheet, area: Page.Area, x: number, y: number, w: number, text: string)
	local s, px = area.s, area.px
	local h = px(BLIND)
	Look.surface(sheet, x, y, w, h)
	Sheet.box(sheet, x, y, px(7), h, Look.amber)
	local room = w - px(40)
	Page.fit(sheet, x + px(24), y + px(8), room, px(32), s, text, {
		bold = true,
		colour = Look.amber,
	})
	Page.fit(sheet, x + px(24), y + px(40), room, px(28), s, Night.advice(), {
		size = Look.small,
		colour = Look.dim,
	})
end

-- Going in to learn: who else is in there, and what it costs.
local function practice(sheet: Sheet.Sheet, area: Page.Area, x: number, y: number, w: number, on: boolean)
	local s, px = area.s, area.px
	local h, box = px(PRACTICE), px(30)
	Look.choice(sheet, x, y, w, h, s, on, { name = "practice", arg = not on })
	Page.tick(sheet, area, x + px(22), y + (h - box) // 2, box, on)
	local left, room = x + px(70), w - px(86)
	Page.fit(sheet, left, y + px(8), room, px(32), s, "Practice raid", { bold = true })
	Page.fit(
		sheet,
		left,
		y + px(40),
		room,
		px(28),
		s,
		"No other players. You lose nothing and keep nothing",
		{
			size = Look.small,
			colour = if on then Look.text else Look.dim,
		}
	)
end

-- The two times of day.
local function times(sheet: Sheet.Sheet, area: Page.Area, screen: Screen, x: number, y: number, w: number)
	local s, px = area.s, area.px
	local gap, h = px(12), px(TIMES)
	local half = (w - gap) // 2
	local leaves = screen.now + Rules.GATHER
	for i, late in { false, true } do
		local tx = x + (i - 1) * (half + gap)
		local on = screen.late == late
		local hour = Sky.hour(leaves, late)
		local colour = if on then Look.text else Look.dim
		Look.choice(sheet, tx, y, half, h, s, on, { name = "late", arg = late })
		Look.words(sheet, tx + px(26), y + px(8), half - px(40), s, Sky.clock(hour), {
			size = 56,
			bold = true,
			colour = colour,
		})
		local words = `{Night.word(hour)}, {string.lower(Going.sky(leaves))}`
		Page.fit(
			sheet,
			tx + px(26),
			y + px(74),
			half - px(36),
			px(30),
			s,
			words,
			{ size = 24, colour = colour }
		)
		local turns = Night.turns(hour) or if Night.dark(hour) then "Stays dark" else "Stays light"
		Look.words(sheet, tx + px(26), y + px(106), half - px(36), s, turns, {
			size = Look.small,
			colour = Look.dim,
		})
		local edge = px(if on then 7 else 0)
		sky(sheet, tx + edge + 1, y + h - px(10), half - edge - 2, px(9), hour, if on then 0 else 0.4)
	end
	return y + h
end

-- 2: the map, and what is known about the pin that was clicked.
local function where(sheet: Sheet.Sheet, area: Page.Area, view: View, screen: Screen)
	local s, px = area.s, area.px
	local top, bottom = px(Look.NAV + 28), screen.height - px(GoLayout.FOOT + 28)
	local w = px(RIGHT)
	local x = area.x + area.w - w
	local ground = Grounds.get(screen.place) or Grounds.get(Grounds.NOW) :: Grounds.Ground
	table.move(
		ValleySheet.build({
			x = area.x,
			y = top,
			w = area.w - w - px(36),
			h = bottom - top,
			s = s,
			picked = ground.id,
			action = "place",
		}),
		1,
		100000,
		#sheet + 1,
		sheet
	)
	local y = Look.words(sheet, x, top - px(8), w, s, ground.name, { size = 58, bold = true })
	y = Look.words(sheet, x, y, w, s, Grounds.TOWN, { size = Look.head, colour = Look.dim }) + px(16)
	for _, line in Look.lines(ground.about, w, Look.body, s) do
		y = Look.words(sheet, x, y, w, s, line)
	end
	y += px(22)
	if not ground.open then
		Look.surface(sheet, x, y, w, px(96))
		Look.words(
			sheet,
			x + px(22),
			y + px(16),
			w - px(44),
			s,
			"Closed",
			{ bold = true, colour = Look.amber }
		)
		Look.words(
			sheet,
			x + px(22),
			y + px(50),
			w - px(44),
			s,
			"Nobody gets in there yet",
			{ colour = Look.dim }
		)
		foot(sheet, area, view, screen, { text = "CLOSED" })
		return
	end
	local row = px(44)
	local function fact(name: string, value: string)
		Sheet.box(sheet, x, y + row - 1, w, 1, Look.line, 0.4)
		Page.word(sheet, x, y, w, row, s, name, { colour = Look.dim })
		Page.word(sheet, x, y, w, row, s, value, { bold = true, align = "right" })
	end
	local practised = Going.practice(view, screen)
	for _, fixed in Grounds.facts(ground) do
		local each = fixed
		if practised and each.name == "Players" then
			each = { name = "Players", value = if Going.alone(view) then "Only you" else "Only your squad" }
		end
		-- What is too long for one line goes on under it.
		local room = w - Look.width(each.name, Look.body, s) - px(30)
		local lines = Look.lines(each.value, room, Look.body * 1.06, s)
		for i = 1, #lines - 1 do
			Page.word(sheet, x, y, w, row, s, lines[i], { bold = true, align = "right" })
			if i == 1 then
				Page.word(sheet, x, y, w, row, s, each.name, { colour = Look.dim })
			end
			y += px(34)
		end
		fact(if #lines == 1 then each.name else "", lines[#lines])
		y += row
	end
	local danger = ground.danger
	if danger then
		-- As many marks as it is dangerous.
		fact("Danger", Grounds.DANGER[danger])
		local colour = if danger >= 3 then Look.bad elseif danger == 2 then Look.amber else Look.good
		local mark, thick = px(28), px(8)
		local mx = x + w - Look.width(Grounds.DANGER[danger], Look.body, s) - px(22) - (mark + px(5)) * 3
		for i = 1, 3 do
			Sheet.box(
				sheet,
				mx + (i - 1) * (mark + px(5)),
				y + (row - thick) // 2,
				mark,
				thick,
				if i <= danger then colour else Look.line
			)
		end
		y += row
	end
	local dark = warning(view, screen)
	local under = bottom
		- px(TIMES + 44 + (if dark then BLIND + 16 else 0))
		- (if Going.drifts(view, screen) then px(36) else px(PRACTICE + 10))
	y = math.max(y + px(24), under)
	if dark then
		blind(sheet, area, x, y, w, dark)
		y += px(BLIND + 16)
	end
	y = Look.heading(sheet, x, y, w, s, "When")
	y = times(sheet, area, screen, x, y, w)
	if Going.drifts(view, screen) then
		Look.words(sheet, x, y + px(8), w, s, "A drifter also gets into a raid that is already on", {
			size = Look.small,
			colour = Look.dim,
		})
	else
		practice(sheet, area, x, y + px(10), w, practised)
	end
	foot(sheet, area, view, screen, { text = "NEXT", action = { name = "step", arg = "ready" } })
end

-- The one bright button of the last step, and why it can't be pressed.
local function start(view: View, screen: Screen): Main
	local mine: Going.Member? = nil
	local allReady = true
	for _, member in view.squad do
		if member.id == view.me then
			mine = member
		end
		if member.away or (member.id ~= view.leader and not member.ready) then
			allReady = false
		end
	end
	local state = view.drifter
	if not screen.loaded then
		return { text = "LOADING YOUR GEAR" }
	elseif state and Going.drifts(view, screen) then
		local left = state.readyAt - screen.now
		return if left > 0
			then { text = `READY IN {Sheet.clock(left)}` }
			else { text = "START", action = { name = "drift", arg = screen.late } }
	elseif view.leader == view.me then
		return if allReady
			then { text = "START", action = { name = "start", arg = screen.late } }
			else { text = "WAITING FOR YOUR SQUAD" }
	end
	local ready = mine ~= nil and mine.ready
	return {
		text = if ready then "NOT READY AFTER ALL" else "READY",
		main = not ready,
		action = { name = "ready", arg = not ready },
	}
end

-- 3: the squad on the left, your soldier, and what they carry on the right.
local function ready(sheet: Sheet.Sheet, area: Page.Area, view: View, screen: Screen)
	local s, px = area.s, area.px
	local top, bottom = px(Look.NAV + 28), screen.height - px(GoLayout.FOOT + 24)
	local w = px(LEFT)
	local seen = if screen.card then screen.card.id else nil
	local y = SquadLayout.draw(sheet, area, view, area.x, top, w, seen)
	if not Going.alone(view) then
		Look.button(sheet, area.x + w - px(124), y, px(124), px(42), s, {
			text = "Leave squad",
			size = 24,
			bare = true,
			quiet = true,
			middle = true,
			action = { name = "leave", arg = nil },
		})
		y += px(46)
	end
	y = SquadLayout.invites(sheet, view, area.x, y + px(14), w, bottom, s)
	y = SquadLayout.friends(sheet, area, view, screen.friends or {}, area.x, y + px(6), w, bottom)
	SquadLayout.people(sheet, area, view, area.x, y, w, bottom, seen)

	w = px(RIGHT)
	local x = area.x + area.w - w
	local ground = Grounds.get(Grounds.NOW) :: Grounds.Ground
	local h = px(104)
	Look.surface(sheet, x, top, w, h)
	Look.words(sheet, x + px(18), top + px(10), w * 0.62, s, ground.name, { size = 36, bold = true })
	-- The leader picked it, and everybody sees it.
	local leaves = screen.now + Rules.GATHER
	Look.words(sheet, x + px(18), top + px(10), w - px(36), s, Sky.clock(Sky.hour(leaves, screen.late)), {
		size = 36,
		bold = true,
		align = "right",
	})
	local practised = Going.practice(view, screen)
	local words = if practised
		then "Practice raid, nothing counts"
		elseif view.leader == view.me then `{Rules.LENGTH // 60} min, up to {Rules.PLAYERS} players`
		else "Your leader starts it"
	Look.words(sheet, x + px(18), top + px(60), w * 0.62, s, words, { colour = Look.dim })
	Look.words(sheet, x + px(18), top + px(60), w - px(36), s, Going.sky(leaves), {
		colour = Look.dim,
		align = "right",
	})
	local under = top + h
	local dark = warning(view, screen)
	if dark then
		under += px(8)
		blind(sheet, area, x, under, w, dark)
		under += px(BLIND)
	end
	CarryLayout.draw(sheet, area, view, screen, x, under + px(22), w, bottom)
	foot(sheet, area, view, screen, start(view, screen))
end

-- What is waited for, and for how long.
local function waits(view: View, queue: any, going: boolean, now: number): ArriveLayout.Wait
	local left = math.max(0, queue.leavesAt - now)
	local others = queue.players > #view.squad
	local count = `{queue.players} of {Rules.PLAYERS} are going`
	if queue.running then
		return {
			doing = "Going into a raid that has begun",
			note = count,
			clock = math.max(0, now - queue.leavesAt),
			clockNote = "since it began",
			share = 1,
		}
	elseif view.practice then
		return {
			doing = if going then "Leaving now" else "Practice raid",
			note = "Nobody else comes, nothing counts",
			clock = left,
			clockNote = "until it leaves",
			share = 1 - left / Rules.PRACTICE,
		}
	end
	return {
		doing = if going then "Leaving now" else "Waiting for players",
		note = if others then count else "Nobody else yet. It leaves anyway",
		clock = left,
		clockNote = "until it leaves, sooner when full",
		share = 1 - left / Rules.GATHER,
	}
end

-- After Start: the place, big, the squad, and how long it still takes.
local function waiting(sheet: Sheet.Sheet, area: Page.Area, view: View, screen: Screen)
	local s, px = area.s, area.px
	local queue = view.queue :: any
	local ground = Grounds.get(Grounds.NOW) :: Grounds.Ground
	local going = Going.leaving(view, screen.now)
	local x = area.x
	local clock = Sky.clock(Sky.hour(queue.leavesAt, queue.late))
	local sky = string.lower(Going.sky(queue.leavesAt))
	local when = `{Grounds.TOWN}, {clock}, {sky}`
	local y = ArriveLayout.title(sheet, x, px(Look.NAV + 64), px(1000), s, ground.name, when)
	SquadLayout.draw(sheet, area, view, x, y + px(56), px(LEFT))
	local leads = view.leader == view.me
	foot(sheet, area, view, screen, {
		text = if going then "TOO LATE TO STOP" elseif leads then "CANCEL" else "YOUR LEADER CAN CANCEL",
		main = false,
		action = if leads and not going then { name = "stop", arg = nil } else nil,
	})
	local wait = waits(view, queue, going, screen.now)
	ArriveLayout.wait(sheet, x, area.x + area.w, screen.height - px(GoLayout.FOOT), screen.width, s, wait)
end

function GoLayout.solve(view: View, screen: Screen): Sheet.Sheet
	local step = Going.step(view, screen) or "who"
	-- How much of the tunnel is seen, and where.
	local clear = if step == "ready" and view.queue == nil then { 560, -560 } else nil
	local veil = if step == "where" then Page.VEIL elseif clear then nil else 1
	local sheet, area = Page.start(screen.width, screen.height, clear, veil)
	if view.queue then
		ArriveLayout.shade(sheet, screen.width, screen.height)
		waiting(sheet, area, view, screen)
	elseif step == "who" then
		who(sheet, area, view, screen)
	elseif step == "where" then
		where(sheet, area, view, screen)
	else
		ready(sheet, area, view, screen)
	end
	if screen.whole ~= false then
		SquadLayout.names(sheet, view, screen, area.s)
	end
	if screen.card and step == "ready" and view.queue == nil then
		local x, y = area.x + area.px(LEFT + 14), area.px(Look.NAV + 28)
		PersonLayout.draw(sheet, area.s, x, y, screen.card, screen.stranger == screen.card.id)
	end
	head(sheet, area, view, screen, step)
	return sheet
end

return GoLayout
