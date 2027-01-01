--!strict
-- Who was in a squad with whom, kept outside of any server. The lobby closes when
-- its last player leaves for a raid, so nobody there could remember it: two friends
-- would come home as strangers, maybe into different lobbies.
-- Everybody has one record and only the server they are in writes it. Two people
-- are in a squad when each of them has the other on the list.
local MemoryStoreService = game:GetService("MemoryStoreService")

local Rules = require(game:GetService("ReplicatedStorage").Shared.Raid.Rules)

export type Record = {
	ids: { number }, -- the squad in its order, whoever leads first, themselves too
	name: string,
	soldier: string?,
	level: number?,
	server: string, -- the lobby they are in, "" on the way to a raid or in one
}

local Meets = {}

local KEEP = Rules.LENGTH + 60 * 60 -- seconds; longer than a lobby keeps a place, see Squads

local LONGEST = 3 -- seconds that somebody on the way home waits for an answer

local map: MemoryStoreHashMap? = nil

local function store(): MemoryStoreHashMap
	local found = map or MemoryStoreService:GetHashMap("Squads_1")
	map = found
	return found
end

local function try(what: string, action: () -> ()): boolean
	local ok, problem = pcall(action)
	if not ok then
		warn(`[Meets] {what}: {problem}`)
	end
	return ok
end

-- All of these yield, and say whether the memory could be reached.
function Meets.put(id: number, record: Record): boolean
	return try("put", function()
		store():SetAsync(`squad_{id}`, record, KEEP)
	end)
end

function Meets.forget(id: number): boolean
	return try("forget", function()
		store():RemoveAsync(`squad_{id}`)
	end)
end

function Meets.get(id: number): (Record?, boolean)
	local found: Record? = nil
	local ok = try("get", function()
		found = store():GetAsync(`squad_{id}`)
	end)
	return found, ok
end

-- The others who still have them on their list, by user id, and their own record.
function Meets.mates(id: number): ({ [number]: Record }, Record?, boolean)
	local mates: { [number]: Record } = {}
	local mine, ok = Meets.get(id)
	for _, other in if mine then mine.ids else {} do
		if other ~= id then
			local theirs, reached = Meets.get(other)
			ok = ok and reached
			if theirs and table.find(theirs.ids, id) then
				mates[other] = theirs
			end
		end
	end
	return mates, mine, ok
end

-- The lobby where somebody of their squad is already, the leader's first. Nil as
-- well when the memory takes too long: nobody is held up by it.
function Meets.home(id: number): string?
	local home: string?, done = nil, false
	task.spawn(function()
		local mates, mine = Meets.mates(id)
		for _, other in if mine then mine.ids else {} do
			local mate = mates[other]
			if mate and mate.server ~= "" then
				home = mate.server
				break
			end
		end
		done = true
	end)
	local till = os.clock() + LONGEST
	while not done and os.clock() < till do
		task.wait(0.1)
	end
	return home
end

return Meets
