--!strict
-- Phase 1 matchmaking: players who press Deploy within a short window on this
-- hideout server go into the same new reserved raid server.
-- Cross-server queues and squads come in Phase 7.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TeleportService = game:GetService("TeleportService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local PlayerData = require(ServerScriptService.Common.PlayerData)

local GATHER_SECONDS = 10

local Matchmaker = {}

local queue: { Player } = {}
local gathering = false

local function launch()
	local group: { Player } = {}
	for _, player in queue do
		if player.Parent == Players and #group < Config.Raid.MaxPlayers then
			table.insert(group, player)
		end
	end
	table.clear(queue)
	gathering = false
	if #group == 0 then
		return
	end

	local mapId = "Raid_Halvard"
	for _, player in group do
		local data = PlayerData.get(player)
		if data ~= nil then
			data.activeRaid = mapId
			data.stats.raids += 1
		end
	end

	local ok, err = pcall(function()
		local code = TeleportService:ReserveServer(Config.PlaceIds.Raid_Halvard)
		local options = Instance.new("TeleportOptions")
		-- Writable at runtime; the type definitions mark it read-only.
		local writable: any = options
		writable.ReservedServerAccessCode = code
		TeleportService:TeleportAsync(Config.PlaceIds.Raid_Halvard, group, options)
	end)
	if not ok then
		warn(`[Matchmaker] teleport failed: {err}`)
		for _, player in group do
			local data = PlayerData.get(player)
			if data ~= nil then
				data.activeRaid = nil
				data.stats.raids -= 1
			end
			Net.fireClient("Notify", player, "Deploy failed. Try again.")
		end
	end
end

-- Returns (ok, message).
function Matchmaker.enqueue(player: Player): (boolean, string?)
	if Config.PlaceIds.Raid_Halvard == 0 then
		return false, "The raid place is not published yet. Open raid.project.json in Studio to test raids."
	end
	if table.find(queue, player) then
		return true, "Already deploying."
	end
	table.insert(queue, player)
	if not gathering then
		gathering = true
		task.delay(GATHER_SECONDS, launch)
	end
	return true, `Deploying to Halvard in {GATHER_SECONDS} seconds...`
end

function Matchmaker.start()
	Players.PlayerRemoving:Connect(function(player)
		local i = table.find(queue, player)
		if i then
			table.remove(queue, i)
		end
	end)
	TeleportService.TeleportInitFailed:Connect(function(player: Player)
		local data = PlayerData.get(player)
		if data ~= nil and data.activeRaid ~= nil then
			data.activeRaid = nil
			data.stats.raids -= 1
		end
		Net.fireClient("Notify", player, "Deploy failed. Try again.")
	end)
end

return Matchmaker
