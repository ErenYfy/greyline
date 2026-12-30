--!strict
-- What stands around your soldier while the inventory shows your health instead
-- of your gear: a card on every part of the body, and what helps below. In a raid
-- it is the body as it is now. At home it is what the last raid left.
--
-- A click on a card treats that part with what fits best, and medicine can be
-- dropped on it. Places are pixels in the first column of the inventory.
local Body = require("../Health/Body")
local Injuries = require("../Health/Injuries")
local Look = require("./Look")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Zones = require("../Health/Zones")

type Zone = Zones.Zone

export type Input = {
	w: number, -- of the column
	h: number,
	s: number,
	body: Body.Body?, -- in a raid
	best: string?, -- the name of what a treatment would use, if anything helps
	injuries: { state: Injuries.State, speed: number }?, -- at home
	now: number, -- Unix time
	money: number?,
	over: Zone?, -- medicine is held over it
}

local HealthSheet = {}

HealthSheet.SOLDIER = 800 -- how high the picture of you is, at 1920 x 1080
local FOOT = 122 -- the strip below it

-- The middle of each card. Your soldier faces you, so their left is on the right.
local PLACES: { [Zone]: { x: number, y: number } } = {
	head = { x = 470, y = 186 },
	thorax = { x = 289, y = 318 },
	stomach = { x = 289, y = 446 },
	rightArm = { x = 86, y = 384 },
	leftArm = { x = 492, y = 384 },
	rightLeg = { x = 172, y = 632 },
	leftLeg = { x = 406, y = 632 },
}
local COLUMN = 586 -- how wide the column is for these places
local WIDE, HIGH, LINE = 172, 66, 25

export type Card = { zone: Zone, x: number, y: number, w: number, h: number, lines: { string } }

-- What is wrong with a part, the worst first.
local function troubles(part: Body.Part): { string }
	local lines = {}
	if part.hp <= 0 then
		table.insert(lines, "Destroyed")
	end
	if part.heavy then
		table.insert(lines, "Heavy bleeding")
	end
	if part.light then
		table.insert(lines, "Bleeding")
	end
	if part.broken then
		table.insert(lines, "Broken")
	end
	if part.fresh then
		table.insert(lines, "Fresh wound")
	end
	return lines
end

export type Hurt = { state: Injuries.State, speed: number }

-- The body of somebody at home, from what is saved.
function HealthSheet.home(hurt: Hurt?, now: number): Body.Body
	local body = Body.new()
	if hurt then
		for zone, injury in Injuries.now(hurt.state, now, hurt.speed).parts do
			local part = body.parts[zone]
			part.hp, part.broken = part.max * injury.share, injury.broken == true
		end
	end
	return body
end

