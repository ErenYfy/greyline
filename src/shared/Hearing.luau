--!strict
-- What an electronic headset does: quiet sounds get louder and carry further,
-- loud ones don't, and a bang close by hurts the ears less.
local Items = require("./Items")

local Hearing = {}

Hearing.MOST = 1.35 -- the best headset; how much further something can be heard
local QUIET, LOUD = 0.35, 0.9 -- volumes: helped fully below the first, not at all above the second
local AT_EAR = 6 -- studs, that close it's oneself

local function worn(person: Items.Item?): Items.Def?
	local headset = person and person.parts and person.parts.headset
	return if headset then Items.get(headset.id) else nil
end

-- 1 without a headset, more with a better one.
function Hearing.of(person: Items.Item?): number
	local def = worn(person)
	return def and def.hearing or 1
end

-- How much of a bang gets to the ears, 1 without a headset.
function Hearing.bangs(person: Items.Item?): number
	local def = worn(person)
	return def and def.bangs or 1
end

-- Volume and range of a sound for someone who hears that well.
function Hearing.through(hearing: number, volume: number, range: number, distance: number): (number, number)
	if hearing <= 1 or distance < AT_EAR then
		return volume, range
	end
	local help = 1 - math.clamp((volume - QUIET) / (LOUD - QUIET), 0, 1)
	local more = 1 + (hearing - 1) * help
	return math.max(volume, math.min(LOUD, volume * more)), range * more
end

return Hearing
