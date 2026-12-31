--!strict
-- Gets models from the server when they are needed (server/Shelf). A name is
-- "shelf/id", like "Guns/ar556_sentry". There are no stand-ins on purpose: a
-- model the game doesn't have is a warning, and what needs it goes on without.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Shared = require(ReplicatedStorage.Shared.Models)

local Models = {}

local MOST = 40 -- names in one message
local AGAIN = 4 -- seconds before asking once more
local EVERY = 0.05 -- seconds between looks at what has come

type Wait = { names: { string }, act: () -> () }

local asked: { [string]: number } = {}
local missing: { [string]: boolean } = {}
local waits: { Wait } = {}
local ways: { [string]: { string } } = {} -- shelf and id of a name, asked for many times a second
local looked = 0
local running = false

Models.find = Shared.find
Models.shelf = Shared.shelf

local function here(name: string): boolean
	if missing[name] then
		return true
	end
	local way = ways[name]
	if way == nil then
		way = string.split(name, "/")
		ways[name] = way
	end
	return Shared.find(way[1], way[2]) ~= nil
end

-- Whether nothing has to be waited for. A model the game doesn't have counts.
function Models.here(names: { string }): boolean
	for _, name in names do
		if not here(name) then
			return false
		end
	end
	return true
end

function Models.missing(name: string): boolean
	return missing[name] == true
end

local function step()
	local now = os.clock()
	if now - looked < EVERY then
		return
	end
	looked = now
	local still: { Wait } = {}
	local ready: { Wait } = {}
	local ask: { string } = {}
	for _, wait in waits do
		local all = true
		for _, name in wait.names do
			if not here(name) then
				all = false
				if now - asked[name] >= AGAIN then
					asked[name] = now
					table.insert(ask, name)
				end
			end
		end
		table.insert(if all then ready else still, wait)
	end
	waits = still
	for i = 1, #ask, MOST do
		Net.event("Models"):FireServer(table.move(ask, i, math.min(i + MOST - 1, #ask), 1, {}))
	end
	for _, wait in ready do
		task.spawn(wait.act)
	end
end

-- Runs `act` when all of them are here, at once if they are already.
function Models.with(names: { string }, act: () -> ())
	if Models.here(names) then
		act()
		return
	end
	for _, name in names do
		asked[name] = asked[name] or -AGAIN
	end
	table.insert(waits, { names = names, act = act })
	if not running then
		running = true
		Net.event("Models").OnClientEvent:Connect(function(names: { string })
			for _, name in names do
				if not missing[name] then
					missing[name] = true
					warn(`[Models] {name} isn't in the game`)
				end
			end
		end)
		RunService.Heartbeat:Connect(function()
			if #waits > 0 then
				step()
			end
		end)
	end
end

-- Everything for a gun nobody looks at up close: the light models, and the full
-- ones where there is no light one.
function Models.light(id: string, item: Items.Item?, act: () -> ())
	local names = Pieces.needs(id, item, true)
	Models.with(names, function()
		local full = {}
		for _, name in names do
			if missing[name] then
				table.insert(full, (string.gsub(name, "Lite/", "/")))
			end
		end
		Models.with(full, act)
	end)
end

-- How many of them the game has and are here.
function Models.count(names: { string }): number
	local count = 0
	for _, name in names do
		count += if here(name) and not missing[name] then 1 else 0
	end
	return count
end

-- Of everything that was ever asked for: how much is here, and how much it was.
function Models.tally(): (number, number)
	local done, all = 0, 0
	for name in asked do
		all += 1
		done += if here(name) then 1 else 0
	end
	return done, all
end

return Models
