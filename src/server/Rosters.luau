--!strict
-- The lists of who goes into which raid, shared by all servers of the game.
-- Lobby servers fill one raid together; the raid server reads who may come in.
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")

local Queue = require(game:GetService("ReplicatedStorage").Shared.Raid.Queue)
local Rules = require(game:GetService("ReplicatedStorage").Shared.Raid.Rules)

local Standing = require(game:GetService("ReplicatedStorage").Shared.Raid.Standing)

local Rosters = {}

local TRIES = 6 -- how many raids may be full before giving up
local YOUNG = 6 -- raids that have just left, to look for one that is nearly empty
local RUNNING = 60 -- raids remembered for drifters; the record must stay small

-- "open" points at the raid that is filling up now, "open_late" at the one at
-- the other time of day, and "open_new" and "open_new_late" at those for newcomers
-- among themselves; every raid has its own record. `before` are the ones of the same
-- kind that have just left, the youngest first.
type Left = { id: string, leavesAt: number }
type Pointer = { id: string, leavesAt: number, before: { Left }? }

local map: MemoryStoreHashMap? = nil

local function store(): MemoryStoreHashMap
	local found = map or MemoryStoreService:GetHashMap("Raids_1")
	map = found
	return found
end

-- The raids that have left so lately that somebody may still come.
local function young(old: Pointer?, now: number): { Left }
	local list: { Left } = {}
	if old then
		table.insert(list, { id = old.id, leavesAt = old.leavesAt })
		for _, one in old.before or {} do
			table.insert(list, one)
		end
	end
	for i = #list, 1, -1 do
		if i > YOUNG or now >= list[i].leavesAt + Rules.JOIN then
			table.remove(list, i)
		end
	end
	return list
end

-- Into one of those, unless a new raid is filling up right now. Yields.
local function follow(key: string, squad: Queue.Squad): Queue.Raid?
	local now = os.time()
	local old: Pointer? = store():GetAsync(key)
	if old and old.leavesAt - Rules.LOCK > now then
		return nil
	end
	for _, one in young(old, now) do
		local joined: Queue.Raid? = nil
		store():UpdateAsync(one.id, function(raid: Queue.Raid?)
			joined = if raid then Queue.follow(raid, squad, now) else nil
			return joined
		end, Rules.LENGTH + Rules.TICKET)
		if joined then
			return joined
		end
	end
	return nil
end

-- The raid these missed because their trip failed, or nil when it's over for them. Asked
-- for by name: one of a squad may be a newcomer alone and not with the others. Yields.
function Rosters.back(raid: string, squad: Queue.Squad): Queue.Raid?
	local ok, result = pcall(function(): Queue.Raid?
		local found: Queue.Raid? = store():GetAsync(raid)
		return if found then Queue.back(found, squad, os.time()) else nil
	end)
	if not ok then
		warn(`[Rosters] back: {result}`)
		return nil
	end
	return result
end

-- `new`: they only meet other newcomers (Newcomer.among), also in a raid that has left
-- already, where they go after it at once. Yields. Returns the raid they are in now,
-- or nil when it didn't work.
function Rosters.join(squad: Queue.Squad, late: boolean, new: boolean?): Queue.Raid?
	local mark = if new then true else nil
	local ok, result = pcall(function(): Queue.Raid?
		local key = `open{if new then "_new" else ""}{if late then "_late" else ""}`
		local running = follow(key, squad)
		if running then
			return running
		end
		local full: string? = nil
		for _ = 1, TRIES do
			local now = os.time()
			local fresh = Queue.new(HttpService:GenerateGUID(false), now, late, mark)
			local open: Pointer = { id = fresh.id, leavesAt = fresh.leavesAt }
			store():UpdateAsync(key, function(old: Pointer?)
				if old and old.id ~= full and old.leavesAt - Rules.LOCK > now then
					open = old
					return nil
				end
				open = { id = fresh.id, leavesAt = fresh.leavesAt, before = young(old, now) }
				return open
			end, Rules.GATHER + Rules.JOIN)
			local joined: Queue.Raid? = nil
			store():UpdateAsync(open.id, function(old: Queue.Raid?)
				joined = Queue.add(
					old or { id = open.id, leavesAt = open.leavesAt, squads = {}, late = late, new = mark },
					squad,
					now
				)
				return joined
			end, Rules.TICKET)
			if joined then
				return joined
			end
			full = open.id
		end
		return nil
	end)
	if not ok then
		warn(`[Rosters] join: {result}`)
		return nil
	end
	return result
end

-- A practice raid of their own. Yields, nil when it didn't work.
function Rosters.practice(squad: Queue.Squad, late: boolean): Queue.Raid?
	local raid = Queue.practice(HttpService:GenerateGUID(false), os.time(), late, squad)
	local ok, problem = pcall(function()
		store():SetAsync(raid.id, raid, Rules.TICKET)
	end)
	if not ok then
		warn(`[Rosters] practice: {problem}`)
		return nil
	end
	return raid
end

type Began = { id: string, endsAt: number }
type Running = { Began }

