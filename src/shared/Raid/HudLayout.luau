--!strict
-- Everything the raid shows on screen: waiting for the others and the first words
-- (Raid/ArriveLayout), the clock and the ways out, and what the extract you stand in says. What is about yourself
-- (body, breath, magazine) is in Raid/StatusLayout, how it ended in Raid/EndLayout. The top
-- middle is left free for the compass, and nothing stands over the gun.
local ArriveLayout = require("./ArriveLayout")
local EndLayout = require("./EndLayout")
local Extracts = require("./Extracts")
local Items = require("../Items")
local Leave = require("../View/Leave")
local Letters = require("../Menu/Letters")
local Look = require("../Menu/Look")
local Rules = require("./Rules")
local Sheet = require("../Menu/Sheet")
local StatusLayout = require("./StatusLayout")
local Style = require("../Menu/Style")
local Train = require("./Train")

-- `has`: what it asks for is with you.
export type Way = { id: string, position: Vector3, open: boolean, has: boolean? }

export type View = {
	width: number,
	height: number,
	now: number,
	phase: "waiting" | "running" | "over",
	here: number,
	expected: number,
	place: string, -- what it is called, and how it is there: "Evening, 16:49"
	when: string,
	waited: number, -- seconds, for the others
	startsAt: number?, -- all are here, and it is being counted down
	black: number?, -- how much of client/Curtain there is, 0 to 1, and for how many seconds already
	shut: number?,
	got: number?, -- things of the street that are here,
	all: number?, -- and how many it takes
	mates: { { name: string, here: boolean } }, -- your squad, you first
	arrived: number?, -- seconds since you stand there
	endsAt: number?,
	exits: { Way },
	showing: boolean, -- the clock and the ways out
	exit: { id: string, status: Extracts.Status, changesAt: number?, leaveAt: number?, early: boolean? }?,
	has: boolean, -- carrying what this extract asks for
	result: EndLayout.Result?,
	since: number?, -- seconds since the result
	name: string?, -- what your soldier is called
	page: number?, -- of the result, and seconds since it opened
	turned: number?,
	practice: boolean?, -- nobody else in there, and nothing of it counts
	outlook: number?, -- how much of the place is seen while waiting, 0 to 1
	watching: string?, -- the squad mate whose eyes these are
	quests: { { text: string, count: string } }, -- what is still to do
	news: { string },
	-- A quest wants something left here.
	spot: { item: string, photo: boolean, has: boolean, doneAt: number?, takes: number }?,
	gained: number, -- experience in this raid
	grown: EndLayout.Growth?, -- and what else got better, at its end
	xp: number,
	death: EndLayout.Death?,
	ride: Leave.How?, -- what is seen first after getting out
	open: number?, -- how much of client/Ending is to be seen
	mark: { x: number, y: number, text: string, shown: number? }?,
	status: StatusLayout.Status,
	night: number?, -- how dark it is outside, 0 to 1 (Raid/Night)
	frames: number?, -- pictures a second, for who wants to see it
}

local HudLayout = {}

local CLOSED: Style.Colour = { 182, 184, 176 } -- a way out that is shut: quieter, still to be read on grass

HudLayout.NIGHT = 0.3 -- how much darker everything is at night
HudLayout.LINE = 76 -- letters that fit in a line of news

local QUESTS = 5 -- at most this many lines
local DARK = 0.7 -- seconds before the start that the page takes to go black
local SLOW = 3 -- seconds of black until it says why
local MISSING = 1.5 -- the same when something of the street isn't here yet
local TOP = 58 -- pixels the compass needs, at every size

HudLayout.KEYS = {
	"[Right mouse]  Aim",
	"[R]  Change the magazine",
	"[X]  See how full it is",
	"[Shift]  Run",
	"[C]  Crouch",
	"[Q]  Lean left",
	"[E]  Lean right",
	"[F]  Open, search, take",
	"[Tab]  Your gear",
	"[M]  Map",
	"[H]  Treat your wounds",
	"[O]  Time and ways out",
	"[P]  Settings and all keys",
}
-- And with others in the squad.
HudLayout.SQUAD_KEYS = {
	"[Middle mouse]  Point at something",
	"[Y]  Ask your squad for help",
	"[U]  Call your squad over",
}

