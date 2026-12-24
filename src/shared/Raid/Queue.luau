--!strict
-- The list of who goes into a raid. Lobby servers share these records, so every
-- change is a plain function from the old record to the new one.
local Rules = require("./Rules")

export type Squad = {
	ids: { number }, -- user ids, the leader first
	home: string, -- the lobby server they came from, to go back to together
}

export type Raid = {
	id: string,
	leavesAt: number, -- Unix time
	squads: { Squad },
	late: boolean?, -- the other time of day, see Sky
}

local Queue = {}

function Queue.new(id: string, now: number, late: boolean?): Raid
	return { id = id, leavesAt = now + Rules.GATHER, squads = {}, late = late }
end

function Queue.players(raid: Raid): number
	local n = 0
	for _, squad in raid.squads do
		n += #squad.ids
	end
	return n
end

function Queue.full(raid: Raid): boolean
	return Queue.players(raid) >= Rules.PLAYERS or #raid.squads >= Rules.SQUADS
end

-- From here on the list doesn't change any more.
function Queue.locked(raid: Raid, now: number): boolean
	return Queue.full(raid) or now >= raid.leavesAt - Rules.LOCK
end

function Queue.leaving(raid: Raid, now: number): boolean
	return Queue.full(raid) or now >= raid.leavesAt
end

-- Which squad of the raid someone is in.
function Queue.squadOf(raid: Raid, id: number): number?
	for i, squad in raid.squads do
		if table.find(squad.ids, id) then
			return i
		end
	end
	return nil
end

-- The raid with this squad in it, or nil when they can't get in.
function Queue.add(raid: Raid, squad: Squad, now: number): Raid?
	if Queue.locked(raid, now) or Queue.players(raid) + #squad.ids > Rules.PLAYERS then
		return nil
	end
	for _, id in squad.ids do
		if Queue.squadOf(raid, id) then
			return nil
		end
	end
	local squads = table.clone(raid.squads)
	table.insert(squads, squad)
	return { id = raid.id, leavesAt = raid.leavesAt, squads = squads, late = raid.late }
end

-- The raid without the squad this player is in, or nil when it's too late.
function Queue.remove(raid: Raid, id: number, now: number): Raid?
	local index = Queue.squadOf(raid, id)
	if index == nil or Queue.locked(raid, now) then
		return nil
	end
	local squads = table.clone(raid.squads)
	table.remove(squads, index)
	return { id = raid.id, leavesAt = raid.leavesAt, squads = squads, late = raid.late }
end

return Queue
