--!strict
-- Awards for what somebody has done over time. Nothing extra is saved: each one
-- is read off the record, the level and the quests, so a new one also counts
-- what happened before it existed.
local Features = require("../Features")
local Quests = require("./Quests")
local Record = require("./Record")
local Skills = require("./Skills")

export type Award = {
	id: string,
	name: string,
	words: string, -- what has to be done
	goal: number,
	now: (progress: Quests.Progress) -> number,
}

local Awards = {}

-- The item whose picture stands for each of them.
Awards.pictures = {
	out_1 = "ferry_token",
	out_25 = "pocket_compass",
	out_200 = "burial_ledger",
	streak_5 = "bandage",
	streak_15 = "energy_voltra",
	found_250 = "case_money",
	found_1000 = "pack_grimwald_bergen",
	kinds_50 = "silver_coin",
	kinds_250 = "brass_lighter",
	kinds_750 = "gold_chain",
	hours_20 = "old_watch",
	enemies_50 = "ar556_sentry",
	enemies_500 = "hn76_paladin",
	players_10 = "brother_tags",
	players_100 = "melee_k4",
	heads_50 = "helmet_steelpot",
	far_30 = "optic_10x_longwatch",
	far_45 = "optic_25x_farwatch",
	raid_10 = "mag_ar556_30",
	boss_1 = "helmet_foreman",
	boss_all = "grey_star_medal",
	runs_10 = "hat_watchcap",
	runs_50 = "hat_shemagh_wrap",
	level_15 = "hat_boonie",
	level_25 = "pack_grimwald_trizip",
	level_40 = "hat_beret",
	quests_20 = "field_radio",
	quests_60 = "dispatcher_log",
	skill_25 = "multitool",
} :: { [string]: string }

local function count(
	id: string,
	name: string,
	words: string,
	goal: number,
	now: (Record.State) -> number
): Award
	return {
		id = id,
		name = name,
		words = words,
		goal = goal,
		now = function(progress)
			return now(progress.record)
		end,
	}
end

local function level(goal: number, name: string): Award
	return {
		id = `level_{goal}`,
		name = name,
		words = `Reach level {goal}`,
		goal = goal,
		now = Quests.level,
	}
end

local function quests(goal: number, name: string): Award
	return {
		id = `quests_{goal}`,
		name = name,
		words = `Finish {goal} quests`,
		goal = goal,
		now = function(progress)
			local done = 0
			for _, quest in Quests.list do
				done += if Quests.done(progress, quest.id) then 1 else 0
			end
			return done
		end,
	}
end

local function outs(record: Record.State): number
	return record.outs
end
local function kinds(record: Record.State): number
	return record.kinds or 0
end
local function enemies(record: Record.State): number
	return (Record.killed(record))
end
local function players(record: Record.State): number
	local _, killed = Record.killed(record)
	return killed
end
local function bosses(record: Record.State): number
	local met = 0
	for _, who in Record.BOSSES do
		met += if (record.kills[who] or 0) > 0 then 1 else 0
	end
	return met
end

