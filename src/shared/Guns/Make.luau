--!strict
-- Turns a gun's real figures and its measured points into the numbers it plays
-- with. The same rules for every gun, so a heavy rifle kicks less than a light
-- one and a big round more than a small one, without tuning any of them.
local Figures = require("./Figures")
local Types = require("./Types")

local Make = {}

local STUDS = 3.57 -- per metre
local GAS = 1350 -- metres per second the powder gas leaves with

-- Usual bullet and powder charge in grams.
local ROUNDS: { [string]: { bullet: number, powder: number } } = {
	["9x18"] = { bullet = 6, powder = 0.25 },
	["9x19"] = { bullet = 8, powder = 0.4 },
	["9x21"] = { bullet = 6.7, powder = 0.55 },
	["45"] = { bullet = 14.9, powder = 0.4 },
	["46"] = { bullet = 2, powder = 0.45 },
	["57"] = { bullet = 2, powder = 0.4 },
	["357"] = { bullet = 10.2, powder = 1 },
	["50ae"] = { bullet = 19.4, powder = 1.9 },
	["545"] = { bullet = 3.4, powder = 1.45 },
	["556"] = { bullet = 4, powder = 1.7 },
	["300"] = { bullet = 8, powder = 1.2 },
	["762x39"] = { bullet = 7.9, powder = 1.6 },
	["65"] = { bullet = 9.1, powder = 2.7 },
	["762x51"] = { bullet = 9.5, powder = 2.9 },
	["762x54"] = { bullet = 9.6, powder = 3.1 },
	["9x39"] = { bullet = 16.2, powder = 0.6 },
	["300wm"] = { bullet = 12.3, powder = 4.7 },
	["338"] = { bullet = 16.2, powder = 6.2 },
	["50"] = { bullet = 42, powder = 15 },
	["12"] = { bullet = 32, powder = 2.3 },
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

-- Guns with a handle on the bolt have loose, hard hitting actions; belts pull
-- crooked now and then.
local RELIABILITY: { [string]: number } = { magazine = 1, charge = 1.4, pistol = 1.1, top = 0.9, belt = 0.8 }

local RELOADS: { [string]: { reload: string, loaded: number, empty: number } } = {
	magazine = { reload = "boxMagazine", loaded = 2.15, empty = 2.7 },
	charge = { reload = "chargedMagazine", loaded = 2.25, empty = 3.1 },
	pistol = { reload = "pistolMagazine", loaded = 1.65, empty = 2 },
	top = { reload = "topMagazine", loaded = 2.9, empty = 3.7 },
	belt = { reload = "beltBox", loaded = 6.2, empty = 7 },
}

-- Can the game load and fire this gun already?
function Make.ready(figures: Figures.Figures, caliber: string): boolean
	return figures.action == "self" and RELOADS[figures.feed] ~= nil and caliber ~= "12"
end

-- Racking a stuck round out.
local JAM: { [string]: number } = { magazine = 1.7, charge = 1.8, pistol = 1.4, top = 1.9, belt = 3 }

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
	if feed == "magazine" and catch == nil then
		feed = "charge" -- nothing to press, so the handle it is
	end
	local reload = RELOADS[feed]
	local push = kick(caliber, figures.speed, figures.weight)
	local length = (rig.max.Z - rig.min.Z) / STUDS
	return {
		id = id,
		name = figures.name,
		hold = if pistol then "pistol" else "rifle",
		reload = reload.reload,
		rig = rig,
		caliber = caliber,
		modes = figures.modes,
		rpm = figures.rpm,
		magSize = figures.rounds,
		muzzleSpeed = math.floor(figures.speed * STUDS + 0.5),
		spread = places(figures.moa * 0.0175, 4),
		aimTime = places(0.14 + 0.028 * figures.weight + 0.025 * length, 3),
		aimZoom = if pistol then 0.88 else 0.82,
		recoil = {
			climb = places(0.42 * push ^ 1.15, 3),
			side = places(0.16 * push ^ 1.15, 3),
			settle = if pistol or push > 1.8 then 0.75 else 0.55,
			kick = places(math.min(0.24, 0.085 * push ^ 0.7), 4),
			tilt = places(math.min(8, 1.5 * push ^ 0.8), 2),
			aimed = if pistol then 0.8 else 0.62,
		},
		heatUp = places(HEAT * charge(caliber) / figures.weight, 4),
		reliability = RELIABILITY[feed],
		reloadTime = { loaded = reload.loaded, empty = reload.empty, jam = JAM[feed] },
		sounds = figures.sounds,
		loud = figures.loud,
		-- Guns loaded by the handle close on an empty chamber.
		locksOpen = feed ~= "charge" and feed ~= "top" and feed ~= "belt",
	}
end

return Make
