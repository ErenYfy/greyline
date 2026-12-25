--!nocheck
-- Runs in Studio as a temporary local plugin, never in the game. Makes every
-- look of the game once, a few at a time, so that Studio bundles its pictures
-- into a texture pack, and writes the looks with their packs into Studio's log.
-- Studio doesn't tell a plugin a pack's id, but the saved form of a look has it.
--
-- tools/upload/ids.py packs writes a copy with the looks in, packs-read reads
-- the log again. Use an empty place: opening the game's own place bundles all.

local LOOKS = {} --[[LOOKS]]

local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local SerializationService = game:GetService("SerializationService")
local ServerStorage = game:GetService("ServerStorage")

local AT_ONCE = 10 -- looks in one go
local LONGEST = 800 -- characters in one line of the log
local SETTLE = 20 -- seconds a pack gets before it is read
local QUICKEST, SLOWEST = 8, 120 -- seconds between two goes

local LETTERS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

local function base64(data: buffer): string
	local out = {}
	for at = 0, buffer.len(data) - 1, 3 do
		local n = 0
		for i = 0, 2 do
			n = n * 256 + (if at + i < buffer.len(data) then buffer.readu8(data, at + i) else 0)
		end
		for i = 3, 0, -1 do
			local letter = n // 64 ^ i % 64 + 1
			local there = at + (3 - i) <= buffer.len(data)
			table.insert(out, if there then string.sub(LETTERS, letter, letter) else "=")
		end
	end
	return table.concat(out)
end

if #ServerStorage:GetChildren() > 0 then
	print("GLPACK stopped: this isn't an empty place")
	return
end

local folder = Instance.new("Folder")
folder.Name = "Looks"
folder.Parent = ServerStorage

-- Studio says in its log when Roblox takes no more for now.
local refused = 0
LogService.MessageOut:Connect(function(message)
	if
		string.find(message, "TexturePack")
		and (string.find(message, "429") or string.find(message, "Failed"))
	then
		refused += 1
	end
end)

local function make(key: string, look)
	local made = Instance.new(look.class)
	made.Name = key
	for map, id in look.maps do
		made[map] = id
	end
	if look.clear then
		made.AlphaMode = Enum.AlphaMode.Transparency
	end
	if look.class == "SurfaceAppearance" then
		local part = Instance.new("MeshPart")
		part.Name = key
		made.Parent = part
		part.Parent = folder
	else
		made.Parent = folder
	end
	return made
end

local go = 0
local function tell(looks)
	local ok, data = pcall(SerializationService.SerializeInstancesAsync, SerializationService, looks)
	if not ok then
		print(`GLPACK problem: {data}`)
		return
	end
	go += 1
	local text = base64(data)
	local pieces = math.ceil(#text / LONGEST)
	for i = 1, pieces do
		local row =
			{ go = go, piece = i, of = pieces, data = string.sub(text, (i - 1) * LONGEST + 1, i * LONGEST) }
		print(`GLPACK {HttpService:JSONEncode(row)}`)
	end
end

local waiting = {}
for key in LOOKS do
	table.insert(waiting, key)
end
table.sort(waiting)

local all, pause, done = {}, 15, 0
while #waiting > 0 do
	local before, now = refused, {}
	for _ = 1, math.min(AT_ONCE, #waiting) do
		local key = table.remove(waiting)
		table.insert(now, make(key, LOOKS[key]))
	end
	task.wait(pause)
	table.move(now, 1, #now, #all + 1, all)
	done += #now
	if refused > before then
		pause = math.min(pause * 2, SLOWEST)
	else
		pause = math.max(pause * 0.95, QUICKEST)
	end
	task.delay(SETTLE, tell, now)
	print(`GLPACK made {done}, {#waiting} left, {refused} refused, {math.round(pause)} s`)
end
-- Some come late, so everything is told once more.
task.wait(60)
for i = 1, #all, 50 do
	tell(table.move(all, i, math.min(i + 49, #all), 1, {}))
	task.wait(0.2)
end
print("GLPACK done")
