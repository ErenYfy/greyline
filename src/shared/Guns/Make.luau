--!strict
-- Turns a gun's real figures and its measured points into the numbers it plays
-- with. The same rules for every gun, so a heavy rifle kicks less than a light
-- one and a big round more than a small one, without tuning any of them.
local Drills = require("./Drills")
local Feel = require("./Feel")
local Figures = require("./Figures")
local Loading = require("./Loading")
local Manners = require("./Manners")
local Types = require("./Types")

local Make = {}

local STUDS = 3.57 -- per metre
local GAS = 1350 -- metres per second the powder gas leaves with

-- Usual bullet and powder charge in grams, and the share of its speed the bullet
-- loses each second. Small light bullets slow down soonest.
local ROUNDS: { [string]: { bullet: number, powder: number, drag: number } } = {
	["9x18"] = { bullet = 6, powder = 0.25, drag = 0.5 },
	["9x19"] = { bullet = 8, powder = 0.4, drag = 0.55 },
	["9x21"] = { bullet = 6.7, powder = 0.55, drag = 0.6 },
	["45"] = { bullet = 14.9, powder = 0.4, drag = 0.4 },
	["46"] = { bullet = 2, powder = 0.45, drag = 1.2 },
	["57"] = { bullet = 2, powder = 0.4, drag = 1.2 },
	["357"] = { bullet = 10.2, powder = 1, drag = 0.75 },
	["44"] = { bullet = 15.6, powder = 1.5, drag = 0.7 },
	["50ae"] = { bullet = 19.4, powder = 1.9, drag = 0.7 },
	["545"] = { bullet = 3.4, powder = 1.45, drag = 0.9 },
	["556"] = { bullet = 4, powder = 1.7, drag = 0.93 },
	["300"] = { bullet = 8, powder = 1.2, drag = 0.7 },
	["762x39"] = { bullet = 7.9, powder = 1.6, drag = 0.85 },
	["65"] = { bullet = 9.1, powder = 2.7, drag = 0.55 },
	["762x51"] = { bullet = 9.5, powder = 2.9, drag = 0.68 },
	["762x54"] = { bullet = 9.6, powder = 3.1, drag = 0.7 },
	["9x39"] = { bullet = 16.2, powder = 0.6, drag = 0.4 },
	["300wm"] = { bullet = 12.3, powder = 4.7, drag = 0.63 },
	["338"] = { bullet = 16.2, powder = 6.2, drag = 0.5 },
	["50"] = { bullet = 42, powder = 15, drag = 0.43 },
	["12"] = { bullet = 32, powder = 2.3, drag = 1.2 },
}
Make.rounds = ROUNDS

-- How fast the gun itself comes back, in metres per second. The usual
-- service rifle does this much.
local USUAL = 2.02

local function kick(caliber: string, speed: number, weight: number): number
	local round = assert(ROUNDS[caliber], `no round for {caliber}`)
	return (round.bullet * speed + round.powder * GAS) / 1000 / weight / USUAL
end

-- A gun gets as hot as the powder it burns, spread over its weight. The usual
-- service rifle is red hot after 110 rounds.
local HEAT = 2.88 / 1.7 / 110

local function charge(caliber: string): number
	return ROUNDS[caliber].powder
end

-- One for each way of loading; Loading makes the times of one gun from it. `rack`
-- is how long a stuck round takes to get out. Reliability: guns with a handle on
-- the bolt have loose, hard hitting actions, belts pull crooked now and then, and
-- what has no action at all can't jam, so it has no `rack`. The times are for a
-- magazine that weighs `usual` kg when it's full.
type Feed = {
	reliability: number,
	times: { [Types.ReloadKind]: number },
	rack: number?,
	usual: number?,
}
local FEEDS: { [string]: Feed } = {
	magazine = {
		reliability = 1,
		times = { loaded = 2.15, empty = 2.7 },
		rack = 1.7,
		usual = 0.55,
	},
	charge = {
		reliability = 1.4,
		times = { loaded = 2.25, empty = 3.1 },
		rack = 1.8,
		usual = 0.55,
	},
	bolt = {
		reliability = 3,
		times = { loaded = 2.4, empty = 3.2 },
		rack = 1.8,
		usual = 0.3,
	},
	pistol = {
		reliability = 1.1,
		times = { loaded = 1.65, empty = 2 },
		rack = 1.4,
		usual = 0.25,
	},
	top = {
		reliability = 0.9,
		times = { loaded = 2.9, empty = 3.7 },
		rack = 1.9,
		usual = 0.55,
	},
	belt = {
		reliability = 0.8,
		times = { loaded = 6.2, empty = 7 },
		rack = 3,
		usual = 3,
	},
	tube = {
		reliability = 1.5,
		times = { open = 0.45, round = 0.6, clip = 1, close = 0.45, openEmpty = 0.6, first = 1.35 },
		rack = 1.7,
	},
	clip = {
		reliability = 3,
		times = { open = 1, round = 0.75, clip = 1.5, close = 1 },
		rack = 1.8,
	},
	cylinder = {
		reliability = 1,
		times = { open = 1.5, round = 0.6, clip = 1.2, close = 0.7 },
	},
	["break"] = {
		reliability = 1,
		times = { open = 0.95, round = 0.55, clip = 1, close = 0.8 },
	},
}

