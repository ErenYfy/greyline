--!strict
-- Everything the raid shows on screen: waiting for the others, the clock and
-- the ways out, what the extract you stand in says, and how it ended.
local Extracts = require("./Extracts")
local Items = require("../Items")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")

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
	}?,
}

local HudLayout = {}

local BLACK = { 0, 0, 0 }
-- Lighter than in the menus, because the game shows through behind it.
local GOOD, BAD = { 132, 190, 126 }, { 222, 104, 90 }
local FADE = 0.2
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
	elseif def.call then
		return `{itemName(def.call.item)} needed`
	end
	return ""
end

local function waiting(sheet: Sheet.Sheet, view: View)
	local middle = view.height / 2
	Sheet.box(sheet, 0, 0, view.width, view.height, BLACK)
	Sheet.text(sheet, 0, middle - 40, view.width, "HALVARD", { size = 34, align = "middle", bold = true })
	local text = if view.here >= view.expected
		then "Going in"
		else `Waiting for the others  ·  {view.here} of {view.expected}`
	Sheet.text(sheet, 0, middle + 10, view.width, text, { size = 16, colour = Style.dim, align = "middle" })
end

local function clock(sheet: Sheet.Sheet, view: View)
	local left = (view.endsAt or view.now) - view.now
	local w = 330
	local x, y = view.width - w - 28, 28
	local rows = #view.exits
	Sheet.box(sheet, x - 14, y - 10, w + 28, 52 + rows * 24, Style.back, FADE)
	Sheet.text(
		sheet,
		x,
		y,
		w,
		Sheet.clock(left),
		{ size = 26, bold = true, colour = if left < 300 then BAD else Style.text }
	)
	Sheet.text(
		sheet,
		x,
		y + 6,
		w,
		if rows > 0 then "Ways out" else "",
		{ size = 14, align = "right", colour = Style.dim }
	)
	y += 42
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
			Sheet.text(sheet, x, y, 130, def.name, { size = 14, colour = colour })
			Sheet.text(sheet, x + 124, y, 140, note, { size = 12, colour = Style.dim })
			Sheet.text(sheet, x + w - 80, y, 80, where, { size = 13, colour = colour, align = "right" })
		end
		y += 24
	end
end

-- The line under the name of the extract, and whether it's good news.
local function says(view: View, def: Extracts.Def): (string, Style.Colour)
	local exit = view.exit :: any
	local status: Extracts.Status = exit.status
	if status == "open" and exit.leaveAt then
		return `Leaving in {string.format("%.1f", math.max(0, exit.leaveAt - view.now))}`, GOOD
	elseif status == "coming" then
		return `Pickup arrives in {Sheet.clock(exit.changesAt - view.now)}`, Style.accent
	elseif status == "closed" then
		return "Not running today. Find another way out", BAD
	elseif status == "key" then
		local name = itemName(def.key :: string)
		if view.has then
			return `[F]  Open with the {name}`, Style.text
		end
		return `Locked. Needs the {name}`, BAD
	elseif status == "pay" then
		local amount = Sheet.number(def.pay :: number)
		if view.has then
			return `[F]  Pay the guard {amount} Marks`, Style.text
		end
		return `The guard wants {amount} Marks. You don't have that on you`, BAD
	elseif status == "call" then
		local name = itemName((def.call :: any).item)
		if view.has then
			return `[F]  Call the pickup with the {name}`, Style.text
		end
		return `Needs a {name} to call the pickup`, BAD
	end
	return "", Style.text
end

local function standing(sheet: Sheet.Sheet, view: View)
	local exit = view.exit :: any
	local def = Extracts.get(exit.id)
	if def == nil then
		return
	end
	local text, colour = says(view, def)
	local w = 460
	local x, y = (view.width - w) / 2, math.floor(view.height * 0.16)
	Sheet.box(sheet, x, y, w, 62, Style.back, FADE)
	Sheet.text(
		sheet,
		x,
		y + 8,
		w,
		string.upper(def.name),
		{ size = 13, align = "middle", colour = Style.dim, bold = true }
	)
	Sheet.text(sheet, x, y + 28, w, text, { size = 18, align = "middle", colour = colour })
	if exit.status == "open" and exit.leaveAt then
		local share = 1 - math.clamp((exit.leaveAt - view.now) / def.stay, 0, 1)
		Sheet.box(sheet, x, y + 59, w * share, 3, GOOD)
	end
end

local function ended(sheet: Sheet.Sheet, view: View)
	local result = view.result :: any
	local died = result.outcome == "died"
	local middle = math.floor(view.height / 2)
	-- The death screen already says how it happened; this goes below it.
	if not died then
		Sheet.box(sheet, 0, 0, view.width, view.height, BLACK, 0.06)
		local title = if result.outcome == "extracted" then "YOU GOT OUT" else "MISSING IN ACTION"
		local reason = if result.outcome == "extracted"
			then result.exit or ""
			else "Nobody got out after that"
		Sheet.text(sheet, 0, middle - 62, view.width, title, { size = 34, align = "middle", bold = true })
		Sheet.text(
			sheet,
			0,
			middle - 12,
			view.width,
			reason,
			{ size = 16, align = "middle", colour = Style.dim }
		)
	end
	local rows: { { string } } = {
		{ "Time in the raid", Sheet.clock(math.floor(result.time)) },
		{ "Players killed", tostring(result.players) },
		{ "Enemies killed", tostring(result.enemies) },
	}
	if result.outcome == "extracted" then
		table.insert(rows, { "Found and brought out", `{Sheet.number(result.found)} Marks` })
	end
	local w = 340
	local x, y = (view.width - w) / 2, middle + (if died then 70 else 34)
	for _, row in rows do
		Sheet.text(sheet, x, y, w, row[1], { size = 15, colour = Style.dim })
		Sheet.text(sheet, x, y, w, row[2], { size = 15, align = "right" })
		y += 26
	end
	Sheet.text(
		sheet,
		0,
		y + 24,
		view.width,
		`[F]  Back to the lobby  ·  {math.max(0, math.ceil(result.backAt - view.now))}`,
		{ size = 14, align = "middle", colour = Style.accent }
	)
end

function HudLayout.solve(view: View): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	if view.result then
		ended(sheet, view)
	elseif view.phase == "waiting" then
		waiting(sheet, view)
	elseif view.phase == "running" then
		if view.showing then
			clock(sheet, view)
		end
		if view.exit then
			standing(sheet, view)
		end
	end
	return sheet
end

return HudLayout
