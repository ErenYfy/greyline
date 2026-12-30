--!strict
-- Everything the raid shows on screen: waiting for the others, the clock and
-- the ways out, and what the extract you stand in says. What is about yourself
-- (body, breath, magazine) is in Raid/StatusLayout, how it ended in Raid/EndLayout. The top
-- middle is left free for the compass, and nothing stands over the gun.
local EndLayout = require("./EndLayout")
local Extracts = require("./Extracts")
local Items = require("../Items")
local Look = require("../Menu/Look")
local Sheet = require("../Menu/Sheet")
local StatusLayout = require("./StatusLayout")
local Story = require("./Story")
local Style = require("../Menu/Style")

export type View = {
	width: number,
	height: number,
	keys: ((text: string) -> string)?, -- puts the player's own keys into "[F]  Open"
	now: number,
	phase: "waiting" | "running" | "over",
	here: number,
	expected: number,
	endsAt: number?,
	exits: { { id: string, position: Vector3, open: boolean } },
	showing: boolean, -- the clock and the ways out
	me: Vector3?,
	exit: { id: string, status: Extracts.Status, changesAt: number?, leaveAt: number? }?,
	has: boolean, -- carrying what this extract asks for
	result: EndLayout.Result?,
	since: number?, -- seconds since the result
	name: string?, -- what your soldier is called
	page: number?, -- of the result, and seconds since it opened
	turned: number?,
	outlook: number?, -- how much of the place is seen while waiting, 0 to 1
	watching: string?, -- the squad mate whose eyes these are
	quests: { { text: string, count: string } }, -- what is still to do
	news: { string },
	-- A quest wants something left here.
	spot: { item: string, photo: boolean, has: boolean, doneAt: number?, takes: number }?,
	gained: number, -- experience in this raid
	xp: number,
	death: EndLayout.Death?,
	ride: boolean?, -- the bus is seen leaving first
	open: number?, -- how much of client/Ending is to be seen
	mark: { x: number, y: number, text: string }?,
	status: StatusLayout.Status,
}

local HudLayout = {}

local QUESTS = 5 -- at most this many lines
local TOP = 58 -- pixels the compass needs, at every size

-- What a new player has to know, while there is time to read it.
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
local WINDS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }

-- North on the map is -Z.
function HudLayout.heading(from: Vector3, to: Vector3): string
	local turn = math.atan2(to.X - from.X, -(to.Z - from.Z)) / (math.pi / 4)
	return WINDS[math.floor(turn + 0.5) % 8 + 1]
end

local function itemName(id: string): string
	local def = Items.get(id)
	return if def then def.name else id
end

-- What an extract asks for, in a few words.
function HudLayout.asks(def: Extracts.Def): string
	if def.key then
		return "Needs a key"
	elseif def.pay then
		return `{Sheet.number(def.pay)} Marks`
	elseif def.together then
		return "Whole squad"
	elseif def.call then
		return "Needs a radio"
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
	Look.prompt(sheet, view.width / 2, y, s, if view.keys then view.keys(text) else text, colour)
end