-- How many it holds besides the one that's fired next. The round in a cylinder
-- or a barrel is one of the rounds it's said to hold.
local function inside(figures: Figures.Figures): number?
	if figures.feed == "tube" then
		return figures.rounds
	elseif figures.feed == "clip" or figures.feed == "cylinder" or figures.feed == "break" then
		return figures.rounds - 1
	end
	return nil
end

-- Weight far out in front is what makes a gun slow to bring up, so one with its
-- magazine behind the grip is quicker than a rifle just as heavy.
local REACH = 0.045 -- seconds for a metre from the trigger to the muzzle

-- Grows more and more slowly from `from` on and never gets past `most`.
local function soft(value: number, from: number, most: number): number
	local room = most - from
	return if value <= from then value else from + room * (1 - math.exp(-(value - from) / room))
end

-- Every gun wanders off its own way in a burst, the same way every time.
local function grain(id: string): number
	local sum = 0
	for i = 1, #id do
		sum = (sum * 31 + string.byte(id, i)) % 997
	end
	return sum / 997
end

local function places(value: number, count: number): number
	local scale = 10 ^ count
	return math.floor(value * scale + 0.5) / scale
end

function Make.gun(
	id: string,
	figures: Figures.Figures,
	caliber: string,
	class: string,
	rig: Types.Rig
): Types.Gun
	local pistol = class == "pistol"
	local pivots = rig.pivots
	local feed: string = figures.feed
	local catch = pivots.BoltCatch or pivots.SlideStop
	if feed == "magazine" and figures.action == "bolt" then
		feed = "bolt"
	elseif feed == "magazine" and catch == nil then
		feed = "charge" -- nothing to press, so the handle it is
	end
	local reload = FEEDS[feed]
	local drill = assert(Drills[id], `no drill for {id}`)
	local push = kick(caliber, figures.speed, figures.weight)
	local kind = Feel.kind(figures, caliber, class)
	local feel = Feel.of(kind)
	local works: Drills.Works = drill.works or (if figures.action == "self" then "gas" else "hand")
	local action = Feel.action(works)
	local own: Manners.Manner = Manners[id] or {}
	local reach = (rig.points.Trigger.Z - rig.points.Muzzle.Z) / STUDS
	return {
		id = id,
		name = figures.name,
		kind = kind,
		hold = if pistol
			then "pistol"
			elseif figures.action == "pump" then "pump"
			elseif drill.reload == "topMagazine" then "pdw"
			else "rifle",
		reload = drill.reload,
		drill = drill,
		rig = rig,
		caliber = caliber,
		modes = figures.modes,
		rpm = figures.rpm,
		magSize = figures.rounds,
		inside = inside(figures),
		action = figures.action,
		muzzleSpeed = math.floor(figures.speed * STUDS + 0.5),
		drag = ROUNDS[caliber].drag,
		spread = places(figures.moa * 0.0175, 4),
		weight = figures.weight + feel.belt,
		aimTime = places((0.14 + 0.028 * (figures.weight + feel.belt) + REACH * reach) * (own.aim or 1), 3),
		aimZoom = if pistol then 0.88 else 0.82,
		recoil = {
			climb = places(0.6 * push ^ 1.15 * feel.climb * action.climb * (own.climb or 1), 3),
			side = places(0.24 * push ^ 1.15 * feel.side * action.side * (own.side or 1), 3),
			settle = if pistol or push > 1.8 then 0.9 else 0.8,
			kick = places(soft(0.1 * push ^ 0.7 * feel.kick * action.kick * (own.kick or 1), 0.2, 0.3), 4),
			tilt = places(soft(1.9 * push ^ 0.8 * feel.tilt * action.tilt * (own.tilt or 1), 10, 19), 2),
			aimed = if pistol then 0.8 else 0.62,
			pace = places(feel.pace * action.pace * (own.pace or 1), 3),
			home = feel.home * (own.home or 1),
			rattle = action.rattle,
			grain = grain(id),
		},
		heatUp = places(HEAT * charge(caliber) / figures.weight, 4),
		reliability = reload.reliability,
		reloadTime = Loading.times(reload.times, reload.rack, {
			well = Loading.well(rig, pistol, string.find(drill.reload, "^rock") ~= nil) * (own.load or 1),
			belt = feed == "belt",
			itself = figures.action == "self",
			inside = inside(figures) ~= nil,
		}),
		usualLoad = reload.usual,
		sounds = figures.sounds,
		loud = figures.loud,
		locksOpen = drill.locks == true,
	}
end

return Make