function HealthSheet.cards(input: Input): { Card }
	local body = input.body or HealthSheet.home(input.injuries, input.now)
	local s, cards = input.s, {}
	local aside = math.max(0, math.floor((input.w - COLUMN * s) / 2)) -- the column is wider on a wide screen
	for _, zone in Zones.list do
		local at, lines = PLACES[zone], troubles(body.parts[zone])
		table.insert(cards, {
			zone = zone,
			x = aside + math.floor((at.x - WIDE / 2) * s),
			y = math.floor((at.y - HIGH / 2) * s),
			w = math.floor(WIDE * s),
			h = math.floor((HIGH + #lines * LINE) * s),
			lines = lines,
		})
	end
	return cards
end

-- Which part of the body is at a point of the column.
function HealthSheet.at(input: Input, x: number, y: number): Zone?
	for _, card in HealthSheet.cards(input) do
		if x >= card.x and y >= card.y and x < card.x + card.w and y < card.y + card.h then
			return card.zone
		end
	end
	return nil
end

local function minutes(seconds: number): string
	local left = math.ceil(seconds)
	return string.format("%d:%02d", left // 60, left % 60)
end

local function shade(share: number): Style.Colour
	return if share <= 0.3 then Look.bad elseif share < 0.7 then Look.amber else Look.bone
end

local function card(sheet: Sheet.Sheet, input: Input, place: Card, part: Body.Part)
	local s = input.s
	local max = Body.MAX[place.zone]
	local share = part.hp / max
	local hurt = #place.lines > 0 or share < 1
	local over = input.over == place.zone
	table.insert(
		sheet,
		{
			x = place.x,
			y = place.y,
			w = place.w,
			h = place.h,
			fill = Look.back,
			fade = if over then 0 else 0.2,
			line = if over then Look.good elseif #place.lines > 0 then Look.bad else Look.line,
			over = if input.body and hurt then Look.line else nil,
			action = if input.body and hurt then { name = "treatZone", arg = place.zone } else nil,
		} :: Sheet.Element
	)
	local x, w = place.x + math.floor(10 * s), place.w - math.floor(20 * s)
	local y = place.y + math.floor(8 * s)
	Look.words(sheet, x, y, w, s, Zones.name[place.zone], { size = Look.small, colour = Look.dim })
	-- A lost limb that was put together again never gets back to what it was.
	Look.words(sheet, x, y, w, s, `{math.ceil(part.hp)}/{math.floor(part.max)}`, {
		size = Look.small,
		bold = true,
		align = "right",
		colour = if share <= 0.3 then Look.bad else Look.text,
	})
	local thick, bar = math.max(3, math.floor(6 * s)), y + math.floor(34 * s)
	table.insert(sheet, { x = x, y = bar, w = w, h = thick, fill = Look.line, fade = 0.3 } :: Sheet.Element)
	table.insert(
		sheet,
		{ x = x, y = bar, w = w * math.clamp(share, 0, 1), h = thick, fill = shade(share) } :: Sheet.Element
	)
	for i, line in place.lines do
		Look.words(sheet, x, bar + math.floor((12 + (i - 1) * LINE) * s), w, s, line, {
			size = Look.small,
			colour = if line == "Fresh wound" then Look.amber else Look.bad,
			bold = true,
		})
	end
end

local function foot(sheet: Sheet.Sheet, input: Input)
	local s, w = input.s, input.w
	local h = math.floor(FOOT * s)
	-- Right under the soldier, or at the bottom of a low window.
	local y = math.min(input.h - h, math.floor((HealthSheet.SOLDIER + 8) * s))
	Look.surface(sheet, 0, y, w, h)
	local x, inner = math.floor(16 * s), w - math.floor(32 * s)
	local top, button = y + math.floor(10 * s), math.floor(56 * s)
	local text, note, colour: Style.Colour = "", nil :: string?, Look.dim
	local press: Look.Button? = nil
	local body = input.body
	if body then
		text = "You are fine"
		if body.dead then
			text = ""
		elseif Body.bleeding(body) then
			text, colour = "You are bleeding", Look.bad
		elseif body.relief > 0 then
			text, note = "The painkiller works", minutes(body.relief)
		elseif Body.inPain(body) then
			text, colour = "In pain: your aim shakes", Look.bad
		else
			local hp, most = Body.total(body)
			text = if hp < most - 1 then "You are hurt" else text
		end
		press = (
			{
				text = if input.best then "Treat the worst" else "Nothing you carry helps now",
				note = input.best,
				main = true,
				action = if input.best then { name = "treatBest", arg = nil } else nil,
				noteColour = Look.ink,
			}
		) :: Look.Button
	else
		local hurt = input.injuries
		local state = if hurt then Injuries.now(hurt.state, input.now, hurt.speed) else Injuries.new()
		local price = Injuries.price(state)
		if hurt == nil or next(state.parts) == nil then
			text = "You are fit for the next raid"
		else
			text, colour = "You go into the next raid like this", Look.amber
			note = `Heals in {math.ceil(Injuries.left(hurt.state, input.now, hurt.speed) / 60)} min`
			press = (
				{
					text = "Treat everything",
					note = `{Sheet.number(price)} Marks`,
					noteColour = if (input.money or 0) >= price then Look.ink else Look.bad,
					main = true,
					action = if (input.money or 0) >= price then { name = "treat", arg = nil } else nil,
				}
			) :: Look.Button
		end
	end
	Look.words(sheet, x, top, inner, s, text, { size = Look.small, colour = colour })
	if note then
		Look.words(sheet, x, top, inner, s, note, { size = Look.small, align = "right" })
	end
	if press then
		Look.button(sheet, x, y + h - button - math.floor(12 * s), inner, button, s, press)
	end
end

function HealthSheet.build(input: Input): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local body = input.body or HealthSheet.home(input.injuries, input.now)
	for _, place in HealthSheet.cards(input) do
		card(sheet, input, place, body.parts[place.zone])
	end
	foot(sheet, input)
	return sheet
end

return HealthSheet
