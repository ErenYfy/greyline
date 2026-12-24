--!strict
-- What shooting does to a gun: it gets hot, it wears out, and a worn or very
-- hot one jams. How long until the next jam is decided ahead of time by the
-- server (`limit`), so the player's screen jams on the same shot as the server.
local Types = require("./Types")

export type Wear = {
	condition: number, -- 100 is new, 0 is scrap
	heat: number, -- 0..1 at the time `at`
	at: number,
	strain: number, -- goes up with every shot; at `limit` the gun jams
	limit: number,
	jammed: boolean,
}

local Wear = {}

Wear.NEW = 100

local HEAT_UP = 1 / 110 -- about four magazines without a break to be red hot
local COOL_TIME = 40 -- seconds to lose two thirds of the heat
local LOSS = 0.02 -- condition per shot from a cold gun
local GOOD = 95 -- above this it's as good as new
local WORN_JAM = 0.06 -- chance per shot of a gun that is scrap
local WORN_CURVE = 2.2
local HOT = 0.7 -- from here on heat alone can jam it
local HOT_JAM = 0.015
local HOT_SPREAD, WORN_SPREAD = 0.8, 0.6

function Wear.new(condition: number?): Wear
	return {
		condition = condition or Wear.NEW,
		heat = 0,
		at = 0,
		strain = 0,
		limit = math.huge,
		jammed = false,
	}
end

function Wear.heat(wear: Wear, now: number): number
	return wear.heat * math.exp(-math.max(0, now - wear.at) / COOL_TIME)
end

-- Sets when the next jam comes. `luck` is a random number from 0 to 1.
function Wear.roll(wear: Wear, luck: number)
	wear.strain = 0
	wear.limit = -math.log(math.max(1e-9, 1 - luck))
end

-- The chance that one shot jams the gun.
function Wear.chance(condition: number, heat: number, reliability: number?): number
	local worn = math.clamp((GOOD - condition) / GOOD, 0, 1)
	local hot = math.clamp((heat - HOT) / (1 - HOT), 0, 1)
	return (WORN_JAM * worn ^ WORN_CURVE * (1 + 2 * heat) + HOT_JAM * hot) / (reliability or 1)
end

-- Counts one shot. True when the gun has to jam now.
function Wear.fired(wear: Wear, gun: Types.Gun, now: number): boolean
	local heat = math.min(1, Wear.heat(wear, now) + (gun.heatUp or HEAT_UP))
	wear.heat, wear.at = heat, now
	wear.condition = math.max(0, wear.condition - LOSS * (1 + 3 * heat * heat))
	wear.strain += Wear.chance(wear.condition, heat, gun.reliability)
	return wear.strain >= wear.limit
end

-- How much wider it shoots.
function Wear.spread(wear: Wear, now: number): number
	local hot = math.clamp((Wear.heat(wear, now) - 0.4) / 0.6, 0, 1)
	local worn = math.clamp((GOOD - wear.condition) / GOOD, 0, 1)
	return 1 + HOT_SPREAD * hot + WORN_SPREAD * worn
end

return Wear
