--!strict
-- The quiet things at the foot of the screen during a raid. Each one shows only
-- while it matters: your body when something is wrong with it, how you stand
-- when it isn't upright, breath while some is missing, the magazine after a
-- look at it, and what your hands can do or are doing.
local Body = require("../Health/Body")
local Movement = require("../Movement")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Widgets = require("../Menu/Widgets")
local Zones = require("../Health/Zones")

-- `fade` is how far something has faded away, 0 to 1.
export type Status = {
	body: Body.Body?,
	bodyFade: number,
	stance: Movement.Stance,
	pace: number?, -- share of the usual walk the wheel is set to, nil or 1 for all of it
	legs: number, -- breath left, 0 to 100
	arms: number,
	gun: { main: string, note: string }?,
	grenade: { text: string, fade: number }?,
	prompt: string?, -- such as "[F]  Open"
	using: { name: string, share: number }?, -- share done, 0 to 1
}

local StatusLayout = {}

local EDGE = 40 -- free space at the sides, at scale 1
local FOOT = 40

-- The body seen from the front like a mirror would show it: left is left.
-- x, y, width, height in units of one arm's width.
local BLOCKS: { [Zones.Zone]: { number } } = {
	head = { 1.4, 0, 1.2, 1.2 },
	thorax = { 1, 1.3, 2, 1.45 },
	stomach = { 1, 2.8, 2, 0.75 },
	leftArm = { 0, 1.3, 0.92, 2.25 },
	rightArm = { 3.08, 1.3, 0.92, 2.25 },
	leftLeg = { 1, 3.63, 0.96, 2.3 },
	rightLeg = { 2.04, 3.63, 0.96, 2.3 },
}
local UNIT = 18 -- pixels at scale 1
local TALL = 5.93

-- A tiny soldier for each stance but standing, in pixels at scale 1.
local STANCES: { [string]: { { number } } } = {
	crouch = { { 9, 0, 7, 7 }, { 7, 8, 10, 9 }, { 7, 18, 14, 4 }, { 17, 18, 4, 9 }, { 7, 23, 4, 4 } },
	prone = { { 0, 18, 7, 7 }, { 8, 19, 12, 6 }, { 21, 21, 13, 4 } },
}

-- Lighter than in the menus, because the game is behind these letters.
local BLOOD = Style.mix(Style.bad, Style.text, 0.35)

local function colour(share: number): Style.Colour
	if share <= 0 then
		return Style.back
	elseif share > 0.5 then
		return Style.mix(Style.accent, Style.weight, (share - 0.5) * 2)
	end
	return Style.mix(Style.bad, Style.accent, share * 2)
end

local function trouble(part: Body.Part): (string?, Style.Colour)
	local words, tone = {}, Style.text
	if part.heavy then
		table.insert(words, "heavy bleeding")
		tone = BLOOD
	elseif part.light then
		table.insert(words, "bleeding")
		tone = Style.accentHigh
	end
	if part.fresh and not part.heavy then
		table.insert(words, "fresh wound")
	end
	if part.hp <= 0 then
		table.insert(words, "destroyed")
	elseif part.broken then
		table.insert(words, "broken")
	end
	return if #words > 0 then table.concat(words, ", ") else nil, tone
end

local function needs(body: Body.Body): string
	local words = {}
	if body.water <= 25 then
		table.insert(words, if body.water <= 0 then "Dehydrated" else "Thirsty")
	end
	if body.energy <= 25 then
		table.insert(words, if body.energy <= 0 then "Starving" else "Hungry")
	end
	if body.relief > 0 then
		table.insert(words, "Painkiller")
	elseif Body.inPain(body) then
		table.insert(words, "Pain")
	end
	return table.concat(words, "  ·  ")
end

-- Whether there is anything to see on the body.
function StatusLayout.hurt(body: Body.Body): boolean
	for _, part in body.parts do
		if part.hp < part.max or part.light or part.heavy or part.broken or part.fresh then
			return true
		end
	end
	return needs(body) ~= ""
end

