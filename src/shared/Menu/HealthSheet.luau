--!strict
-- The inventory while it shows your health instead of your gear. Your soldier
-- stands in the middle with nothing on them: each part of the body has a card
-- beside it, with a line to where it is. Left of that is what is wrong with you
-- and what works on you now, right of it what heals. In a raid it is the body as
-- it is now. At home it is what the last raid left.
--
-- A click on a card treats that part with what fits best, and medicine can be
-- dropped on it. Places are pixels in the first column of the inventory, which
-- is everything but the list of what heals.
local Body = require("../Health/Body")
local Injuries = require("../Health/Injuries")
local Items = require("../Items")
local Look = require("./Look")
local Page = require("./Page")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Treat = require("../Health/Treat")
local Types = require("../Items/Types")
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

export type Card = {
	zone: Zone,
	x: number,
	y: number,
	w: number,
	h: number,
	chips: { { string } },
	price: number?, -- at home: Marks to have it treated at once
}

-- One kind of thing that heals, in the list beside the body.
export type Remedy = {
	item: Types.Item,
	count: number, -- how many there are like it
	own: boolean, -- on you, not in the stash
	x: number,
	y: number,
	w: number,
	h: number,
	note: string, -- uses left
}

local HealthSheet = {}

HealthSheet.LEAST = 1650 -- how wide the page has to be at least, at 1080 high
-- Head and feet of your soldier, as shares of the box they are seen in.
HealthSheet.TOP, HealthSheet.BOTTOM = 0.1, 0.98

local ACROSS = 0.76 -- your soldier's width with a gun in their hands, by their height
local OVER, UNDER = 112, 92 -- free above and below them, for your health and your numbers
local GAP = 28
local LINE = 38 -- between a card and the soldier, at least
local HIGH, ROW, APART = 74, 34, 12 -- a card, more for each row of signs on it, and free between two
local PAY = 48 -- more for its button at home

-- Where each part is on the soldier, from their middle and the top of their head
-- in shares of their height, and how high its card would like to be. They face
-- you, so their left is on the right.
local PLACES: { [Zone]: { side: "left" | "right", x: number, y: number, card: number, big: number } } = {
	head = { side = "right", x = 0.105, y = 0.06, card = 0.1, big = 0.3 },
	thorax = { side = "left", x = -0.05, y = 0.29, card = 0.14, big = 0.34 },
	stomach = { side = "right", x = 0.04, y = 0.585, card = 0.62, big = 0.3 },
	rightArm = { side = "left", x = -0.29, y = 0.37, card = 0.42, big = 0.3 },
	leftArm = { side = "right", x = 0.27, y = 0.36, card = 0.36, big = 0.3 },
	rightLeg = { side = "left", x = -0.13, y = 0.8, card = 0.8, big = 0.34 },
	leftLeg = { side = "right", x = 0.13, y = 0.8, card = 0.88, big = 0.34 },
}
local ORDER: { { Zone } } = {
	{ "thorax", "rightArm", "rightLeg" },
	{ "head", "leftArm", "stomach", "leftLeg" },
}

local function px(value: number, s: number): number
	return math.floor(value * s + 0.5)
end

local function add(sheet: Sheet.Sheet, element: any)
	table.insert(sheet, element :: Sheet.Element)
end

export type Places = {
	list: number, -- how wide what is wrong with you is, from the left edge
	x: number, -- where the body with its cards begins
	w: number,
	card: number, -- how wide one is
	middle: number, -- of your soldier
	top: number,
	bottom: number,
}

function HealthSheet.places(w: number, h: number, s: number): Places
	local list = math.floor(math.clamp(w * 0.255, 290 * s, 390 * s))
	local x = list + px(GAP, s)
	local room = w - x
	local card = math.floor(math.clamp(room * 0.225, 184 * s, 250 * s))
	local free = h - (OVER + UNDER) * s
	local tall = math.floor(math.min(free, (room - 2 * (card + LINE * s)) / ACROSS))
	local top = math.floor(OVER * s + (free - tall) / 2)
	return {
		list = list,
		x = x,
		w = room,
		card = card,
		middle = x + room // 2,
		top = top,
		bottom = top + tall,
	}
end

-- What is wrong with a part, the worst first.
local function troubles(part: Body.Part): { string }
	local words = {}
	if part.hp <= 0 then
		table.insert(words, "Destroyed")
	end
	if part.heavy then
		table.insert(words, "Heavy bleeding")
	end
	if part.light then
		table.insert(words, "Bleeding")
	end
	if part.broken then
		table.insert(words, "Broken")
	end
	if part.fresh then
		table.insert(words, "Fresh wound")
	end
	return words
