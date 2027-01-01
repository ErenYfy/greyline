--!strict
-- Writes down by itself what a tester won't: see Shared/Notes. Both places use
-- it; what only a raid knows comes from RaidNotes. Everything stays inside
-- Roblox: once a minute the lines go into a data store of their own, one entry
-- for each server. tools/notes makes one page out of them.
local DataStoreService = game:GetService("DataStoreService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Net = require(ReplicatedStorage.Shared.Net)
local Notes = require(ReplicatedStorage.Shared.Notes)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Travel = require("./Travel")

local TestNotes = {}

local MINUTE = 60
-- A client sends at most one message in five seconds; the key comes on top.
local limit = RateLimiter.new(0.5, 10)

local book = Notes.new()
local on, friends, started = false, 0, 0
local names: { [string]: string } = {} -- what must not be in a line, and what is there instead
local who: { [Player]: string } = {}
local where: ((player: Player) -> string?)?

-- The same person is the same "friend" for as long as this server runs.
local function label(player: Player): string
	local known = who[player] or names[tostring(player.UserId)]
	if known == nil then
		if player.UserId == game.CreatorId then
			known = "owner"
		else
			friends += 1
			known = `friend {friends}`
		end
	end
	who[player] = known
	names[tostring(player.UserId)], names[player.Name], names[player.DisplayName] = known, known, known
	local soldier = player:GetAttribute("SoldierName")
	if type(soldier) == "string" then
		names[soldier] = known
	end
	return known
end

-- One line. `player` is who it is about, nil for the server itself.
function TestNotes.add(player: Player?, kind: string, text: string)
	if not on then
		return
	end
	for _, other in Players:GetPlayers() do
		label(other) -- a soldier may have got its name just now
	end
	local about = if player then label(player) else "server"
	Notes.add(book, os.time(), about, kind, Notes.clean(text, names))
end

-- Says where somebody is when they press the key.
function TestNotes.setWhere(how: (player: Player) -> string?)
	where = how
end

local function save(store: DataStore?)
	if store == nil or not book.changed then
		return
	end
	book.changed = false
	local lines = {}
	for _, line in book.lines do
		table.insert(lines, Notes.line(line))
	end
	local place = if ReplicatedFirst:GetAttribute("Place") == "raid" then "raid" else "hideout"
	local key = `{os.date("!%Y-%m-%d %H-%M-%S", started)} {place} {string.sub(game.JobId, 1, 4)}`
	local ok = pcall(function()
		store:SetAsync(key, { place = place, version = game.PlaceVersion, lost = book.lost, lines = lines })
	end)
	book.changed = book.changed or not ok
end

function TestNotes.start()
	if workspace:GetAttribute(Notes.SWITCH) ~= true then
		return
	end
	on, started = true, os.time()
	-- Without a published place there is no store; then the lines only stand in the log.
	local store: DataStore? = nil
	if game.PlaceId ~= 0 then
		local ok, found = pcall(function()
			return DataStoreService:GetDataStore(Notes.STORE)
		end)
		store = if ok then found else nil
	end

	LogService.MessageOut:Connect(function(text: string, kind: Enum.MessageType)
		if kind == Enum.MessageType.MessageError then
			TestNotes.add(nil, "error", text)
		elseif kind == Enum.MessageType.MessageWarning then
			TestNotes.add(nil, "warning", text)
		elseif string.sub(text, 1, 7) == "[Guard]" or string.sub(text, 1, 6) == "GLFEEL" then
			TestNotes.add(nil, "server", text)
		end
	end)
	Net.event("TestNote").OnServerEvent:Connect(function(player: Player, sent: unknown)
		if not limit:allow(player, os.clock()) then
			return
		end
		for _, one in Notes.take(sent) do
			local text = one.text
			if one.kind == "wrong" then
				local ok, place = pcall(where or function(): string?
					return nil
				end, player)
				text = `{if ok and place then place else "in the hideout"}, {text}`
			end
			TestNotes.add(player, one.kind, text)
		end
	end)
	-- The button in the lobby, to measure how long it takes from there.
	Net.event("LobbyAsk").OnServerEvent:Connect(function(player: Player, name: unknown)
		if name == "start" or name == "drift" or name == "stop" then
			TestNotes.add(player, "trip", if name == "stop" then "stops waiting" else "presses START")
		end
	end)
	Travel.onTrip(function(player, toRaid, try)
		local again = if try > 1 then `, try {try}` else ""
		TestNotes.add(player, "trip", `leaves for the {if toRaid then "raid" else "hideout"}{again}`)
	end)
	Travel.onFailed(function(player)
		TestNotes.add(player, "trip", "could not be moved, given up")
	end)
	local function came(player: Player)
		TestNotes.add(player, "trip", "is on this server")
	end
	Players.PlayerAdded:Connect(came)
	for _, player in Players:GetPlayers() do
		came(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		TestNotes.add(player, "trip", "has left this server")
		limit:forget(player)
		who[player] = nil
	end)

	local frames: { number } = {}
	RunService.Heartbeat:Connect(function(passed)
		table.insert(frames, passed)
	end)
	task.spawn(function()
		while true do
			task.wait(MINUTE)
			local speed = Notes.speed(frames)
			table.clear(frames)
			if speed and #Players:GetPlayers() > 0 then
				local memory = math.floor(Stats:GetTotalMemoryUsageMb())
				TestNotes.add(nil, "speed", `{speed}, {memory} MB, {#Players:GetPlayers()} players`)
			end
			save(store)
		end
	end)
	game:BindToClose(function()
		save(store)
	end)
end

return TestNotes