-- What an extract asks for, in a few words.
function HudLayout.asks(def: Extracts.Def, has: boolean?): string
	if def.key then
		return if has then "You have the key" else "Needs a key"
	elseif def.pay then
		return if has then `You have {Sheet.number(def.pay)} Marks` else `Costs {Sheet.number(def.pay)} Marks`
	elseif def.together then
		return "Whole squad"
	elseif def.call then
		return if has then "You have the radio" else "Needs a radio"
	elseif def.train then
		return "Some raids, any time"
	end
	return ""
end

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

-- A bar that fills up from the left.
local function bar(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, share: number)
	local thick = math.max(3, px(5, s))
	Sheet.box(sheet, x, y, w, thick, Look.back, 0.4)
	Sheet.box(sheet, x, y, w * math.clamp(share, 0, 1), thick, Look.bone)
end

local function prompt(sheet: Sheet.Sheet, view: View, y: number, s: number, text: string, colour: any?)
	Look.prompt(sheet, view.width / 2, y, s, text, colour)
end

-- Where one goes and when. It stands still from the waiting page through the black
-- until the street opens; returns where the next thing can start.
local function goal(sheet: Sheet.Sheet, view: View, s: number, fade: number?): number
	local edge = px(ArriveLayout.EDGE, s)
	return ArriveLayout.title(sheet, edge, px(76, s), view.width - edge * 2, s, view.place, view.when, fade)
end

