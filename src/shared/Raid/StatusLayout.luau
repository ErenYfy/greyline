--!strict
-- The quiet things on the screen during a raid. Each one shows only while it
-- matters. All about yourself stands bottom left, away from the gun: how you
-- stand when it isn't upright, breath while some is missing, your body when
-- something is wrong with it, and the magazine after a look at it. What your
-- hands can do stands under the middle, what they are doing at the foot: the
-- hands and the thing in them fill the middle.
local Body = require("../Health/Body")
local Look = require("../Menu/Look")
local Movement = require("../Movement")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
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
	grenade: { text: string, fade: number }?, -- or any other short word about what was pressed
	hint: string?, -- a key that helps now, in the first raids (Raid/Reminders)
	prompt: string?, -- such as "[F]  Open", with the player's own key
	using: { name: string, share: number }?, -- share done, 0 to 1
}

local StatusLayout = {}

StatusLayout.EDGE = 48 -- free space around, at scale 1
StatusLayout.MIDDLE = 0.56 -- share of the height where prompts stand
local WOUNDS = 3 -- lines at most, the worst ones

-- The body seen from the front like a mirror would show it: left is left.
-- x, y, width, height in units of one arm's width.
StatusLayout.BLOCKS = {
	head = { 1.4, 0, 1.2, 1.2 },
	thorax = { 1, 1.3, 2, 1.45 },
	stomach = { 1, 2.8, 2, 0.75 },
	leftArm = { 0, 1.3, 0.92, 2.25 },
	rightArm = { 3.08, 1.3, 0.92, 2.25 },
	leftLeg = { 1, 3.63, 0.96, 2.3 },
	rightLeg = { 2.04, 3.63, 0.96, 2.3 },
} :: { [Zones.Zone]: { number } }
local UNIT = 15 -- pixels at scale 1
local TALL = 5.93

-- A small soldier from the side for each stance, rifle ahead: middle
-- x and y, width, height and degrees turned, in pixels at scale 1. The heads are round.
local SMALL = 46 -- how high
local STANCES: { [string]: { { number } } } = {
	crouch = {
		{ 25, 5, 10, 10, 0, 5 }, -- head
		{ 21, 19, 11, 19, 14, 3 }, -- chest
		{ 27, 30, 17, 7, 4, 3 }, -- thigh ahead
		{ 33, 38, 7, 16, 4, 2 },
		{ 15, 35, 7, 15, 18, 3 }, -- the knee on the ground
		{ 9, 43, 16, 6, 0, 2 },
		{ 30, 17, 15, 5, 14, 2 }, -- arm
		{ 40, 15, 30, 4, -4, 1 }, -- rifle
	},
	stand = { -- only while they walk slowly
		{ 20, 5, 10, 10, 0, 5 },
		{ 19, 18, 11, 16, 4, 3 },
		{ 23, 35, 6, 21, -14, 2 },
		{ 15, 35, 6, 21, 14, 2 },
		{ 27, 19, 13, 5, 24, 2 },
		{ 36, 22, 27, 4, 16, 1 },
	},
	prone = {
		{ 41, 33, 10, 10, 0, 5 },
		{ 25, 39, 24, 9, -8, 3 },
		{ 7, 43, 20, 6, 0, 2 },
		{ 40, 43, 6, 6, 0, 2 }, -- elbow
		{ 54, 38, 28, 4, -3, 1 },
	},
}

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function colour(share: number): Style.Colour
	if share <= 0 then
		return Look.back
	elseif share > 0.5 then
		return Style.mix(Look.amber, Look.weight, (share - 0.5) * 2)
	end
	return Style.mix(Look.bad, Look.amber, share * 2)
end

-- What is wrong with a part, and how much that matters now. Nothing is 0.
local function trouble(part: Body.Part): (string, number)
	local words, worst = {}, 0
	local function add(text: string, weight: number)
		table.insert(words, text)
		worst = math.max(worst, weight)
	end
	if part.heavy then
		add("heavy bleeding", 5)
	elseif part.light then
		add("bleeding", 3)
	end
	if part.hp <= 0 then
		add("destroyed", 4)
	elseif part.broken then
		add("broken", 2)
	end
	if part.fresh and #words == 0 then
		add("fresh wound", 1)
	end
	return table.concat(words, ", "), worst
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
	return table.concat(words, ", ")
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

type Wound = { name: string, text: string, worst: number }

