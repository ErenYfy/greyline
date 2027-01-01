--!strict
-- The list of who goes into a raid. Lobby servers share these records, so every
-- change is a plain function from the old record to the new one.
local Rules = require("./Rules")
local Standing = require("./Standing")

export type Squad = {
	ids: { number }, -- user ids, the leader first
	names: { string }?, -- theirs, in the same order, for who waits for them
	home: string, -- the lobby server they came from, to go back to together; "" when it closed behind them
	drifter: boolean?, -- one player on a drifter run; takes no squad's place
}

export type Raid = {
	id: string,
	leavesAt: number, -- Unix time
	squads: { Squad },
	late: boolean?, -- the other time of day, see Sky
	practice: boolean?, -- one squad and nobody else; nothing in it counts (Saves.rehearse)
	new: boolean?, -- only squads of newcomers (Newcomer.among); no client hears of it
	endsAt: number?, -- once it runs: Unix time
	over: boolean?, -- its server is gone, or its time was up
	-- Everybody was gone and its server went down with time left: the soldiers that
	-- still stand, by user id, with the id of the loss in that player's save.
	waits: { [string]: string }?,
	server: string?, -- the new server that goes on with it, while it is up
	fallen: { number }?, -- user ids killed while their connection was gone
	-- From the raid's server while it is young: how many squads are still in it, and
	-- the user ids it is over for.
	standing: number?,
	out: { number }?,
}

local Queue = {}

function Queue.new(id: string, now: number, late: boolean?, new: boolean?): Raid
	return { id = id, leavesAt = now + Rules.GATHER, squads = {}, late = late, new = new }
end

-- One squad alone against what lives there. It leaves as soon as the record is read.
function Queue.practice(id: string, now: number, late: boolean?, squad: Squad): Raid
	return { id = id, leavesAt = now + Rules.PRACTICE, squads = { squad }, late = late, practice = true }
end

function Queue.players(raid: Raid): number
	local n = 0
	for _, squad in raid.squads do
		n += #squad.ids
	end
	return n
end

-- Players and squads that aren't on a drifter run.
function Queue.soldiers(raid: Raid): (number, number)
	local players, squads = 0, 0
	for _, squad in raid.squads do
		if not squad.drifter then
			players += #squad.ids
			squads += 1
		end
	end
	return players, squads
end

function Queue.full(raid: Raid): boolean
	local players, squads = Queue.soldiers(raid)
	return players >= Rules.PLAYERS or squads >= Rules.SQUADS
end

local function with(raid: Raid, squad: Squad): Raid?
	local drifters = 0
	for _, other in raid.squads do
		drifters += if other.drifter then 1 else 0
	end
	if squad.drifter and drifters >= Standing.PLAYERS then
		return nil
	end
	for _, id in squad.ids do
		if Queue.squadOf(raid, id) then
			return nil
		end
	end
	local new = table.clone(raid)
	new.squads = table.clone(raid.squads)
	table.insert(new.squads, squad)
	return new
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
	if raid.practice or Queue.locked(raid, now) then
		return nil
	elseif not squad.drifter and Queue.soldiers(raid) + #squad.ids > Rules.PLAYERS then
		return nil
	end
	return with(raid, squad)
end

-- Back to the others for a squad or a part of it whose trip failed, while the raid runs
-- without them: they have a place in it, whoever else may come.
function Queue.back(raid: Raid, squad: Squad, now: number): Raid?
	local mine = Queue.squadOf(raid, squad.ids[1])
	if mine == nil or raid.endsAt == nil or raid.over or raid.waits or now >= raid.leavesAt + Rules.JOIN then
		return nil
	end
	for _, id in squad.ids do
		if Queue.squadOf(raid, id) ~= mine or table.find(raid.out or {}, id) then
			return nil
		end
	end
	return raid
end

-- Into a raid that has left, as long as it is young and only one squad is in it: with
-- few people online they would hardly ever meet otherwise. Whoever fights already
-- gets nobody new behind them.
function Queue.follow(raid: Raid, squad: Squad, now: number): Raid?
	local players, squads = Queue.soldiers(raid)
	if raid.practice or raid.over or raid.waits or squad.drifter or now >= raid.leavesAt + Rules.JOIN then
		return nil
	end
	if Queue.squadOf(raid, squad.ids[1]) and raid.endsAt then
		return Queue.back(raid, squad, now)
	elseif
		raid.practice
		or (raid.standing or squads) ~= 1
		or squads >= Rules.SQUADS
		or players + #squad.ids > Rules.PLAYERS
	then
		return nil
	end
	local new = with(raid, squad)
	if new then
		new.standing = 2
	end
	return new
end

-- A drifter run into a raid that is already going on.
function Queue.drift(raid: Raid, squad: Squad, now: number): Raid?
	if
		raid.practice
		or raid.over
		or raid.waits
		or raid.endsAt == nil
		or raid.endsAt - now < Standing.LEFT
	then
		return nil
	end
	return with(raid, squad)
end

-- Why nobody can go back to their soldier in this raid, or nil when they can.
-- `loss` is what their save calls the time they lost the connection.
function Queue.lost(raid: Raid, id: number, loss: string?): string?
	if raid.fallen and table.find(raid.fallen, id) then
		return "Your soldier was killed while you were gone"
	elseif raid.over or (loss and raid.waits and raid.server == nil and raid.waits[tostring(id)] ~= loss) then
		return "The raid ended while you were gone. Your soldier didn't get out"
	end
	return nil
end

-- The raid without the squad this player is in, or nil when it's too late.
function Queue.remove(raid: Raid, id: number, now: number): Raid?
	local index = Queue.squadOf(raid, id)
	if index == nil or Queue.locked(raid, now) then
		return nil
	end
	local squads = table.clone(raid.squads)
	table.remove(squads, index)
	return {
		id = raid.id,
		leavesAt = raid.leavesAt,
		squads = squads,
		late = raid.late,
		practice = raid.practice,
		new = raid.new,
	}
end

return Queue