local function waiting(sheet: Sheet.Sheet, view: View, s: number)
	-- With a look at the place behind it (client/Outlook).
	local width, height = view.width, view.height
	Sheet.box(sheet, 0, 0, width, height, Look.back, 0.75 * (view.outlook or 0))
	ArriveLayout.shade(sheet, width, height)
	local edge = px(ArriveLayout.EDGE, s)
	local top = px(76, s)
	local y = goal(sheet, view, s)
	if view.practice then
		y = Look.words(sheet, edge, y + px(10, s), width // 2, s, "Practice raid, nothing counts", {
			colour = Look.amber,
		})
	end
	y += px(52, s)
	if #view.mates > 1 then
		local w, row = px(440, s), px(46, s)
		y = Look.heading(sheet, edge, y, w, s, "Squad")
		for _, mate in view.mates do
			local colour = if mate.here then Look.good else Look.dim
			Sheet.box(sheet, edge, y + px(6, s), px(5, s), px(28, s), colour)
			Look.words(sheet, edge + px(20, s), y + px(4, s), w * 0.65, s, mate.name, { bold = true })
			Look.words(sheet, edge, y + px(4, s), w, s, if mate.here then "Here" else "On the way", {
				colour = colour,
				align = "right",
			})
			y += row
		end
	end
	-- What a new player has to know, while there is time to read it.
	local w, row, pad = px(400, s), px(41, s), px(26, s)
	local lines = table.clone(HudLayout.KEYS)
	if #view.mates > 1 then
		table.move(HudLayout.SQUAD_KEYS, 1, #HudLayout.SQUAD_KEYS, #lines, lines)
		table.insert(lines, HudLayout.KEYS[#HudLayout.KEYS]) -- the settings stay the last
	end
	local x, ky = width - edge - pad - w, top + px(22, s)
	table.insert(
		sheet,
		{
			x = x - pad,
			y = ky - pad,
			w = w + pad * 2,
			h = #lines * row + px(50, s) + pad * 2,
			fill = Look.back,
			fade = 0.35,
		} :: Sheet.Element
	)
	ky = Look.heading(sheet, x, ky, w, s, "Keys") + px(8, s)
	local keyW = px(150, s)
	for _, line in lines do -- "LB + Right" on a controller
		local key = string.match(Look.named(line), "^%[(.-)%]%s")
		keyW = math.max(keyW, Look.width(key or "", Look.body, s) + px(26, s))
	end
	for i, line in lines do
		local key, does = string.match(Look.named(line), "^%[(.-)%]%s+(.*)$")
		Look.words(sheet, x, ky + (i - 1) * row, keyW, s, key or "", { bold = true })
		Look.words(sheet, x + keyW, ky + (i - 1) * row, w - keyW, s, does or "", { colour = Look.dim })
	end
	local note = `{view.here} of {view.expected} are here`
	if view.startsAt == nil then
		ArriveLayout.wait(sheet, edge, width - edge, height, width, s, {
			doing = "Waiting for players",
			note = if view.waited > Rules.ARRIVE then `{note}. This takes longer than usual` else note,
			clock = view.waited,
			clockNote = "waited so far",
			share = view.here / math.max(1, view.expected),
		})
		return
	end
	local left = math.max(0, view.startsAt - view.now)
	ArriveLayout.wait(sheet, edge, width - edge, height, width, s, {
		doing = "Going in",
		note = note,
		clock = math.ceil(left),
		clockNote = "until you are out there",
		share = 1 - left / Rules.COUNT,
	})
	if left < DARK then
		Sheet.box(sheet, 0, 0, width, height, { 0, 0, 0 }, left / DARK)
		goal(sheet, view, s)
	end
end

-- Where and when one is, for the first seconds.
local function arrived(sheet: Sheet.Sheet, view: View, s: number)
	local gone = ArriveLayout.gone(view.arrived :: number)
	if gone < 1 then
		local lines = { view.when, ArriveLayout.date(view.now) }
		if view.name then
			table.insert(lines, view.name)
		end
		if view.practice then
			table.insert(lines, "Practice raid, nothing counts")
		end
		local x = px(StatusLayout.EDGE, s)
		ArriveLayout.arrived(sheet, x, math.floor(view.height * 0.3), s, view.place, lines, gone)
	end
end

-- Top left, one under the other.
local function news(sheet: Sheet.Sheet, view: View, s: number)
	local x, row = px(StatusLayout.EDGE, s), px(36, s)
	if #view.news > 0 then
		Look.shade(sheet, 0, x - px(12, s), px(960, s), #view.news * row + px(22, s), "right")
	end
	for i, line in view.news do
		Look.words(
			sheet,
			x,
			x + (i - 1) * row,
			math.ceil(Look.width(string.rep("m", HudLayout.LINE), Look.body, s)),
			s,
			line
		)
	end
end

local function spot(sheet: Sheet.Sheet, view: View, s: number)
	local here = view.spot :: any
	local y = math.floor(view.height * StatusLayout.MIDDLE) + px(Look.PROMPT + 24, s)
	if here.doneAt then
		local w = px(300, s)
		prompt(
			sheet,
			view,
			y,
			s,
			if here.photo then "Taking the picture, stand still" else "Hiding it, stay close",
			Look.text
		)
		local under = y + px(Look.PROMPT + 6, s)
		bar(sheet, (view.width - w) / 2, under, w, s, 1 - (here.doneAt - view.now) / here.takes)
		return
	end
	local name = Items.name(here.item)
	local text = if here.has
		then if here.photo then "[F]  Take a picture" else `[F]  Leave it here: {name}`
		elseif here.photo then `A picture is wanted from here: put a {name} in a special slot`
		else `Something should be left here: {name}`
	prompt(sheet, view, y, s, text)
end

-- Top right: letters on a soft dark edge, no box. A long quest takes two lines.
local function clock(sheet: Sheet.Sheet, view: View, s: number)
	local left = (view.endsAt or view.now) - view.now
	local row, line, gap = px(36, s), px(27, s), px(18, s)
	local counts = px(80, s)
	-- No wider than what is in it.
	local w, asked = px(320, s), false
	for _, exit in view.exits do
		local def = Extracts.get(exit.id)
		if def and (not exit.open or HudLayout.asks(def) ~= "") then
			w, asked = px(420, s), true
		end
	end
	local quests: { { lines: { string }, count: string } } = {}
	local h = px(62, s) + (if #view.exits > 0 then gap + #view.exits * row else 0)
	for i = 1, math.min(#view.quests, QUESTS) do
		local quest = view.quests[i]
		w = math.clamp(math.ceil(Letters.width(quest.text, Look.body * s)) + counts, w, px(500, s))
		quests[i] = { lines = { quest.text }, count = quest.count }
	end
	for i, quest in quests do
		quest.lines = Look.wrap(quest.lines[1], w - counts, Look.body * s, 2)
		h += (if i == 1 then gap else 0) + row + (#quest.lines - 1) * line
	end
	local edge = px(StatusLayout.EDGE, s)
	local x, y = view.width - w - edge, edge - px(12, s)
	Look.shade(sheet, view.width, 0, (w + edge) * 1.45, y + h + px(50, s), "left")
	Look.words(sheet, x, y, w, s, Sheet.clock(left), {
		size = 50,
		bold = true,
		align = "right",
		colour = if left < 300 then Look.bad else Look.text,
	})
	y += px(62, s) + (if #view.exits > 0 then gap else 0)
	for _, exit in view.exits do
		local def = Extracts.get(exit.id)
		if def then
			local note = if exit.open then HudLayout.asks(def, exit.has) else "Closed today"
			local colour = if exit.open then Look.text else CLOSED
			-- Names alone stand under the clock.
			Look.words(sheet, x, y, w, s, def.name, {
				colour = colour,
				align = if asked or #quests > 0 then "left" else "right",
			})
			-- As bright as the name: behind it is grass and sky.
			Look.words(sheet, x, y, w, s, note, {
				colour = if not exit.open then CLOSED elseif exit.has then Look.good else Look.amber,
				align = "right",
			})
		end
		y += row
	end
	y += gap
	for _, quest in quests do
		Look.words(sheet, x, y, w, s, quest.count, { align = "right" })
		for i, text in quest.lines do
			Look.words(sheet, x, y + (i - 1) * line, w - counts, s, text)
		end
		y += row + (#quest.lines - 1) * line
	end
end

-- The line under the name of the extract. A padlock says no: coloured letters are
-- lost against a pale sky.
local function says(view: View, def: Extracts.Def): (string, Style.Colour)
	local exit = view.exit :: any
	local status: Extracts.Status = exit.status
	if status == "open" and exit.leaveAt then
		return "", Look.text -- the seconds say it
	elseif status == "open" and def.train then
		return "On board. Stay until it leaves", Look.text
	elseif status == "coming" then
		return `Pickup arrives in {Sheet.clock(exit.changesAt - view.now)}`, Look.text
	elseif status == "closed" then
		return "[lock]  Not running today. Find another way out", Look.text
	elseif status == "key" then
		local name = Items.name(def.key :: string)
		if view.has then
			return `[F]  Open with the {name}`, Look.text
		end
		return `[lock]  Needs the {name}`, Look.text
	elseif status == "pay" then
		local amount = Sheet.number(def.pay :: number)
		if view.has then
			return `[F]  Pay the guard {amount} Marks`, Look.text
		end
		return `[lock]  The guard wants {amount} Marks. You don't have that on you`, Look.text
	elseif status == "squad" then
		return "[lock]  Only with a squad mate, and everyone still alive has to be here", Look.text
	elseif status == "call" then
		local name = Items.name((def.call :: any).item)
		if view.has then
			return `[F]  Call the pickup with the {name}`, Look.text
		end
		return `[lock]  Needs a {name} to call the pickup`, Look.text
	end
	return "", Look.text
end

local EARLY = "Too early: you couldn't sell your finds on the market"

-- Under the compass: which way out this is, and what it wants or how long to stay.
local function standing(sheet: Sheet.Sheet, view: View, s: number)
	local exit = view.exit :: any
	local def = Extracts.get(exit.id)
	if def == nil then
		return
	end
	local text, colour = says(view, def)
	local leaving = exit.status == "open" and exit.leaveAt ~= nil
	local y = math.max(TOP, px(76, s))
	local early = exit.early and exit.status ~= "closed"
	local high = px(44 + (if leaving then 100 else Look.PROMPT) + (if early then 70 else 0), s)
	local wide = math.max(
		Look.width(def.name, 34, s),
		if early then Look.width(EARLY, Look.body, s) + px(40, s) else 0,
		if leaving then px(300, s) else Look.width(text, Look.body, s) + px(40, s)
	)
	Look.shade(sheet, view.width / 2, y - px(24, s), wide * 1.5, high + px(52, s), "middle", -0.3)
	y = Look.words(sheet, 0, y, view.width, s, def.name, { size = 34, bold = true, align = "middle" })
	if leaving then
		local left, w = math.max(0, exit.leaveAt - view.now), px(300, s)
		y = Look.words(sheet, 0, y, view.width, s, string.format("%.1f", left), {
			size = 64,
			bold = true,
			align = "middle",
			colour = Look.good,
		})
		local whole = if def.train then Train.WHISTLE else def.stay
		bar(sheet, (view.width - w) / 2, y, w, s, 1 - left / whole)
		y += px(12, s)
	end
	if text ~= "" then
		Look.prompt(sheet, view.width / 2, y + px(4, s), s, text, colour, true)
		y += px(4 + Look.PROMPT, s)
	end
	if early then
		Look.words(sheet, 0, y + px(6, s), view.width, s, EARLY, { align = "middle", bold = true })
	end
end

-- Only a line at the foot, the rest is what the mate sees.
local function watching(sheet: Sheet.Sheet, view: View, s: number)
	local y = view.height - px(74, s)
	local middle, name = view.width / 2, view.watching :: string
	Look.shade(sheet, middle, y - px(84, s), px(720, s), px(156, s), "middle")
	Look.words(sheet, 0, y - px(98, s), view.width, s, "Watching", {
		size = Look.small,
		colour = Look.dim,
		align = "middle",
	})
	Look.words(sheet, 0, y - px(76, s), view.width, s, name, { size = 34, bold = true, align = "middle" })
	for i, key in { { "[R]  Next squad mate", "watch" }, { "[F]  Main menu", "next" } } do
		local x = middle + px(if i == 1 then -170 else 170, s)
		Look.prompt(sheet, x, y, s, key[1], nil, true, { name = key[2] })
	end
end

function HudLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	-- Small windows keep letters that can be read.
	local s = math.max(0.6, math.min(view.width / 1920, view.height / 1080))
	if view.watching then
		watching(sheet, view, s)
		Sheet.dim(sheet, 1 - HudLayout.NIGHT * (view.night or 0))
	elseif view.result or view.death then
		EndLayout.draw(sheet, view, s)
	elseif view.phase == "waiting" then
		waiting(sheet, view, s)
	else
		local black = view.black or 0
		if black < 1 then
			StatusLayout.draw(sheet, view.width, view.height, s, view.status)
			Sheet.dim(sheet, 1 - black)
		elseif (view.shut or 0) > (if (view.got or 0) < (view.all or 0) then MISSING else SLOW) then
			ArriveLayout.slow(sheet, px(ArriveLayout.EDGE, s), view.height, s, view.got, view.all)
		end
		if black > 0 then
			goal(sheet, view, s, 1 - black)
		end
		if view.arrived then
			arrived(sheet, view, s)
		end
		if view.phase == "running" then
			if view.showing then
				clock(sheet, view, s)
			end
			if view.exit then
				standing(sheet, view, s)
			end
			if view.spot then
				spot(sheet, view, s)
			end
		end
		news(sheet, view, s)
		if view.frames then
			local text, y = `{view.frames} frames a second`, px(12, s)
			Look.words(sheet, px(14, s), y, px(300, s), s, text, { size = Look.small, colour = Look.dim })
		end
		Sheet.dim(sheet, 1 - HudLayout.NIGHT * (view.night or 0))
	end
	return sheet
end

return HudLayout
