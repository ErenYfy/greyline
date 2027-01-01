--!strict
-- What somebody has done in all their raids: counts, bests and the last few.
-- Drifter runs are only counted, because their gear and their kills aren't
-- really theirs.
local Record = {}

export type Outcome = "extracted" | "died" | "missing"

export type Thing = { id: string, look: string? } -- `look`: what a gun has on it (Gunsmith/Written)
export type Raid = {
	outcome: Outcome,
	exit: string?, -- name of the way out
	time: number, -- seconds
	kills: number, -- enemies and players
	found: number, -- Marks
	through: boolean?, -- out too early to count as survived (Raid/Kills)
	things: { Thing }?, -- the best they brought, only of the newest raid (Hideout/Homecoming)
}

-- Saved with the player.
export type State = {
	raids: number,
	outs: number,
	missing: number, -- ran out of time
	through: number?, -- only ran through; not in old saves
	seconds: number, -- in raids
	kills: { [string]: number }, -- by who, see Quests.who
	guns: { [string]: number }?, -- kills with each gun, by item id; not in old saves
	kinds: number?, -- of things brought out, see Progress/Collection; not in old saves
	heads: number,
	streak: number, -- raids survived in a row, up to now
	runs: number, -- as a drifter
	-- The best so far.
	bestStreak: number,
	bestFound: number,
	bestKills: number,
	farthest: number, -- metres, a kill with a gun
	last: { Raid }, -- newest first
}

Record.LAST = 10
Record.STUDS = 3.57 -- in a metre, as on the map
Record.BOSSES = { "foreman", "dispatcher", "nils", "arvid", "ferryman", "undertaker" }

function Record.new(): State
	return {
		raids = 0,
		outs = 0,
		missing = 0,
		seconds = 0,
		kills = {},
		guns = {},
		heads = 0,
		streak = 0,
		runs = 0,
		bestStreak = 0,
		bestFound = 0,
		bestKills = 0,
		farthest = 0,
		last = {},
	}
end

-- `studs` is how far away they stood and `gun` what they were shot with, only for
-- a shot.
function Record.kill(state: State, who: string, head: boolean, studs: number?, gun: string?)
	state.kills[who] = (state.kills[who] or 0) + 1
	state.heads += if head then 1 else 0
	if gun then
		local guns = state.guns or {}
		guns[gun] = (guns[gun] or 0) + 1
		state.guns = guns
	end
	if studs then
		state.farthest = math.max(state.farthest, math.floor(studs / Record.STUDS))
	end
end

function Record.raid(state: State, raid: Raid)
	state.raids += 1
	state.seconds += math.floor(raid.time)
	state.bestKills = math.max(state.bestKills, raid.kills)
	if raid.outcome == "extracted" and raid.through then
		-- Neither survived nor lost: the row goes on as it was.
		state.through = (state.through or 0) + 1
	elseif raid.outcome == "extracted" then
		state.outs += 1
		state.streak += 1
		state.bestStreak = math.max(state.bestStreak, state.streak)
		state.bestFound = math.max(state.bestFound, math.floor(raid.found))
	else
		state.streak = 0
		state.missing += if raid.outcome == "missing" then 1 else 0
	end
	if state.last[1] then
		state.last[1].things = nil
	end
	table.insert(state.last, 1, raid)
	state.last[Record.LAST + 1] = nil
end

function Record.killed(state: State): (number, number)
	local all = 0
	for _, count in state.kills do
		all += count
	end
	local players = state.kills.player or 0
	return all - players, players
end

return Record
