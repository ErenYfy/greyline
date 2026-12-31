--!strict
-- A closer look at one item, in a window of its own: the thing itself, which
-- can be turned (client/Turntable), and what there is to know about it, next to
-- the one you wear. Everything behind the window goes on working.
local Compare = require("./Compare")
local Facts = require("../Items/Facts")
local Gunsmith = require("../Gunsmith")
local GunsmithLayout = require("./GunsmithLayout")
local Inventory = require("../Inventory")
local Items = require("../Items")
local Look = require("./Look")
local LootRoll = require("../Inventory/LootRoll")
local Sheet = require("./Sheet")
local Style = require("./Style")
local Types = require("../Items/Types")

type Item = Types.Item

export type View = {
	width: number,
	height: number,
	scale: number,
	item: Item,
	other: Compare.Other?, -- held next to it
	needs: { string }, -- what it is needed for right now
	uses: { string }?, -- what it is good for at any time
	x: number?, -- where it was put; in the middle without
	y: number?,
	solid: boolean?, -- the thing itself is drawn, so no picture of it is needed
	device: ("mouse" | "touch" | "pad")?,
}

export type Box = { x: number, y: number, w: number, h: number }
export type Out = { sheet: Sheet.Sheet, window: Box, strip: Box, stage: Box }

local InspectLayout = {}

local FELT = 0.1 -- share by which numbers have to differ to get a colour

local WIDE, STRIP, STAGE, ROW, PAD = 640, 48, 290, 31, 20
local SHORTEST = 150 -- the picture gives way to a long list down to this

local HOW = {
	mouse = "Drag to turn it, wheel for closer",
	touch = "Swipe to turn it",
	pad = "Right stick turns it",
}

local function worth(item: Item): number
	local sum = 0
	Inventory.walk(item, function(inner)
		local thing = Items.get(inner.id)
		sum += if thing then thing.price * Inventory.count(inner) else 0
		for _, id in inner.rounds or {} do
			local round = Items.get(id)
			sum += if round then round.price else 0
		end
		return false
	end)
	return sum
end

-- Everything there is to say about this one.
function InspectLayout.facts(item: Item): { Facts.Fact }
	local def = Items.get(item.id)
	if def == nil then
		return {}
	end
	local facts: { Facts.Fact } = {}
	local function add(name: string, value: string, number: number?, good: number?)
		table.insert(facts, { name = name, value = value, number = number, good = good })
	end
	if item.tag then
		add("Belonged to", `{item.tag.name}, level {item.tag.level}`)
	end
	local weighed = false
	if def.gun and Gunsmith.moddable(item.id) then
		-- A gun is what its parts make of it.
		for _, stat in GunsmithLayout.stats(item) do
			add(stat.label, stat.text, if stat.share then stat.value else nil, stat.good)
			weighed = weighed or stat.label == "Weight"
		end
		local left = math.floor(item.durability or 100)
		add("Condition", `{left} %`, left, 1)
	else
		for _, fact in Facts(def, item) do
			table.insert(facts, fact)
		end
	end
	if not weighed then
		local kg = Inventory.weight(item)
		add("Weight", string.format("%.2f kg", kg), kg, -1)
	end
	if def.price > 0 and not def.money then
		add("Worth about", `{Sheet.number(worth(item))} Marks`)
	end
	if item.issued then
		add("Free start gear", "Can't be sold")
	elseif item.found then
		add("Found", "In a raid")
	end
	return facts
end