Awards.list = {
	count("out_1", "Still here", "Get out of a raid alive", 1, outs),
	count("out_25", "Knows the way", "Get out of 25 raids alive", 25, outs),
	count("out_200", "Part of the town", "Get out of 200 raids alive", 200, outs),
	count("streak_5", "Careful steps", "Survive 5 raids in a row", 5, function(record)
		return record.bestStreak
	end),
	count("streak_15", "Can't be caught", "Survive 15 raids in a row", 15, function(record)
		return record.bestStreak
	end),
	count("found_250", "Good haul", "Bring 250,000 Marks worth out of one raid", 250000, function(record)
		return record.bestFound
	end),
	count(
		"found_1000",
		"Two hands weren't enough",
		"Bring 1,000,000 Marks worth out of one raid",
		1e6,
		function(record)
			return record.bestFound
		end
	),
	count("kinds_50", "Full pockets", "Bring 50 different things out of raids", 50, kinds),
	count("kinds_250", "Magpie", "Bring 250 different things out of raids", 250, kinds),
	count("kinds_750", "A museum of it", "Bring 750 different things out of raids", 750, kinds),
	count("hours_20", "Long shift", "Spend 20 hours in raids", 20, function(record)
		return record.seconds // 3600
	end),
	count("enemies_50", "Clearing up", "Kill 50 enemies", 50, enemies),
	count("enemies_500", "Quiet streets", "Kill 500 enemies", 500, enemies),
	count("players_10", "Not alone out here", "Kill 10 players", 10, players),
	count("players_100", "Feared", "Kill 100 players", 100, players),
	count("heads_50", "Steady hand", "Kill 50 with a shot to the head", 50, function(record)
		return record.heads
	end),
	count("far_30", "Long look", "Kill from 30 meters away", 30, function(record)
		return record.farthest
	end),
	count("far_45", "Through the mist", "Kill from 45 meters away", 45, function(record)
		return record.farthest
	end),
	count("raid_10", "Busy evening", "Kill 10 in one raid", 10, function(record)
		return record.bestKills
	end),
	count("boss_1", "Against the big ones", "Kill a boss", 1, bosses),
	count("boss_all", "Nobody left to fear", "Kill every boss once", #Record.BOSSES, bosses),
	count("runs_10", "One of them", "Finish 10 drifter runs", 10, function(record)
		return record.runs
	end),
	count("runs_50", "Nobody asks any more", "Finish 50 drifter runs", 50, function(record)
		return record.runs
	end),
	level(15, "Finding your feet"),
	level(25, "At home here"),
	level(40, "Old hand"),
	quests(20, "Somebody to rely on"),
	quests(60, "The whole story"),
	{
		id = "skill_25",
		name = "Practice",
		words = "Get any skill to level 25",
		goal = 25,
		now = function(progress)
			local best = 0
			for _, def in Skills.list do
				best = math.max(best, Skills.level(progress.skills, def.id))
			end
			return best
		end,
	},
} :: { Award }

-- Those that can be earned now.
function Awards.all(): { Award }
	local all: { Award } = {}
	for _, award in Awards.list do
		local kind = string.match(award.id, "^(.-)_")
		if (Features.quests or kind ~= "quests") and (Features.collection or kind ~= "kinds") then
			table.insert(all, award)
		end
	end
	return all
end

-- How far, never over the goal, and whether it's there.
function Awards.at(award: Award, progress: Quests.Progress): (number, boolean)
	local now = award.now(progress)
	return math.min(now, award.goal), now >= award.goal
end

export type Near = { award: Award, now: number, share: number }

-- What they are closest to, and how many they have. Of a row of the same kind (10
-- players, 100 players) only the next one; before the first step the order of the list.
function Awards.nearest(progress: Quests.Progress): ({ Near }, number)
	local open: { Near }, place: { [string]: number }, seen, got = {}, {}, {}, 0
	for i, award in Awards.all() do
		local now, done = Awards.at(award, progress)
		local kind = string.match(award.id, "^(.-)_") or award.id
		if done then
			got += 1
		elseif not seen[kind] then
			seen[kind], place[award.id] = true, i
			-- Everybody starts at level 1, that is no step yet.
			local from = if kind == "level" then 1 else 0
			table.insert(open, { award = award, now = now, share = (now - from) / (award.goal - from) })
		end
	end
	table.sort(open, function(a: Near, b: Near)
		return if a.share == b.share then place[a.award.id] < place[b.award.id] else a.share > b.share
	end)
	return open, got
end

function Awards.reached(progress: Quests.Progress): { [string]: boolean }
	local got = {}
	for _, award in Awards.all() do
		local _, done = Awards.at(award, progress)
		got[award.id] = done or nil
	end
	return got
end

return Awards