-- The body standing on `foot`, with its worst wounds beside it. Returns its top.
local function figure(
	sheet: Sheet.Sheet,
	body: Body.Body,
	fade: number,
	x: number,
	foot: number,
	s: number
): number
	local lines: { Wound } = {}
	for _, zone in Zones.list do
		local text, worst = trouble(body.parts[zone])
		if worst > 0 then
			table.insert(lines, { name = Zones.name[zone], text = text, worst = worst })
		end
	end
	table.sort(lines, function(a: Wound, b: Wound): boolean
		return if a.worst == b.worst then a.name < b.name else a.worst > b.worst
	end)
	while #lines > WOUNDS do
		table.remove(lines)
	end
	local wants = needs(body)
	if wants ~= "" then
		table.insert(lines, { name = "", text = wants, worst = 0 })
	end

	local unit, row = UNIT * s, px(32, s)
	local top = foot - math.max(TALL * unit, #lines * row)
	if #lines > 0 then
		Look.shade(sheet, 0, top - px(20, s), px(620, s), foot - top + px(40, s), "right", fade)
	end
	for _, zone in Zones.list do
		local at, part = StatusLayout.BLOCKS[zone], body.parts[zone]
		table.insert(
			sheet,
			{
				x = x + at[1] * unit,
				y = foot - TALL * unit + at[2] * unit,
				w = at[3] * unit - 1,
				h = at[4] * unit - 1,
				fill = colour(part.hp / Body.MAX[zone]),
				fade = 0.1 + 0.9 * fade,
				line = if part.hp <= 0 and fade < 0.5 then Look.bad else nil,
			} :: Sheet.Element
		)
	end
	local left = x + 4 * unit + px(22, s)
	for i, line in lines do
		local y = foot - (#lines - i + 1) * row
		local over = 0
		if line.name ~= "" then
			over = px(110, s)
			Look.words(sheet, left, y, over, s, line.name, { fade = fade })
		end
		Look.words(sheet, left + over, y, px(330, s), s, line.text, {
			fade = fade,
			bold = line.worst == 5,
			colour = if line.worst >= 4 then Look.bad elseif line.worst > 0 then Look.amber else Look.text,
		})
	end
	return top
end

-- Two thin lines, legs above arms, and the stance next to them. Returns their
-- top, or `foot` when there are none.
local function breath(sheet: Sheet.Sheet, status: Status, x: number, foot: number, s: number): number
	local pace = if status.stance == "prone" then 1 else status.pace or 1
	local blocks = if status.stance ~= "stand" or pace < 1 then STANCES[status.stance] else nil
	if blocks then
		Look.shade(sheet, 0, foot - px(SMALL, s), px(170, s), px(SMALL, s), "right")
	end
	for _, at in blocks or {} do
		local w, h = at[3] * s, at[4] * s
		table.insert(
			sheet,
			{
				x = x + at[1] * s - w / 2,
				y = foot - (SMALL - at[2]) * s - h / 2,
				w = w,
				h = h,
				fill = Look.text,
				turn = if at[5] ~= 0 then at[5] else nil,
				round = at[6] * s,
			} :: Sheet.Element
		)
	end
	-- How fast they walk, while that is less than usual: a column that fills up.
	if pace < 1 then
		local lineX, tall, thick = x + 4.6 * UNIT * s, SMALL * s, math.max(2, 3 * s)
		Sheet.box(sheet, lineX, foot - tall, thick, tall, Look.back, 0.4)
		Sheet.box(sheet, lineX, foot - tall * pace, thick, tall * pace, Look.text, 0.2)
	end
	local short = status.legs < 99 or status.arms < 99
	if short then
		local lineX, w, thick = x + 5 * UNIT * s + px(14, s), px(200, s), math.max(2, px(4, s))
		for i, left in { status.legs, status.arms } do
			if left < 99 then
				local y = foot - px(if i == 1 then 17 else 6, s)
				Sheet.box(sheet, lineX, y, w, thick, Look.back, 0.4)
				Sheet.box(sheet, lineX, y, w * left / 100, thick, if left < 25 then Look.bad else Look.text)
			end
		end
	end
	return if blocks then foot - px(SMALL, s) elseif short then foot - px(27, s) else foot
end

-- A short line about the gun or a grenade, standing on `foot`. Returns its top.
local function held(
	sheet: Sheet.Sheet,
	main: string,
	note: string,
	fade: number,
	x: number,
	foot: number,
	s: number
): number
	local mainH = if main ~= "" then px(46, s) else 0
	local noteH = if note ~= "" then px(30, s) else 0
	local top = foot - mainH - noteH
	Look.shade(sheet, 0, top - px(10, s), px(520, s), mainH + noteH + px(20, s), "right", fade)
	if main ~= "" then
		Look.words(sheet, x, top, px(600, s), s, main, { size = 38, bold = true, fade = fade })
	end
	if note ~= "" then
		Look.words(sheet, x, top + mainH, px(600, s), s, note, { fade = fade })
	end
	return top
end

function StatusLayout.draw(sheet: Sheet.Sheet, width: number, height: number, s: number, status: Status)
	local x, gap = px(StatusLayout.EDGE, s), px(24, s)
	local bottom = height - x
	local foot = breath(sheet, status, x, bottom, s)
	foot = if foot < bottom then foot - gap else foot
	local body = status.body
	if body and status.bodyFade < 1 then
		foot = figure(sheet, body, status.bodyFade, x, foot, s) - gap
	end
	local gun = status.gun
	if gun then
		foot = held(sheet, gun.main, gun.note, 0, x, foot, s) - gap
	end
	if status.hint then
		local w = Look.promptWidth(status.hint, s)
		foot -= px(Look.PROMPT, s)
		Look.shade(sheet, 0, foot - px(14, s), px(520, s), px(Look.PROMPT + 28, s), "right")
		Look.prompt(sheet, x + w / 2, foot, s, status.hint, nil, true)
		foot -= gap
	end
	local grenade = status.grenade
	if grenade and grenade.fade < 1 then
		held(sheet, "", grenade.text, grenade.fade, x, foot, s)
	end
	local using = status.using
	if using then
		local w, thick = px(300, s), math.max(3, px(5, s))
		local left, under = math.floor((width - w) / 2), bottom - thick
		Look.prompt(sheet, width / 2, under - px(Look.PROMPT + 6, s), s, using.name, Look.text)
		Sheet.box(sheet, left, under, w, thick, Look.back, 0.4)
		Sheet.box(sheet, left, under, w * math.clamp(using.share, 0, 1), thick, Look.bone)
	elseif status.prompt then
		Look.prompt(sheet, width / 2, math.floor(height * StatusLayout.MIDDLE), s, status.prompt)
	end
end

return StatusLayout