local function figure(sheet: Sheet.Sheet, body: Body.Body, fade: number, x: number, foot: number, s: number)
	local unit = UNIT * s
	local top = foot - TALL * unit
	for _, zone in Zones.list do
		local at, part = BLOCKS[zone], body.parts[zone]
		table.insert(
			sheet,
			{
				x = x + at[1] * unit,
				y = top + at[2] * unit,
				w = at[3] * unit - 1,
				h = at[4] * unit - 1,
				fill = colour(part.hp / Body.MAX[zone]),
				fade = 0.15 + 0.85 * fade,
				line = if part.hp <= 0 and fade < 0.5 then Style.bad else nil,
			} :: Sheet.Element
		)
	end
	-- Wounds from the bottom up, so the last line is always in the same place.
	local left, w = x + 5 * unit, 320 * s
	local y = foot - 22 * s
	local function line(name: string, text: string, tone: Style.Colour)
		local size = 14 * s
		local length = if name ~= "" then 12 + #text else #text
		Widgets.shade(sheet, left, y, s, string.rep("x", length), size, 0, fade)
		if name ~= "" then
			Sheet.text(sheet, left, y, 84 * s, name, { size = size, colour = Style.weight, fade = fade })
		end
		local over = if name ~= "" then 84 * s else 0
		Sheet.text(sheet, left + over, y, w - over, text, { size = size, colour = tone, fade = fade })
		y -= 24 * s
	end
	local wants = needs(body)
	if wants ~= "" then
		line("", wants, Style.text)
	end
	for i = #Zones.list, 1, -1 do
		local text, tone = trouble(body.parts[Zones.list[i]])
		if text then
			line(Zones.name[Zones.list[i]], text, tone)
		end
	end
end

-- Two thin lines, legs above arms, and the stance next to them.
local function breath(sheet: Sheet.Sheet, status: Status, x: number, foot: number, s: number): boolean
	local blocks = STANCES[status.stance]
	for _, at in blocks or {} do
		local bx, by = x + at[1] * s, foot - (27 - at[2]) * s
		Sheet.box(sheet, bx, by, at[3] * s, at[4] * s, Style.text, 0.2)
	end
	-- How fast they walk, while that is less than usual: a column that fills up.
	local pace = if status.stance == "prone" then 1 else status.pace or 1
	if pace < 1 then
		local lineX, tall, thick = x + 2.4 * UNIT * s, 27 * s, math.max(2, 3 * s)
		Sheet.box(sheet, lineX, foot - tall, thick, tall, Style.back, 0.4)
		Sheet.box(sheet, lineX, foot - tall * pace, thick, tall * pace, Style.text, 0.2)
	end
	local short = status.legs < 99 or status.arms < 99
	if short then
		local lineX, w, thick = x + 4.5 * UNIT * s, 170 * s, math.max(2, 3 * s)
		for i, left in { status.legs, status.arms } do
			if left < 99 then
				local y = foot - (if i == 1 then 16 else 6) * s
				Sheet.box(sheet, lineX, y, w, thick, Style.back, 0.4)
				local tone = if left < 25 then Style.bad else Style.weight
				Sheet.box(sheet, lineX, y, w * left / 100, thick, tone, 0.1)
			end
		end
	end
	return blocks ~= nil or short or pace < 1
end

local function hands(sheet: Sheet.Sheet, status: Status, right: number, foot: number, s: number)
	local w = 420 * s
	local x = right - w
	local gun = status.gun
	if gun then
		if gun.main ~= "" then
			local words = { size = 24 * s, bold = true, align = "right" } :: any
			Widgets.shade(sheet, right, foot - 58 * s, s, gun.main, 24 * s, 1)
			Sheet.text(sheet, x, foot - 58 * s, w, gun.main, words)
		end
		local words = { size = 14 * s, colour = Style.weight, align = "right" } :: any
		Widgets.shade(sheet, right, foot - 22 * s, s, gun.note, 14 * s, 1)
		Sheet.text(sheet, x, foot - 22 * s, w, gun.note, words)
	end
	local grenade = status.grenade
	if grenade and grenade.fade < 1 then
		local words = { size = 16 * s, align = "right", fade = grenade.fade } :: any
		Widgets.shade(sheet, right, foot - 92 * s, s, grenade.text, 16 * s, 1, grenade.fade)
		Sheet.text(sheet, x, foot - 92 * s, w, grenade.text, words)
	end
end

function StatusLayout.draw(sheet: Sheet.Sheet, width: number, height: number, s: number, status: Status)
	local foot = height - FOOT * s
	local x = EDGE * s
	local low = breath(sheet, status, x, foot, s)
	local body = status.body
	if body and status.bodyFade < 1 then
		figure(sheet, body, status.bodyFade, x, if low then foot - 44 * s else foot, s)
	end
	hands(sheet, status, width - x, foot, s)
	local using = status.using
	if using then
		local w, y = 260 * s, height * 0.78
		local thick = math.max(2, 3 * s)
		Widgets.shade(sheet, width / 2, y - 30 * s, s, using.name, 16 * s, 0.5)
		Sheet.text(sheet, 0, y - 30 * s, width, using.name, { size = 16 * s, align = "middle" })
		Sheet.box(sheet, (width - w) / 2, y, w, thick, Style.back, 0.4)
		Sheet.box(sheet, (width - w) / 2, y, w * math.clamp(using.share, 0, 1), thick, Style.accent)
	end
	if status.prompt then
		Widgets.prompt(sheet, width / 2, height * 0.6, s, status.prompt)
	end
end

return StatusLayout
