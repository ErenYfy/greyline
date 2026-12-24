--!strict
-- Everything the raid shows on screen: waiting for the others, the clock and
-- the ways out, what the extract you stand in says, and how it ended. The foot
-- of the screen (body, breath, magazine) is in Raid/StatusLayout. The top middle
-- is left free for the compass.
local Extracts = require("./Extracts")
local Items = require("../Items")
local QuestLayout = require("../Progress/QuestLayout")
local Sheet = require("../Menu/Sheet")
local Standing = require("./Standing")
local StatusLayout = require("./StatusLayout")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")

export type View = {
	width: number,
	height: number,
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
	result: {
		outcome: "extracted" | "died" | "missing",
		exit: string?,
		time: number,
		players: number,
		enemies: number,
		found: number,
		backAt: number,
		mates: number, -- of the squad, still in the raid
		standing: number?, -- after a drifter run
	}?,
	watching: string?, -- the squad mate whose eyes these are
	quests: { { text: string, count: string } }, -- what is still to do
	news: { string },
	-- A quest wants something left here.
	spot: { item: string, photo: boolean, has: boolean, doneAt: number?, takes: number }?,
	gained: number, -- experience in this raid
	xp: number,
	death: { reason: string, shown: number }?, -- shown is 0 to 1
	status: StatusLayout.Status,
}

local HudLayout = {}

local QUESTS = 8 -- at most this many lines
local METRE = 3.57 -- studs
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
local function asks(def: Extracts.Def): string
	if def.key then
		return `{itemName(def.key)} needed`
	elseif def.pay then
		return `{Sheet.number(def.pay)} Marks`
	elseif def.together then
		return "Whole squad"
	elseif def.call then
		return `{itemName(def.call.item)} needed`
	end
	return ""
end

-- A bar that fills up from the left.
local function bar(sheet: Sheet.Sheet, x: number, y: number, w: number, s: number, share: number)
	local thick = math.max(2, 3 * s)
	Sheet.box(sheet, x, y, w, thick, Style.line, 0.3)
	Sheet.box(sheet, x, y, w * math.clamp(share, 0, 1), thick, Style.accent)
end

local function waiting(sheet: Sheet.Sheet, view: View, s: number)
	local middle, w = view.height / 2, 420 * s
	Sheet.box(sheet, 0, 0, view.width, view.height, Style.back)
	Sheet.text(sheet, 0, middle - 70 * s, view.width, "HALVARD", {
		size = 44 * s,
		align = "middle",
		bold = true,
		spaced = true,
	})
	bar(sheet, (view.width - w) / 2, middle + 8 * s, w, s, view.here / math.max(1, view.expected))
	local text = if view.here >= view.expected
		then "Going in"
		else `Waiting for the others, {view.here} of {view.expected} are here`
	Sheet.text(sheet, 0, middle + 26 * s, view.width, text, {
		size = 16 * s,
		colour = Style.dim,
		align = "middle",
	})
end

local function news(sheet: Sheet.Sheet, view: View, s: number)
	for i, line in view.news do
		local y = view.height * 0.69 + (i - 1) * 28 * s
		local look = { size = 16 * s, align = "middle", colour = Style.accentHigh } :: any
		Widgets.shade(sheet, view.width / 2, y, s, line, 16 * s, 0.5)
		Sheet.text(sheet, 0, y, view.width, line, look)
	end
end

local function spot(sheet: Sheet.Sheet, view: View, s: number)
	local here = view.spot :: any
	local y = view.height * 0.6 + 34 * s
	if here.doneAt then
		local text = if here.photo then "Taking the picture, stand still" else "Hiding it, stay close"
		local w = 260 * s
		Widgets.prompt(sheet, view.width / 2, y, s, text, Style.text)
		bar(sheet, (view.width - w) / 2, y + 34 * s, w, s, 1 - (here.doneAt - view.now) / here.takes)
		return
	end
	local name = itemName(here.item)
	local text = if here.has
		then if here.photo then "[F]  Take a picture" else `[F]  Leave it here: {name}`
		elseif here.photo then `A picture is wanted from here: put a {name} in a special slot`
		else `Something should be left here: {name}`
	Widgets.prompt(sheet, view.width / 2, y, s, text)
end

