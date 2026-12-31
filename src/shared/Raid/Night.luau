--!strict
-- How the light goes during a raid, and whether somebody takes any with them. At
-- night there is none in the streets (Sky), so who goes without sees nothing.
local Guns = require("../Guns")
local HeadLight = require("../Wear/HeadLight")
local Items = require("../Items")
local Lamps = require("../Guns/Lamps")
local Rules = require("./Rules")
local Sky = require("../Sky")
local Sheet = require("../Menu/Sheet")
local Style = require("../Menu/Style")
local Traders = require("../Traders")
local Vision = require("../Wear/Vision")

local Night = {}

-- Between these it is dark; the light comes and goes in the hours beside them.
local OVER, LIGHT, DIM, DARK = 4.8, 7.6, 16.6, 19.4

local LATE = 0.75 -- share of a raid
local LONG = Rules.LENGTH * Sky.SPEED / 3600 -- hours of the day that a raid takes

-- The sky at some hours, for the strip under a time.
local COLOURS: { { at: number, colour: Style.Colour } } = {
	{ at = 0, colour = { 14, 18, 30 } },
	{ at = 4.4, colour = { 20, 26, 42 } },
	{ at = 5.6, colour = { 122, 92, 92 } },
	{ at = 7, colour = { 196, 160, 116 } },
	{ at = 8.6, colour = { 150, 172, 184 } },
	{ at = 15.8, colour = { 150, 172, 184 } },
	{ at = 17.4, colour = { 204, 148, 92 } },
	{ at = 18.6, colour = { 122, 78, 82 } },
	{ at = 19.8, colour = { 20, 26, 42 } },
	{ at = 24, colour = { 14, 18, 30 } },
}

function Night.dark(hour: number): boolean
	hour %= 24
	return hour < OVER or hour >= DARK
end

-- 0 by day, 1 at night, and in between while the light comes or goes.
function Night.depth(hour: number): number
	hour %= 24
	if Night.dark(hour) then
		return 1
	elseif hour < LIGHT then
		return (LIGHT - hour) / (LIGHT - OVER)
	end
	return math.max(0, (hour - DIM) / (DARK - DIM))
end

function Night.word(hour: number): string
	hour %= 24
	if Night.dark(hour) then
		return "Night"
	elseif hour < LIGHT then
		return "Dawn"
	end
	return if hour < DIM then "Day" else "Dusk"
end

-- What changes before a raid that starts then is over: "Dark from 19:24".
function Night.turns(hour: number): string?
	local dark = Night.dark(hour)
	if dark == Night.dark(hour + LONG) then
		return nil
	end
	return if dark then `Light from {Sky.clock(OVER)}` else `Dark from {Sky.clock(DARK)}`
end

function Night.sky(hour: number): Style.Colour
	hour %= 24
	for i = 2, #COLOURS do
		local a, b = COLOURS[i - 1], COLOURS[i]
		if hour <= b.at then
			local share = (hour - a.at) / (b.at - a.at)
			local mixed = {}
			for j = 1, 3 do
				mixed[j] = math.floor(a.colour[j] + (b.colour[j] - a.colour[j]) * share + 0.5)
			end
			return mixed :: any
		end
	end
	return COLOURS[1].colour
end

-- The hour in a raid when this share of its time is over.
function Night.at(hour: number, share: number): number
	return (hour + LONG * share) % 24
end

-- Whether they have a lamp or night vision on, or a lamp on a gun.
function Night.lit(person: Items.Item): boolean
	local function look(holder: Items.Item): boolean
		local parts: { [string]: Items.Item } = holder.parts or {}
		for _, item in parts do
			if HeadLight.of({ item.id }) or Vision.device({ item.id }) then
				return true
			end
			local def = Items.get(item.id)
			local gun = if def and def.gun then Guns.get(def.gun) else nil
			if gun then
				for _, lamp in Lamps.of(item, gun) do
					if lamp.kind == "light" then
						return true
					end
				end
			elseif look(item) then
				return true
			end
		end
		return false
	end
	return look(person)
end

-- What to tell who walks into the dark with nothing to see by. A raid that is only
-- dark in its last minutes is no reason to.
function Night.blind(person: Items.Item?, hour: number): string?
	local dark = Night.dark(hour)
	if person == nil or not (dark or Night.dark(Night.at(hour, LATE))) or Night.lit(person) then
		return nil
	end
	return if dark then "It's dark out there and you have no light" else "It gets dark and you have no light"
end

local advice: string? = nil

-- The cheapest way out of it: a hat with a lamp needs nothing else.
function Night.advice(): string
	if advice then
		return advice
	end
	local best: number? = nil
	local text = "Take a lamp or night vision"
	for _, trader in Traders.list do
		for _, offer in Traders.offers(trader.id) do
			local def = Items.get(offer.item)
			local price = offer.price
			if
				def
				and price
				and offer.currency == "marks"
				and offer.quests == nil
				and HeadLight.kinds[def.id]
				and table.find(def.slots, "helmet" :: any)
				and (best == nil or price < best)
			then
				best = price
				text = `{def.name}: {trader.name}, {Sheet.number(price)} Marks`
			end
		end
	end
	advice = text
	return text
end

return Night
