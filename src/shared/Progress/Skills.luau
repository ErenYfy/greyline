--!strict
-- Skills get better by using them, slowly get rusty, and make a small
-- difference each. What counts as use is in server/Fitness.
export type Id = "endurance" | "strength" | "recoil" | "medic" | "hands" | "search"

-- Saved: points so far, and the last day it was used (days since 1970).
export type Skill = { points: number, day: number }
export type Saved = { [string]: Skill }

export type Def = {
	id: Id,
	name: string,
	how: string, -- what trains it
	what: string, -- what it changes
	best: number, -- the multiplier at the top level, 1 at level 0
}

local Skills = {}

Skills.MAX = 50
Skills.KEEP = 10 -- every tenth level is never lost
local FIRST, MORE = 60, 6 -- points for the first level, and more for each one after
local REST_DAYS = 3 -- without getting rusty
local RUST = 20 -- points a day after that

-- In one raid, training slows down after this many points in a skill.
Skills.FRESH = 200
Skills.TIRED = 0.25

local list: { Def } = {
	{
		id = "endurance",
		name = "Endurance",
		how = "Sprint",
		what = "Run longer",
		best = 1.4,
	},
	{
		id = "strength",
		name = "Strength",
		how = "Walk with a heavy load, kill up close",
		what = "Carry more before it slows you",
		best = 1.3,
	},
	{
		id = "recoil",
		name = "Recoil Control",
		how = "Hit people with a gun",
		what = "Less recoil",
		best = 0.8,
	},
	{
		id = "medic",
		name = "Medic",
		how = "Treat wounds",
		what = "Treat wounds faster",
		best = 0.7,
	},
	{
		id = "hands",
		name = "Quick Hands",
		how = "Load magazines in a raid",
		what = "Load magazines faster",
		best = 0.65,
	},
	{
		id = "search",
		name = "Searching",
		how = "Search crates and bodies",
		what = "Find things faster",
		best = 0.5,
	},
}
Skills.list = list

-- The points at which a level begins.
function Skills.start(level: number): number
	local steps = math.clamp(level, 0, Skills.MAX)
	return steps * FIRST + MORE * steps * (steps - 1) / 2
end

function Skills.levelOf(points: number): number
	local level = 0
	while level < Skills.MAX and points >= Skills.start(level + 1) do
		level += 1
	end
	return level
end

function Skills.level(saved: Saved, id: Id): number
	local skill = saved[id]
	return if skill then Skills.levelOf(skill.points) else 0
end

-- The multiplier this skill gives now.
function Skills.effect(saved: Saved, id: Id): number
	for _, def in list do
		if def.id == id then
			return 1 + (def.best - 1) * Skills.level(saved, id) / Skills.MAX
		end
	end
	return 1
end

-- Adds training. `before` is how much this raid gave already; returns how much
-- it has given now, before slowing down.
function Skills.train(saved: Saved, id: Id, points: number, before: number, day: number): number
	local fresh = math.clamp(Skills.FRESH - before, 0, points)
	local gain = fresh + (points - fresh) * Skills.TIRED
	local old = saved[id]
	local now = (if old then old.points else 0) + gain
	saved[id] = { points = math.min(now, Skills.start(Skills.MAX)), day = day }
	return before + points
end

-- How many more days it can rest before it gets rusty. Nothing when there is
-- nothing to lose.
function Skills.rest(saved: Saved, id: Id, day: number): number?
	local skill = saved[id]
	if skill == nil then
		return nil
	end
	local level = Skills.levelOf(skill.points)
	if skill.points <= Skills.start(level // Skills.KEEP * Skills.KEEP) then
		return nil
	end
	return math.max(0, REST_DAYS - (day - skill.day))
end

-- Takes off what was forgotten since the last use. Safe to call often.
function Skills.rust(saved: Saved, day: number)
	for _, skill in saved do
		local idle = day - skill.day - REST_DAYS
		if idle > 0 then
			local kept = Skills.start(Skills.levelOf(skill.points) // Skills.KEEP * Skills.KEEP)
			skill.points = math.max(kept, skill.points - idle * RUST)
			skill.day = day - REST_DAYS -- these days are paid for
		end
	end
end

return Skills