end

local function sign(word: string, s: number): number
	return Look.width(word, Look.small, s) + px(14, s)
end

-- The signs of a part in as many rows as they need.
local function rows(words: { string }, w: number, s: number): { { string } }
	local list: { { string } } = {}
	local used = math.huge
	for _, word in words do
		local wide = sign(word, s) + px(6, s)
		if used + wide > w + px(6, s) then
			table.insert(list, {} :: { string })
			used = 0
		end
		table.insert(list[#list], word)
		used += wide
	end
	return list
end

export type Hurt = { state: Injuries.State, speed: number }

-- The body of somebody at home, from what is saved.
function HealthSheet.home(hurt: Hurt?, now: number): Body.Body
	local body = Body.new()
	if hurt then
		local state = Injuries.now(hurt.state, now, hurt.speed)
		body.energy, body.water = state.energy or 100, state.water or 100
		for zone, injury in state.parts do
			local part = body.parts[zone]
			part.hp, part.broken = part.max * injury.share, injury.broken == true
		end
	end
	return body
end

function HealthSheet.cards(input: Input): { Card }
	local body = input.body or HealthSheet.home(input.injuries, input.now)
	local s, all = input.s, {}
	local at = HealthSheet.places(input.w, input.h, s)
	local gap = px(APART, s)
	local hurt = if input.body then nil else input.injuries
	local home = if hurt then Injuries.now(hurt.state, input.now, hurt.speed) else nil
	for side, zones in ORDER do
		local cards: { Card } = {}
		local y = px(OVER, s)
		for _, zone in zones do
			local chips = rows(troubles(body.parts[zone]), at.card - px(20, s), s)
			local price = if home and home.parts[zone] then Injuries.price(home, zone) else nil
			local h = px(HIGH + #chips * ROW + (if price then PAY else 0), s)
			local wish = math.floor(at.top + PLACES[zone].card * (at.bottom - at.top) - h / 2)
			y = math.max(y, wish)
			table.insert(cards, {
				zone = zone,
				x = if side == 1 then at.x else at.x + at.w - at.card,
				y = y,
				w = at.card,
				h = h,
				chips = chips,
				price = price,
			})
			y += h + gap
		end
		-- What went too far down moves up again.
		local lowest = input.h - px(UNDER, s)
		for i = #cards, 1, -1 do
			cards[i].y = math.min(cards[i].y, lowest - cards[i].h)
			lowest = cards[i].y - gap
		end
		table.move(cards, 1, #cards, #all + 1, all)
	end
	return all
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

-- Red for what is bad, amber for what is not good.
local function worst(place: Card, part: Body.Part): Style.Colour?
	local share = part.hp / Body.MAX[place.zone]
	if part.hp <= 0 or share <= 0.3 or part.heavy or part.light or part.broken then
		return Look.bad
	end
	return if share < 0.7 or part.fresh then Look.amber else nil
end

local function shade(share: number): Style.Colour
	return if share <= 0.3 then Look.bad elseif share < 0.7 then Look.amber else Look.bone
end

local function bar(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	share: number,
	fill: Style.Colour
)
	Sheet.box(sheet, x, y, w, h, Look.line, 0.3)
	Sheet.box(sheet, x, y, w * math.clamp(share, 0, 1), h, fill)
end

local function stroke(
	sheet: Sheet.Sheet,
	x: number,
	y: number,
	toX: number,
	toY: number,
	thick: number,
	fill: Style.Colour,
	fade: number
)
	local dx, dy = toX - x, toY - y
	local long = math.sqrt(dx * dx + dy * dy)
	add(sheet, {
		x = math.floor((x + toX - long) / 2),
		y = math.floor((y + toY - thick) / 2),
		w = math.ceil(long),
		h = thick,
		fill = fill,
		fade = fade,
		turn = math.deg(math.atan2(dy, dx)),
	})
end

-- From a card to its part of the body, which is red where it is hurt.
local function mark(sheet: Sheet.Sheet, at: Places, place: Card, part: Body.Part, s: number)
	local spot, tall = PLACES[place.zone], at.bottom - at.top
	local x, y = at.middle + spot.x * tall, at.top + spot.y * tall
	local wrong = worst(place, part)
	local colour = wrong or Look.dim
	if wrong then
		local big = spot.big * tall
		add(sheet, {
			x = math.floor(x - big / 2),
			y = math.floor(y - big / 2),
			w = math.floor(big),
			h = math.floor(big),
			soft = true,
			fill = colour,
			fade = if part.hp <= 0 then 0.25 elseif wrong == Look.bad then 0.45 else 0.68,
		})
	end
	local left = spot.side == "left"
	local fade = if wrong then 0 else 0.35
	local thick, from = math.max(1, px(2, s)), if left then place.x + place.w else place.x
	local step = if left then px(14, s) else -px(14, s)
	local high = place.y + px(HIGH / 2, s)
	Sheet.box(sheet, math.min(from, from + step), high, math.abs(step), thick, colour, fade)
	stroke(sheet, from + step, high + thick / 2, x, y, thick, colour, fade)
	local dot = math.max(5, px(10, s))
	add(sheet, {
		x = math.floor(x - dot / 2),
		y = math.floor(y - dot / 2),
		w = dot,
		h = dot,
		round = dot // 2,
		fill = colour,
		line = Look.back,
	})
end

local function card(sheet: Sheet.Sheet, input: Input, place: Card, part: Body.Part)
	local s = input.s
	local share = part.hp / Body.MAX[place.zone]
	local wrong = worst(place, part)
	local over = input.over == place.zone
	local can = input.body ~= nil and (wrong ~= nil or part.hp < part.max)
	add(sheet, {
		x = place.x,
		y = place.y,
		w = place.w,
		h = place.h,
		fill = if over then Look.line else Look.back,
		fade = if over then 0 else 0.12,
		line = if over then Look.good elseif wrong == Look.bad then Look.bad else Look.line,
		over = if can then Look.cell else nil,
		action = if can then { name = "treatZone", arg = place.zone } else nil,
	})
	local x, w = place.x + px(10, s), place.w - px(20, s)
	local y = place.y + px(10, s)
	Look.words(sheet, x, y + px(3, s), w, s, Zones.name[place.zone], { size = Look.small })
	-- A lost limb that was put together again never gets back to what it was.
	Look.words(sheet, x, y, w, s, `{math.ceil(part.hp)}/{math.floor(part.max)}`, {
		bold = true,
		align = "right",
		colour = if share <= 0.3 then Look.bad elseif share < 0.7 then Look.amber else Look.text,
	})
	bar(sheet, x, y + px(40, s), w, math.max(3, px(7, s)), share, shade(share))
	for i, words in place.chips do
		local left, top = x, place.y + px(HIGH - 4 + (i - 1) * ROW, s)
		for _, word in words do
			local colour = if word == "Fresh wound" then Look.amber else Look.bad
			local wide = sign(word, s)
			add(sheet, {
				x = left,
				y = top,
				w = wide,
				h = px(28, s),
				fill = Style.mix(Look.back, colour, 0.28),
				text = word,
				look = true,
				size = Look.small * s,
				colour = if colour == Look.bad then { 246, 190, 180 } else { 240, 208, 156 },
				bold = true,
				align = "middle",
			})
			left += wide + px(6, s)
		end
	end
	local price = place.price
	if price then
		local enough = (input.money or 0) >= price
		local h = px(40, s)
		Look.button(sheet, x, place.y + place.h - h - px(10, s), w, h, s, {
			text = "Treat",
			size = Look.small,
			note = Sheet.number(price),
			noteSize = Look.small,
			noteColour = if enough then Look.text else Look.bad,
			action = if enough then { name = "treat", arg = place.zone } else nil,
		})
	end
end

-- How much of you is left, over your soldier.
local function whole(sheet: Sheet.Sheet, at: Places, body: Body.Body, s: number)
	local _, most = Body.total(body)
	local hp = 0 -- as the boxes round it, or they add up to something else
	for _, part in body.parts do
		hp += math.ceil(part.hp)
	end
	local share = hp / most
	Look.words(sheet, at.x, px(12, s), at.w / 2, s, "Health", { size = 34, bold = true })
	local of = ` / {most}`
	local ofW = #of * 0.37 * 34 * s -- numbers are narrower than most letters
	Look.words(sheet, at.x, px(12, s), at.w, s, of, { size = 34, align = "right", colour = Look.dim })
	Look.words(sheet, at.x, 0, at.w - ofW, s, tostring(hp), {
		size = 52,
		bold = true,
		align = "right",
		colour = if share < 0.7 then shade(share) else Look.text,
	})
	bar(sheet, at.x, px(66, s), at.w, math.max(4, px(9, s)), share, shade(share))
end

type Effect = { name: string, words: { string }, time: string?, colour: Style.Colour }

-- Everything that is wrong with somebody in a raid or works on them, the most urgent first.
local function effects(body: Body.Body): { Effect }
	local list: { Effect } = {}
	local function where(has: (part: Body.Part) -> boolean): { Zone }
		local zones: { Zone } = {}
		for _, zone in Zones.list do
			if has(body.parts[zone]) then
				table.insert(zones, zone)
			end
		end
		return zones
	end
	local function names(zones: { Zone }): string
		local words = {}
		for i, zone in zones do
			local name = Zones.name[zone]
			table.insert(words, if i == 1 then name else string.lower(name))
		end
		return table.concat(words, ", ")
	end
	local function limbs(zones: { Zone }, first: string?): string?
		local words: { string } = if first then { first } else {}
		if table.find(zones, "leftLeg" :: Zone) or table.find(zones, "rightLeg" :: Zone) then
			table.insert(words, if body.relief > 0 then "You walk slower" else "You can't run")
		end
		if table.find(zones, "leftArm" :: Zone) or table.find(zones, "rightArm" :: Zone) then
			table.insert(words, "Your aim shakes")
		end
		return if #words > 0 then table.concat(words, ". ") else nil
	end
	local function put(name: string, zones: { Zone }, words: string?, time: number?, colour: Style.Colour?)
		if #zones > 0 then
			table.insert(list, {
				name = name,
				words = if words then { names(zones), words } else { names(zones) },
				time = if time then Sheet.clock(time) else nil,
				colour = colour or Look.bad,
			})
		end
	end
	local function plain(name: string, words: string, time: number?, colour: Style.Colour)
		table.insert(list, {
			name = name,
			words = { words },
			time = if time then Sheet.clock(time) else nil,
			colour = colour,
		})
	end
	local function loses(zones: { Zone }, rate: number): string
		return `You lose {math.floor(rate * 60 * #zones + 0.5)} health a minute`
	end
	local heavy = where(function(part)
		return part.heavy
	end)
	put("Heavy bleeding", heavy, loses(heavy, Body.HEAVY_BLEED))
	local light = where(function(part)
		return part.light
	end)
	put("Bleeding", light, loses(light, Body.LIGHT_BLEED))
	local lost = where(function(part)
		return part.hp <= 0
	end)
	if body.parts.stomach.hp <= 0 then
		plain("Stomach", "You get hungry and thirsty much faster", nil, Look.bad)
	end
	put("Destroyed", lost, limbs(lost, "Needs surgery"))
	local broken = where(function(part)
		return part.broken
	end)
	put("Broken", broken, limbs(broken))
	if body.water <= 0 then
		plain("Thirst", "You lose health until you drink", nil, Look.bad)
	end
	if body.energy <= 0 then
		plain("Hunger", "You lose health until you eat", nil, Look.bad)
	end
	if body.water > 0 and body.water <= 20 or body.energy > 0 and body.energy <= 20 then
		plain(
			if body.water <= 20 then "Thirsty" else "Hungry",
			"Your breath comes back half as fast",
			nil,
			Look.amber
		)
	end
	local fresh = where(function(part)
		return part.fresh ~= nil
	end)
	local longest = 0
	for _, zone in fresh do
		longest = math.max(longest, body.parts[zone].fresh or 0)
	end
	put("Fresh wound", fresh, "Opens again if you run", longest, Look.amber)
	if body.relief > 0 then
		plain("Painkiller", "You feel no pain", body.relief, Look.good)
	elseif Body.inPain(body) then
		plain("Pain", "Your aim shakes", nil, Look.amber)
	end
	return list
end

-- What the last raid left on every part, and when it is gone by itself.
local function left(input: Input): { Effect }
	local list: { Effect } = {}
	local hurt = input.injuries
	if hurt == nil then
		return list
	end
	local state = Injuries.now(hurt.state, input.now, hurt.speed)
	local now = state.parts
	local function need(name: string, value: number?)
		if value and value < Injuries.LOW then
			table.insert(list, {
				name = name,
				words = { `{math.floor(value)} of 100. Eat or drink in the raid, or have it treated` },
				colour = Look.amber,
			})
		end
	end
	for _, zone in Zones.list do
		local injury = now[zone]
		if injury then
			local alone: Injuries.State = { at = hurt.state.at, parts = { [zone] = hurt.state.parts[zone] } }
			local minutes = math.ceil(Injuries.left(alone, input.now, hurt.speed) / 60)
			local words = { `{math.max(1, math.floor(injury.share * 100))} % of its health` }
			if injury.broken then
				local leg = zone == "leftLeg" or zone == "rightLeg"
				table.insert(words, if leg then "Broken. You can't run" else "Broken. Your aim shakes")
			end
			table.insert(list, {
				name = Zones.name[zone],
				words = words,
				time = `{minutes} min`,
				colour = if injury.broken or injury.share <= 0.3 then Look.bad else Look.amber,
			})
		end
	end
	need("Thirsty", state.water)
	need("Hungry", state.energy)
	return list
end

-- What is wrong with you, and the button that does something about it.
local function wrong(sheet: Sheet.Sheet, input: Input, at: Places, body: Body.Body)
	local s, w = input.s, at.list
	local list = if input.body then effects(body) else left(input)
	local y = Look.heading(
		sheet,
		0,
		0,
		w,
		s,
		if input.body then "What works on you" else "From the last raid",
		if input.body or #list == 0 then nil else "Heals in"
	)
	local button = px(66, s)
	local bottom = input.h - button - px(12, s)
	if #list == 0 then
		list = {
			if body.dead
				then { name = "Dead", words = {}, colour = Look.bad } :: Effect
				else {
					name = "Nothing",
					words = { if input.body then "You are fine" else "You are fit for the next raid" },
					colour = Look.good,
				} :: Effect,
		}
	end
	local pad = px(18, s)
	for _, effect in list do
		local lines = {}
		for _, words in effect.words do
			for _, line in Look.lines(words, w - pad * 2, Look.small, s) do
				table.insert(lines, line)
			end
		end
		local h = px(50 + #lines * 26, s)
		if y + h > bottom then
			break
		end
		Look.surface(sheet, 0, y, w, h)
		Sheet.box(sheet, 0, y, math.max(3, px(5, s)), h, effect.colour)
		Look.words(sheet, pad, y + px(8, s), w - pad * 2, s, effect.name, { bold = true })
		if effect.time then
			Look.words(
				sheet,
				pad,
				y + px(8, s),
				w - pad * 2,
				s,
				effect.time,
				{ bold = true, align = "right" }
			)
		end
		for i, line in lines do
			Look.words(sheet, pad, y + px(38 + (i - 1) * 26, s), w - pad * 2, s, line, {
				size = Look.small,
				colour = Look.dim,
			})
		end
		y += h + px(8, s)
	end
	local press: Look.Button? = nil
	if input.body then
		local best = input.best
		press = (
			{
				text = if best then "Treat your wounds" else "Nothing you carry helps now",
				size = if best then nil else Look.small,
				note = best and `First: {best}`,
				noteColour = Look.ink,
				main = true,
				action = if best then { name = "treatBest", arg = nil } else nil,
			}
		) :: Look.Button
	elseif input.injuries then
		local hurt = input.injuries
		local price = Injuries.price(Injuries.now(hurt.state, input.now, hurt.speed))
		local enough = (input.money or 0) >= price
		if price > 0 then
			press = (
				{
					text = "Treat everything",
					note = `{Sheet.number(price)} Marks`,
					noteSize = Look.body,
					noteColour = if enough then Look.ink else Look.bad,
					main = true,
					action = if enough then { name = "treat", arg = nil } else nil,
				}
			) :: Look.Button
		end
	end
	if press then
		Look.button(sheet, 0, input.h - button, w, button, s, press)
	end
end

function HealthSheet.build(input: Input): Sheet.Sheet
	local sheet: Sheet.Sheet = {}
	local body = input.body or HealthSheet.home(input.injuries, input.now)
	local at, cards = HealthSheet.places(input.w, input.h, input.s), HealthSheet.cards(input)
	for _, place in cards do
		mark(sheet, at, place, body.parts[place.zone], input.s)
	end
	for _, place in cards do
		card(sheet, input, place, body.parts[place.zone])
	end
	whole(sheet, at, body, input.s)
	wrong(sheet, input, at, body)
	return sheet
end

local TREATS: { [Types.Trouble]: string } = {
	lightBleed = "bleeding",
	heavyBleed = "heavy bleeding",
	fracture = "broken bones",
	destroyed = "destroyed limbs",
	pain = "pain",
}

-- What something is good for, in a few words.
function HealthSheet.treats(item: Types.Item): string
	local def = Items.get(item.id)
	local words = {}
	if def and def.medical then
		local medical = def.medical
		if medical.heals then
			table.insert(words, `{math.floor(Treat.left(medical, item))} health`)
		end
		for _, trouble in medical.fixes do
			local time = if trouble == "pain" and medical.relief
				then ` for {medical.relief // 60} min`
				else ""
			table.insert(words, TREATS[trouble] .. time)
		end
	elseif def and def.food then
		if def.food.water ~= 0 then
			table.insert(words, `{if def.food.water > 0 then "+" else "−"}{math.abs(def.food.water)} water`)
		end
		if def.food.energy ~= 0 then
			table.insert(
				words,
				`{if def.food.energy > 0 then "+" else "−"}{math.abs(def.food.energy)} energy`
			)
		end
	end
	local text = table.concat(words, ", ")
	return string.upper(string.sub(text, 1, 1)) .. string.sub(text, 2)
end

local function helps(body: Body.Body, item: Types.Item): boolean
	local def = Items.get(item.id)
	if def == nil or body.dead then
		return false
	elseif def.medical then
		return Treat.plan(body, def.medical, Treat.left(def.medical, item)) ~= nil
	end
	return def.food ~= nil and (body.water < 99 or body.energy < 99)
end

-- The part of the body a use of this goes to when nobody picks one.
function HealthSheet.goes(body: Body.Body?, item: Types.Item): string?
	local def = Items.get(item.id)
	local medical = if def then def.medical else nil
	local plan = if body and medical then Treat.plan(body, medical, Treat.left(medical, item)) else nil
	return if plan and plan.zone then Zones.name[plan.zone] else nil
end

-- What heals, one under the other. `x` and `y` are where its column is, and
-- `held` is what the mouse has.
function HealthSheet.remedies(
	sheet: Sheet.Sheet,
	input: Input,
	list: { Remedy },
	x: number,
	y: number,
	held: string?
)
	local s = input.s
	for _, one in list do
		local def = Items.get(one.item.id)
		if def == nil then
			continue
		end
		local left, top = one.x - x, one.y - y
		local can = input.body == nil or helps(input.body, one.item)
		local fade = if held == one.item.uid then 0.6 elseif can then nil else 0.45
		Look.surface(sheet, left, top, one.w, one.h)
		local pad = px(8, s)
		local pictureW = px(92, s)
		Look.tile(sheet, left + pad, top + pad, pictureW, one.h - pad * 2, s, {
			picture = one.item.id,
			sort = if def.medical then "medical" else "food",
			name = "",
			note = one.note,
			fade = fade,
		})
		local buttonW = px(104, s)
		local at = left + pad + pictureW + px(14, s)
		local room = left + one.w - buttonW - pad - px(12, s) - at
		local name = def.name
		local many = if one.count > 1 then `  × {one.count}` else ""
		if Look.width(name .. many, Look.body, s) > room then
			name = def.short
		end
		local lines = Look.lines(HealthSheet.treats(one.item), room, Look.small, s)
		local goes = HealthSheet.goes(input.body, one.item)
		if goes then
			lines[2] = `Now: {string.lower(goes)}` -- worth more than the rest of what it is good for
		end
		local tops = top + (one.h - px(30 + math.min(2, #lines) * 25, s)) // 2
		Look.words(sheet, at, tops, room, s, name .. many, {
			bold = true,
			colour = if can then Look.text else Look.dim,
		})
		for i, line in lines do
			if i <= 2 then
				Look.words(sheet, at, tops + px(30 + (i - 1) * 25, s), room, s, line, {
					size = Look.small,
					colour = if i == 2 and goes then Look.amber else Look.dim,
				})
			end
		end
		local buttonH = px(48, s)
		local bx, by = left + one.w - buttonW - pad, top + (one.h - buttonH) // 2
		if can then
			Look.button(sheet, bx, by, buttonW, buttonH, s, {
				text = if input.body then "Use" elseif one.own then "Put away" else "Take",
				middle = true,
				action = { name = if input.body then "useItem" else "passItem", arg = one.item.uid },
			})
		else
			Page.word(sheet, bx, by, buttonW, buttonH, s, "Not now", {
				size = Look.small,
				colour = Look.dim,
				align = "middle",
			})
		end
	end
end

return HealthSheet