-- The raid has begun: from now on drifters can be sent into it, and it can go on in
-- another server. Yields, and tries again when it doesn't work.
function Rosters.running(raid: string, endsAt: number)
	for try = 1, TRIES do
		local ok, problem = pcall(function()
			store():UpdateAsync(raid, function(old: Queue.Raid?)
				if old then
					old.endsAt = endsAt
				end
				return old
			end, Rules.LENGTH + Rules.TICKET)
			store():UpdateAsync("running", function(old: Running?)
				local list: Running = { { id = raid, endsAt = endsAt } }
				for _, other in old or {} do
					local young = other.endsAt - Standing.LEFT > os.time()
					if young and other.id ~= raid and #list < RUNNING then
						table.insert(list, other)
					end
				end
				return list
			end, Rules.LENGTH)
		end)
		if ok then
			return
		end
		warn(`[Rosters] running: {problem}`)
		task.wait(2 * try)
	end
end

-- How many squads are still in this raid and who isn't any more, so that lobbies know
-- whether one more may come (Queue.follow). False when it didn't work.
function Rosters.standing(raid: string, squads: number, out: { number }): boolean
	local ok, problem = pcall(function()
		store():UpdateAsync(raid, function(old: Queue.Raid?)
			if old then
				old.standing, old.out = squads, out
			end
			return old
		end, Rules.LENGTH + Rules.TICKET)
	end)
	if not ok then
		warn(`[Rosters] standing: {problem}`)
	end
	return ok
end

-- Sends a drifter into a raid that is already going on, the youngest first.
-- Yields. Returns nil when there is none with room.
function Rosters.drift(squad: Queue.Squad): Queue.Raid?
	local ok, result = pcall(function(): Queue.Raid?
		local list: Running = store():GetAsync("running") or {}
		table.sort(list, function(a: Began, b: Began): boolean
			return a.endsAt > b.endsAt
		end)
		for i = 1, math.min(TRIES, #list) do
			local joined: Queue.Raid? = nil
			store():UpdateAsync(list[i].id, function(old: Queue.Raid?)
				joined = if old then Queue.drift(old, squad, os.time()) else nil
				return joined
			end, Rules.LENGTH + Rules.TICKET)
			if joined then
				return joined
			end
		end
		return nil
	end)
	if not ok then
		warn(`[Rosters] drift: {result}`)
		return nil
	end
	return result
end

-- Nobody comes back into this raid, or, with `id`, only that player doesn't.
function Rosters.over(raid: string, id: number?)
	local ok, problem = pcall(function()
		store():UpdateAsync(raid, function(old: Queue.Raid?)
			if old == nil then
				return nil
			elseif id then
				local fallen = old.fallen or {}
				table.insert(fallen, id)
				old.fallen = fallen
			else
				old.over = true
			end
			return old
		end, Rules.LENGTH + Rules.TICKET)
	end)
	if not ok then
		warn(`[Rosters] over: {problem}`)
	end
end

-- The server goes down with time left, and nobody in it can be hurt any more.
-- Only the soldiers in `waits` can still be gone back to (Queue.Raid). A server
-- that crashes writes nothing, so then nobody can.
function Rosters.close(raid: string, waits: { [string]: string })
	local ok, problem = pcall(function()
		store():UpdateAsync(raid, function(old: Queue.Raid?)
			if old then
				old.waits, old.server = waits, nil
			end
			return old
		end, Rules.LENGTH + Rules.TICKET)
	end)
	if not ok then
		warn(`[Rosters] close: {problem}`)
	end
end

-- Goes on with a raid whose server went down. Nil when there is nothing to go on
-- with, or when another server does already. Yields.
function Rosters.claim(raid: string): Queue.Raid?
	local mine: Queue.Raid? = nil
	local ok, problem = pcall(function()
		store():UpdateAsync(raid, function(old: Queue.Raid?)
			mine = nil
			if old == nil or old.over or old.waits == nil or (old.server and old.server ~= game.JobId) then
				return nil
			end
			old.server = game.JobId
			mine = old
			return old
		end, Rules.LENGTH + Rules.TICKET)
	end)
	if not ok then
		warn(`[Rosters] claim: {problem}`)
		return nil
	end
	return mine
end

-- Takes the squad this player is in out again. False when it's too late.
function Rosters.leave(raid: string, id: number): boolean
	local done = false
	local ok, problem = pcall(function()
		store():UpdateAsync(raid, function(old: Queue.Raid?)
			local new = if old then Queue.remove(old, id, os.time()) else nil
			done = new ~= nil
			return new
		end, Rules.TICKET)
	end)
	if not ok then
		warn(`[Rosters] leave: {problem}`)
		return false
	end
	return done
end

-- Nil when there is none, or when the lists couldn't be reached: then the second
-- one is false.
function Rosters.read(raid: string): (Queue.Raid?, boolean)
	local ok, result = pcall(function()
		return store():GetAsync(raid)
	end)
	if not ok then
		warn(`[Rosters] read: {result}`)
		return nil, false
	end
	return result, true
end

-- The same for somebody who depends on the answer: asks again until there is one.
function Rosters.find(raid: string): (Queue.Raid?, boolean)
	for try = 1, TRIES do
		local found, ok = Rosters.read(raid)
		if ok or try == TRIES then
			return found, ok
		end
		task.wait(try)
	end
	return nil, false
end

return Rosters