local function waiting(sheet: Sheet.Sheet, view: View, s: number)
	-- With a look at the place behind it (client/Outlook).
	Sheet.box(sheet, 0, 0, view.width, view.height, Look.back, 0.5 * (view.outlook or 0))
	local w = px(1200, s)
	local x, y = math.floor((view.width - w) / 2), math.floor(view.height * 0.24)
	y = Look.words(sheet, x, y, w, s, "HALVARD", { size = 84, bold = true })
	local text = if view.here >= view.expected
		then "Going in"
		else `Waiting for the others, {view.here} of {view.expected} are here`
	y = Look.words(sheet, x, y, w, s, text, { size = Look.head, colour = Look.dim }) + px(20, s)
	bar(sheet, x, y, w, s, view.here / math.max(1, view.expected))
	y += px(70, s)
	local column, row = math.floor(w / 3), px(54, s)
	local tall = math.ceil(#HudLayout.KEYS / 3)
	for i, line in HudLayout.KEYS do
		local shown = if view.keys then view.keys(line) else line
		local key, does = string.match(shown, "^%[(.-)%]%s*(.*)$")
		local keyW = px(130, s)
		local kx, ky = x + (i - 1) // tall * column, y + (i - 1) % tall * row
		Look.words(sheet, kx, ky, keyW, s, key or "", { bold = true })
		Look.words(sheet, kx + keyW, ky, column - keyW, s, does or "", { colour = Look.dim })
	end
end

-- Top left, one under the other.
local function news(sheet: Sheet.Sheet, view: View, s: number)
	local x, row = px(StatusLayout.EDGE, s), px(36, s)
	if #view.news > 0 then
		Look.shade(sheet, 0, x - px(12, s), px(760, s), #view.news * row + px(22, s), "right")
	end
	for i, line in view.news do
		Look.words(sheet, x, x + (i - 1) * row, px(660, s), s, line)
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
	local name = itemName(here.item)
	local text = if here.has
		then if here.photo then "[F]  Take a picture" else `[F]  Leave it here: {name}`
		elseif here.photo then `A picture is wanted from here: put a {name} in a special slot`
		else `Something should be left here: {name}`
	prompt(sheet, view, y, s, text)
end

-- Top right: letters on a soft dark edge, no box.
local function clock(sheet: Sheet.Sheet, view: View, s: number)
	local left = (view.endsAt or view.now) - view.now
	local row, gap = px(36, s), px(18, s)
	-- No wider than what is in it.
	local w = px(320, s)
	for _, exit in view.exits do
		local def = Extracts.get(exit.id)
		if def and (not exit.open or HudLayout.asks(def) ~= "") then
			w = px(500, s)
		end
	end
	for i = 1, math.min(#view.quests, QUESTS) do
		local long = Look.width(view.quests[i].text, Look.body, s) + px(90, s)
		w = math.clamp(long, w, px(500, s))
	end
	local edge = px(StatusLayout.EDGE, s)
	local x, y = view.width - w - edge, edge - px(12, s)
	local quests = math.min(#view.quests, QUESTS)
	local h = px(62, s)
		+ (if #view.exits > 0 then gap + #view.exits * row else 0)
		+ (if quests > 0 then gap + quests * row else 0)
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
			local where = ""
			if view.me then
				local metres = (exit.position - view.me).Magnitude / Story.METRE
				where = `{HudLayout.heading(view.me, exit.position)}  {math.floor(metres + 0.5)} m`
			end
			local note = if exit.open then HudLayout.asks(def) else "Closed today"
			local colour = if exit.open then Look.text else Look.dim
			Look.words(sheet, x, y, px(205, s), s, def.name, { colour = colour })
			Look.words(sheet, x + px(210, s), y, px(165, s), s, note, { colour = Look.dim })
			Look.words(sheet, x + w - px(120, s), y, px(120, s), s, where, {
				bold = exit.open,
				colour = colour,
				align = "right",
			})
		end
		y += row
	end
	y += gap
	for i = 1, quests do
		local quest = view.quests[i]
		Look.words(sheet, x, y, w - px(80, s), s, quest.text)
		Look.words(sheet, x, y, w, s, quest.count, { align = "right" })
		y += row
	end
end

-- The line under the name of the extract, and whether it's good news.
local function says(view: View, def: Extracts.Def): (string, Style.Colour)
	local exit = view.exit :: any
	local status: Extracts.Status = exit.status
	if status == "open" and exit.leaveAt then
		return "", Look.text -- the seconds say it
	elseif status == "coming" then
		return `Pickup arrives in {Sheet.clock(exit.changesAt - view.now)}`, Look.text
	elseif status == "closed" then
		return "Not running today. Find another way out", Look.amber
	elseif status == "key" then
		local name = itemName(def.key :: string)
		if view.has then
			return `[F]  Open with the {name}`, Look.text
		end
		return `Locked. Needs the {name}`, Look.amber
	elseif status == "pay" then
		local amount = Sheet.number(def.pay :: number)
		if view.has then
			return `[F]  Pay the guard {amount} Marks`, Look.text
		end
		return `The guard wants {amount} Marks. You don't have that on you`, Look.amber
	elseif status == "squad" then
		return "Only with a squad mate, and everyone still alive has to be here", Look.amber
	elseif status == "call" then
		local name = itemName((def.call :: any).item)
		if view.has then
			return `[F]  Call the pickup with the {name}`, Look.text
		end
		return `Needs a {name} to call the pickup`, Look.amber
	end
	return "", Look.text
end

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
	local high = px(44 + (if leaving then 100 else Look.PROMPT), s)
	local wide = math.max(
		Look.width(def.name, 34, s),
		if leaving then px(300, s) else Look.width(text, Look.body, s) + px(40, s)
	)
	Look.shade(sheet, view.width / 2, y - px(24, s), wide * 1.5, high + px(52, s), "middle")
	y = Look.words(sheet, 0, y, view.width, s, def.name, { size = 34, bold = true, align = "middle" })
	if leaving then
		local left, w = math.max(0, exit.leaveAt - view.now), px(300, s)
		y = Look.words(sheet, 0, y, view.width, s, string.format("%.1f", left), {
			size = 64,
			bold = true,
			align = "middle",
			colour = Look.good,
		})
		bar(sheet, (view.width - w) / 2, y, w, s, 1 - left / def.stay)
		y += px(12, s)
	end
	if text ~= "" then
		text = if view.keys then view.keys(text) else text
		Look.prompt(sheet, view.width / 2, y + px(4, s), s, text, colour, true)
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
	for i, text in { "[R]  Next squad mate", "[F]  Back to the lobby" } do
		local x = middle + px(if i == 1 then -170 else 170, s)
		Look.prompt(sheet, x, y, s, if view.keys then view.keys(text) else text, nil, true)
	end
end

function HudLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	-- Small windows keep letters that can be read.
	local s = math.max(0.6, math.min(view.width / 1920, view.height / 1080))
	if view.watching then
		watching(sheet, view, s)
	elseif view.result or view.death then
		EndLayout.draw(sheet, view, s)
	elseif view.phase == "waiting" then
		waiting(sheet, view, s)
	else
		StatusLayout.draw(sheet, view.width, view.height, s, view.status)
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
	end
	return sheet
end

return HudLayout
