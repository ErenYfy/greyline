--!strict
-- Keeps the record boards: writes down what everyone who comes through the lobby
-- has reached, and reads the best ones now and then.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Boards = require(ReplicatedStorage.Shared.Progress.Boards)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)

type Entry = { id: number, value: number }

local BoardDesk = {}

local EVERY = 180 -- seconds between two looks at the stores
local DOUBT = 100 -- whoever ever looked this much like a cheater isn't written down

local top: { [string]: { Entry } } = {}
local names: { [number]: string } = {}
local limit = RateLimiter.new(2, 4)

local function store(id: string): OrderedDataStore?
	if RunService:IsStudio() and game.PlaceId == 0 then
		return nil -- a place that was never published has none
	end
	local ok, found = pcall(function()
		return DataStoreService:GetOrderedDataStore(`Board_1_{id}`)
	end)
	return if ok then found else nil
end

local function nameOf(id: number): string
	local known = names[id]
	if known then
		return known
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(id)
	end)
	if ok then
		names[id] = name
	end
	return if ok then name else "Somebody"
end

local function read()
	for _, board in Boards.list do
		local from = store(board.id)
		if from == nil then
			continue
		end
		local ok, found = pcall(function()
			return from:GetSortedAsync(false, Boards.ROWS):GetCurrentPage()
		end)
		if ok then
			local list: { Entry } = {}
			for _, one in found do
				local id = tonumber(one.key)
				if id then
					table.insert(list, { id = id, value = one.value })
					nameOf(id)
				end
			end
			top[board.id] = list
		else
			warn(`[Boards] reading {board.id}: {found}`)
		end
	end
end

local function write(player: Player, data: Saves.Data)
	if data.watch.worst >= DOUBT then
		return
	end
	for _, board in Boards.list do
		local to, value = store(board.id), board.value(data.progress)
		if to and value > 0 then
			local ok, problem = pcall(function()
				to:SetAsync(tostring(player.UserId), value)
			end)
			if not ok then
				warn(`[Boards] writing {board.id}: {problem}`)
			end
		end
	end
end

local function send(player: Player)
	local rows: { [string]: { Boards.Row } } = {}
	for id, list in top do
		rows[id] = {}
		for _, one in list do
			table.insert(rows[id], {
				name = names[one.id] or "Somebody",
				value = one.value,
				me = if one.id == player.UserId then true else nil,
			})
		end
	end
	Net.event("Boards"):FireClient(player, rows)
end

function BoardDesk.start()
	Saves.onLoaded(function(player, data)
		names[player.UserId] = player.Name
		write(player, data)
	end)
	Net.event("Boards").OnServerEvent:Connect(function(player)
		if limit:allow(player, os.clock()) then
			send(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
	task.spawn(function()
		while true do
			read()
			task.wait(EVERY)
		end
	end)
end

return BoardDesk
