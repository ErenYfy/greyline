--!strict
-- Player levels: how much experience things give, and which level that makes.
local Features = require("../Features")

local Levels = {}

export type Level = {
	level: number,
	into: number, -- experience since this level began
	needed: number, -- experience from this level to the next, 0 at the top
}

Levels.MAX = 60

local FIRST = 800 -- from level 1 to 2
local MORE = 500 -- each level takes this much more than the one before

-- Kills. Anyone not listed counts as a drifter.
Levels.KILLS = {
	drifter = 100,
	cutter = 90,
	lookout = 200,
	cordon = 260,
	guard = 180,
	signalman = 170,
	deckhand = 170,
	foreman = 700,
	dispatcher = 650,
	nils = 450,
	arvid = 450,
	ferryman = 650,
	undertaker = 800,
	player = 300,
} :: { [string]: number }
Levels.HEAD = 40 -- on top, for a kill to the head

-- Getting out alive. Who leaves this early without having fought for it only ran
-- through: it teaches little, and nothing they carry counts as found in the raid.
Levels.OUT = 350
Levels.OUT_THROUGH = 80
Levels.THROUGH = 7 * 60 -- seconds
Levels.FOUGHT = 200 -- of KILLS: two drifters, or one player
local LOOT_MARKS = 200 -- Marks worth of things found for one point
local LOOT_MOST = 800

-- Quests are three quarters of what a player learns. While there are none, a raid
-- gives that much more, so the first levels come as fast (tools/career).
local ALONE = 3.3

local function alone(xp: number): number
	return if Features.quests then xp else math.floor(xp * ALONE / 10 + 0.5) * 10
end

function Levels.head(): number
	return alone(Levels.HEAD)
end

-- The experience at which a level begins.
function Levels.start(level: number): number
	local steps = math.clamp(level, 1, Levels.MAX) - 1
	return steps * FIRST + MORE * steps * (steps - 1) / 2
end

function Levels.of(xp: number): Level
	local level = 1
	while level < Levels.MAX and xp >= Levels.start(level + 1) do
		level += 1
	end
	local from = Levels.start(level)
	local needed = if level < Levels.MAX then Levels.start(level + 1) - from else 0
	return { level = level, into = xp - from, needed = needed }
end

function Levels.kill(kind: string, head: boolean): number
	return alone(Levels.KILLS[kind] or Levels.KILLS.drifter) + (if head then Levels.head() else 0)
end

-- If somebody who left alive only ran through. `killed` says who, as in KILLS.
function Levels.through(seconds: number, killed: { string }): boolean
	local fought = 0
	for _, kind in killed do
		fought += Levels.KILLS[kind] or Levels.KILLS.drifter
	end
	return seconds < Levels.THROUGH and fought < Levels.FOUGHT
end

-- `found` is what was found and brought out, in Marks.
function Levels.out(through: boolean, found: number): number
	if through then
		return alone(Levels.OUT_THROUGH)
	end
	return alone(Levels.OUT + math.min(LOOT_MOST, math.floor(found / LOOT_MARKS)))
end

return Levels