local function clock(sheet: Sheet.Sheet, view: View, s: number)
	local left = (view.endsAt or view.now) - view.now
	local pad, line = 20 * s, 27 * s
	local w = 440 * s
	local x, y = view.width - w - 40 * s, 40 * s
	local quests = math.min(#view.quests, QUESTS)
	local h = 70 * s
		+ (if #view.exits > 0 then 44 * s + #view.exits * line else 0)
		+ (if quests > 0 then 44 * s + quests * line else 0)
	Widgets.panel(sheet, x, y, w, h, s)
	x, w = x + pad, w - pad * 2
	Sheet.text(sheet, x, y + 12 * s, w, Sheet.clock(left), {
		size = 30 * s,
		bold = true,
		colour = if left < 300 then Style.bad else Style.text,
	})
	Sheet.text(sheet, x, y + 26 * s, w, "left in the raid", {
		size = 14 * s,
		align = "right",
		colour = Style.dim,
	})
	y += 62 * s
	if #view.exits > 0 then
		y = Widgets.heading(sheet, x, y, w, s, "WAYS OUT")
	end
	for _, exit in view.exits do
		local def = Extracts.get(exit.id)
		if def then
			local where = ""
			if view.me then
				local metres = (exit.position - view.me).Magnitude / METRE
				where = `{HudLayout.heading(view.me, exit.position)}  {math.floor(metres + 0.5)} m`
			end
			local note = if exit.open then asks(def) else "Not running today"
			local colour = if exit.open then Style.text else Style.dim
			Sheet.text(sheet, x, y, 150 * s, def.name, { size = 15 * s, colour = colour })
			Sheet.text(sheet, x + 154 * s, y, 160 * s, note, { size = 13 * s, colour = Style.dim })
			Sheet.text(sheet, x + w - 90 * s, y, 90 * s, where, {
				size = 14 * s,
				colour = if exit.open then Style.count else Style.dim,
				align = "right",
			})
		end
		y += line
	end
	if quests > 0 then
		y = Widgets.heading(sheet, x, y + 12 * s, w, s, "QUESTS")
	end
	for i = 1, quests do
		local row = view.quests[i]
		Sheet.text(sheet, x, y, w - 60 * s, row.text, { size = 14 * s })
		Sheet.text(sheet, x, y, w, row.count, { size = 14 * s, align = "right", colour = Style.count })
		y += line
	end
end

-- The line under the name of the extract, and whether it's good news.
local function says(view: View, def: Extracts.Def): (string, Style.Colour)
	local exit = view.exit :: any
	local status: Extracts.Status = exit.status
	if status == "open" and exit.leaveAt then
		return `Leaving in {string.format("%.1f", math.max(0, exit.leaveAt - view.now))}`, Style.good
	elseif status == "coming" then
		return `Pickup arrives in {Sheet.clock(exit.changesAt - view.now)}`, Style.accent
	elseif status == "closed" then
		return "Not running today. Find another way out", Style.bad
	elseif status == "key" then
		local name = itemName(def.key :: string)
		if view.has then
			return `[F]  Open with the {name}`, Style.text
		end
		return `Locked. Needs the {name}`, Style.bad
	elseif status == "pay" then
		local amount = Sheet.number(def.pay :: number)
		if view.has then
			return `[F]  Pay the guard {amount} Marks`, Style.text
		end
		return `The guard wants {amount} Marks. You don't have that on you`, Style.bad
	elseif status == "squad" then
		return "Only with a squad mate, and everyone still alive has to be here", Style.bad
	elseif status == "call" then
		local name = itemName((def.call :: any).item)
		if view.has then
			return `[F]  Call the pickup with the {name}`, Style.text
		end
		return `Needs a {name} to call the pickup`, Style.bad
	end
	return "", Style.text
end

local function standing(sheet: Sheet.Sheet, view: View, s: number)
	local exit = view.exit :: any
	local def = Extracts.get(exit.id)
	if def == nil then
		return
	end
	local text, colour = says(view, def)
	local w, h = 560 * s, 84 * s
	local x, y = (view.width - w) / 2, 130 * s
	Widgets.panel(sheet, x, y, w, h, s)
	Sheet.text(sheet, x, y + 10 * s, w, string.upper(def.name), {
		size = 14 * s,
		align = "middle",
		colour = Style.accent,
		bold = true,
		spaced = true,
	})
	Widgets.prompt(sheet, view.width / 2, y + 40 * s, s, text, colour, true)
	if exit.status == "open" and exit.leaveAt then
		bar(sheet, x, y + h - math.max(2, 3 * s), w, s, 1 - (exit.leaveAt - view.now) / def.stay)
	end
end

local TITLES: { [string]: string } =
	{ extracted = "YOU GOT OUT", missing = "MISSING IN ACTION", died = "YOU DIED" }

-- The title of the end, the same place for every way it can end.
local function title(
	sheet: Sheet.Sheet,
	view: View,
	s: number,
	outcome: string,
	reason: string,
	shown: number
)
	local y = view.height * 0.27
	Sheet.box(sheet, 0, 0, view.width, view.height, Style.back, 1 - 0.95 * shown)
	Sheet.text(sheet, 0, y, view.width, TITLES[outcome], {
		size = 46 * s,
		align = "middle",
		bold = true,
		spaced = true,
		fade = 1 - shown,
	})
	Sheet.text(sheet, 0, y + 74 * s, view.width, reason, {
		size = 18 * s,
		align = "middle",
		colour = if outcome == "extracted" then Style.accent else Style.dim,
		fade = 1 - shown,
	})
end

local function ended(sheet: Sheet.Sheet, view: View, s: number)
	local result = view.result :: any
	if result.outcome == "died" then
		local death = view.death or { reason = "", shown = 1 }
		title(sheet, view, s, "died", death.reason, death.shown)
		if death.shown < 1 then
			return
		end
	else
		local reason = if result.outcome == "extracted"
			then result.exit or ""
			else "Nobody got out after that"
		title(sheet, view, s, result.outcome, reason, 1)
	end
	local rows: { { string } } = {
		{ "Time", Sheet.clock(math.floor(result.time)) },
		{ "Players killed", tostring(result.players) },
		{ "Enemies killed", tostring(result.enemies) },
	}
	if result.outcome == "extracted" then
		table.insert(rows, { "Found and brought out", `{Sheet.number(result.found)} Marks` })
	end
	if result.standing then
		table.insert(
			rows,
			{ "The drifters", `{Standing.word(result.standing)} ({Standing.show(result.standing)})` }
		)
	else
		table.insert(rows, { "Experience", `+{Sheet.number(view.gained)}` })
	end
	local w, line = 560 * s, 34 * s
	local x, y = (view.width - w) / 2, view.height * 0.27 + 140 * s
	Widgets.panel(sheet, x, y, w, 60 * s + #rows * line, s)
	x, w = x + 24 * s, w - 48 * s
	y = Widgets.heading(sheet, x, y + 12 * s, w, s, "THIS RAID")
	for _, row in rows do
		Sheet.text(sheet, x, y + 4 * s, w, row[1], { size = 16 * s, colour = Style.dim })
		Sheet.text(sheet, x, y + 4 * s, w, row[2], { size = 16 * s, bold = true, align = "right" })
		y += line
	end
	local left = math.max(0, math.ceil(result.backAt - view.now))
	local foot = Widgets.foot(sheet, view.width, view.height, s, {})
	local back = `[F]  Back to the lobby ({left})`
	if result.mates > 0 then
		Widgets.prompt(sheet, view.width / 2, foot - 40 * s, s, "[R]  Watch your squad", nil, true)
	end
	Widgets.prompt(sheet, view.width / 2, foot + 16 * s, s, back, nil, true)
	if result.standing == nil then
		QuestLayout.level(sheet, 40 * s, foot + 9 * s, 300 * s, s, view.xp)
	end
end

-- Only a line at the foot, the rest is what the mate sees.
local function watching(sheet: Sheet.Sheet, view: View, s: number)
	local y = view.height - 90 * s
	Sheet.text(sheet, 0, y - 34 * s, view.width, view.watching :: string, {
		size = 20 * s,
		bold = true,
		align = "middle",
	})
	Widgets.prompt(sheet, view.width * 0.5 - 150 * s, y, s, "[R]  Next squad mate", nil, true)
	Widgets.prompt(sheet, view.width * 0.5 + 150 * s, y, s, "[F]  Back to the lobby", nil, true)
end

function HudLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	-- Small windows keep letters that can be read.
	local s = math.max(0.6, math.min(view.width / 1920, view.height / 1080))
	if view.watching then
		watching(sheet, view, s)
	elseif view.result then
		ended(sheet, view, s)
	elseif view.death then
		title(sheet, view, s, "died", view.death.reason, view.death.shown)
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