function InspectLayout.solve(view: View): Out
	local sheet: Sheet.Sheet = {}
	local s = view.scale
	local function px(value: number): number
		return math.floor(value * s + 0.5)
	end
	local def = Items.get(view.item.id)
	local facts = InspectLayout.facts(view.item)
	local others: { [string]: Facts.Fact } = {}
	local other = view.other
	local otherDef = other and Items.get(other.item.id)
	if other then
		for _, fact in InspectLayout.facts(other.item) do
			others[fact.name] = fact
		end
	end

	local w = px(WIDE)
	local inner = w - px(PAD) * 2
	local nameW = px(190)
	-- Two columns of numbers when something is held next to it.
	local valueW = if other then (inner - nameW - px(14)) // 2 else inner - nameW
	type Line =
		{ fact: Facts.Fact, text: { string }, beside: { string }?, colour: Style.Colour, size: number }
	local lines: { Line } = {}
	local rowsH = 0
	for _, fact in facts do
		local compared = others[fact.name]
		local colour: Style.Colour = Look.text
		local a, b = fact.number, compared and compared.number
		-- A little more or less is no reason to take it or leave it.
		if a and b and math.abs(a - b) >= FELT * math.max(math.abs(a), math.abs(b), 1e-6) then
			colour = if (a > b) == ((fact.good or 1) > 0) then Look.good else Look.bad
		end
		local text = Look.lines(fact.value, valueW, Look.small, s)
		local beside = if other
			then Look.lines(if compared then compared.value else "–", valueW, Look.small, s)
			else nil
		local tall = math.max(#text, if beside then #beside else 0)
		local size = px(ROW) + (tall - 1) * px(23)
		rowsH += size
		table.insert(lines, { fact = fact, text = text, beside = beside, colour = colour, size = size })
	end
	local needs: { string } = {}
	for _, need in view.needs do
		for _, line in Look.lines(need, inner, Look.small, s) do
			table.insert(needs, line)
		end
	end
	local rest = px(STRIP) + px(12) + rowsH + px(14)
	rest += if other then px(34) else 0
	rest += if #needs > 0 then px(10) + #needs * px(26) else 0
	-- As many as there is room for.
	local uses: { string } = {}
	for _, use in view.uses or {} do
		local words = Look.lines(use, inner, Look.small, s)
		local more = #words * px(26) + (if #uses == 0 then px(10) else 0)
		if rest + more + px(SHORTEST) + px(8) > view.height then
			break
		end
		rest += more
		table.move(words, 1, #words, #uses + 1, uses)
	end
	local stageH = math.clamp(view.height - rest - px(8), px(SHORTEST), px(STAGE))
	local h = math.min(view.height, rest + stageH)
	local x = math.clamp(view.x or (view.width - w) // 2, 0, math.max(0, view.width - w))
	local y = math.clamp(view.y or (view.height - h) // 2, 0, math.max(0, view.height - h))
	local window = { x = x, y = y, w = w, h = h }

	local function add(element: any)
		table.insert(sheet, element :: Sheet.Element)
	end
	add({ x = x, y = y, w = w, h = h, fill = Look.panel, line = Look.dim, cover = true })
	-- The strip it is held by.
	local strip = { x = x, y = y, w = w, h = px(STRIP) }
	add({ x = x, y = y, w = w, h = strip.h, fill = Look.cell })
	add({ x = x, y = y + strip.h, w = w, h = 1, fill = Look.line })
	local name = if def then def.name else ""
	local size = math.min(28, 28 * (inner - px(50)) / math.max(1, Look.width(name, 28, s)))
	Look.words(sheet, x + px(PAD), y + (strip.h - math.ceil(size * s * 1.2)) // 2, inner - px(50), s, name, {
		size = size,
		bold = true,
	})
	Look.button(sheet, x + w - strip.h, y, strip.h, strip.h, s, {
		text = "×",
		size = 32,
		middle = true,
		bare = true,
		action = { name = "closeItem", arg = nil },
	})

	local stage = { x = x + 1, y = y + strip.h + 1, w = w - 2, h = stageH }
	add({ x = stage.x, y = stage.y, w = stage.w, h = stage.h, fill = Look.back, fade = 0.25 })
	add({
		x = stage.x + stage.w // 2 - px(270),
		y = stage.y + stage.h // 2 - px(150),
		w = px(540),
		h = px(300),
		soft = true,
		fill = Look.line,
		fade = 0.55,
		cut = { stage.y, stage.y + stage.h },
	})
	if def and not view.solid then
		add({
			x = stage.x,
			y = stage.y,
			w = stage.w,
			h = stage.h - px(26),
			picture = def.id,
			pad = 0.1,
		})
	end
	if def then
		local kind = Look.sortsLine[LootRoll.sort(def)]
		add({ x = stage.x, y = stage.y, w = px(4), h = stage.h, fill = kind })
	end
	Look.words(sheet, stage.x, stage.y + stage.h - px(28), stage.w, s, HOW[view.device or "mouse"], {
		size = 18,
		colour = Look.dim,
		align = "middle",
	})

	local left, at = x + px(PAD), y + strip.h + stageH + px(12)
	local first, second = left + nameW, left + nameW + valueW + px(14)
	if other then
		Look.words(sheet, first, at, valueW, s, "This one", { size = Look.small, bold = true })
		local words = if otherDef then `{other.words}: {otherDef.short}` else other.words
		if Look.width(words, Look.small, s) > valueW then
			words = other.words
		end
		Look.words(sheet, second, at, valueW, s, words, { size = Look.small, colour = Look.dim })
		at += px(34)
	end
	for i, line in lines do
		if i % 2 == 1 then
			add({
				x = left - px(8),
				y = at,
				w = inner + px(16),
				h = line.size,
				fill = Look.cell,
				fade = 0.45,
			})
		end
		local top = at + px(3)
		Look.words(sheet, left, top, nameW, s, line.fact.name, { size = Look.small, colour = Look.dim })
		for j, text in line.text do
			Look.words(sheet, first, top + (j - 1) * px(23), valueW, s, text, {
				size = Look.small,
				colour = line.colour,
				bold = line.colour ~= Look.text,
			})
		end
		for j, text in line.beside or {} do
			Look.words(
				sheet,
				second,
				top + (j - 1) * px(23),
				valueW,
				s,
				text,
				{ size = Look.small, colour = Look.dim }
			)
		end
		at += line.size
	end
	if #uses > 0 then
		at += px(10)
		for _, use in uses do
			Look.words(sheet, left, at, inner, s, use, { size = Look.small })
			at += px(26)
		end
	end
	if #needs > 0 then
		at += px(10)
		for _, need in needs do
			Look.words(sheet, left, at, inner, s, need, { size = Look.small, colour = Look.amber })
			at += px(26)
		end
	end
	-- The words under it stay free.
	stage.h -= px(26)
	return { sheet = sheet, window = window, strip = strip, stage = stage }
end

return InspectLayout
