--!strict
-- What shooting does to a gun: it gets hot, it wears out, and a worn or very
-- hot one jams. How long until the next jam is decided ahead of time by the
-- server (`limit`), and with which luck its kind is drawn (`draw`), so the
-- player's screen jams on the same shot and in the same way as the server.
local Types = require("./Types")

export type Wear = {
	condition: number, -- 100 is new, 0 is scrap
	heat: number, -- 0..1 at the time `at`
	at: number,
	strain: number, -- goes up with every shot; at `limit` the gun jams
	limit: number,
	draw: number, -- 0..1, which kind of jam it will be
	jammed: Types.Jam?,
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

-- The kinds of jam against each other; a dud is 1.
local CASE, CASE_WORN = 0.5, 1.1 -- a tired ejector throws the cases less far
local FEED, FEED_HEFT = 0.35, 4
local SPENT = 45 -- condition below which the bolt itself binds
local STUCK_HOT, STUCK_WORN = 3, 1.6 -- hot brass clings to the chamber

function Wear.new(condition: number?): Wear
	return {
		condition = condition or Wear.NEW,
		heat = 0,
		at = 0,
		strain = 0,
		limit = math.huge,
		draw = 0,
		jammed = nil,
	}
end

function Wear.heat(wear: Wear, now: number): number
	return wear.heat * math.exp(-math.max(0, now - wear.at) / COOL_TIME)
end

-- Sets when the next jam comes, and what decides its kind. `luck` and `draw` are
-- random numbers from 0 to 1.
function Wear.roll(wear: Wear, luck: number, draw: number?)
	wear.strain = 0
	wear.draw = draw or 0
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
	return Wear.jams(gun) and wear.strain >= wear.limit
end

-- A cylinder or a pair of barrels has nothing that could.
function Wear.jams(gun: Types.Gun): boolean
	return gun.reloadTime.dud ~= nil
end

-- How likely each kind of jam is against the others. `heft` is how heavy the
-- magazine is against the usual one: its spring has all that to push up.
function Wear.kinds(
	gun: Types.Gun,
	condition: number,
	heat: number,
	heft: number
): { { kind: Types.Jam, share: number } }
	local worn = math.clamp((GOOD - condition) / GOOD, 0, 1)
	local hot = math.clamp((heat - HOT) / (1 - HOT), 0, 1)
	local spent = math.clamp((SPENT - condition) / SPENT, 0, 1)
	local all: { { kind: Types.Jam, share: number } } = {
		{ kind = "dud", share = 1 },
		{ kind = "case", share = CASE + CASE_WORN * worn },
		{ kind = "feed", share = FEED * heft ^ FEED_HEFT / (gun.reliability or 1) },
		{ kind = "stuck", share = STUCK_HOT * hot + STUCK_WORN * spent },
	}
	for i = #all, 1, -1 do
		if gun.reloadTime[all[i].kind] == nil then
			table.remove(all, i)
		end
	end
	return all
end

-- The kind that was drawn, now that it happens.
function Wear.kind(wear: Wear, gun: Types.Gun, heft: number): Types.Jam
	local all = Wear.kinds(gun, wear.condition, wear.heat, heft)
	local total = 0
	for _, one in all do
		total += one.share
	end
	local left = wear.draw * total
	for _, one in all do
		left -= one.share
		if left < 0 then
			return one.kind
		end
	end
	return "dud"
end

-- How many rounds fall out with it. A dud is one; the empty case of the others
-- is nothing anybody misses.
local LOST: { [Types.Jam]: number } = { dud = 1, case = 0, feed = 2, stuck = 0 }

-- Nil for what isn't a jam.
function Wear.lost(kind: string): number?
	return (LOST :: { [string]: number })[kind]
end

-- How much wider it shoots.
function Wear.spread(wear: Wear, now: number): number
	local hot = math.clamp((Wear.heat(wear, now) - 0.4) / 0.6, 0, 1)
	local worn = math.clamp((GOOD - wear.condition) / GOOD, 0, 1)
	return 1 + HOT_SPREAD * hot + WORN_SPREAD * worn
end

return Wear
