--!strict
-- A second place for somebody's last save, for when Roblox's data stores don't
-- answer and this server is about to go down with what only it knows. It is in
-- the memory stores, which are another system of Roblox.
--
-- It counts only for the very next time the save is opened (ProfileStore's
-- SessionLoadCount). Once another server has had the save in between, things may
-- have changed hands, and bringing this one back would double them.
local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")

local Spare = {}

local KEEP = 7 * 24 * 3600 -- seconds
local TRIES = 3
local PART = 25_000 -- characters; one entry there may have 32 KB, and a full stash is more

-- One save is in several entries, all with the same count.
type Kept = { count: number, parts: number, text: string }

local map: MemoryStoreHashMap? = nil

local function store(): MemoryStoreHashMap
	local found = map or MemoryStoreService:GetHashMap("LastSaves_1")
	map = found
	return found
end

local function write(key: string, kept: Kept): boolean
	for try = 1, TRIES do
		local ok, problem = pcall(function()
			store():UpdateAsync(key, function(old: Kept?)
				return if old and old.count > kept.count then nil else kept
			end, KEEP)
		end)
		if ok then
			return true
		end
		warn(`[Spare] {problem}`)
		task.wait(try)
	end
	return false
end

-- `count` is the session the data is from. Yields.
function Spare.put(id: number, count: number, data: any)
	local text = HttpService:JSONEncode(data)
	local parts = math.ceil(#text / PART)
	for i = 1, parts do
		local piece = string.sub(text, (i - 1) * PART + 1, i * PART)
		if not write(`{id}_{i}`, { count = count, parts = parts, text = piece }) then
			return
		end
	end
end

-- What the session before `count` couldn't store, or nil. Yields.
function Spare.take(id: number, count: number): any
	local ok, found: any = pcall(function()
		local text, i, parts = "", 1, 1
		while i <= parts do
			local kept: Kept? = store():GetAsync(`{id}_{i}`)
			if kept == nil or kept.count ~= count - 1 then
				return nil
			end
			text ..= kept.text
			i, parts = i + 1, kept.parts
		end
		return HttpService:JSONDecode(text)
	end)
	if not ok then
		warn(`[Spare] {found}`)
		return nil
	end
	return found
end

return Spare
