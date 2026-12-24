--!strict
-- Moves players between the lobby and a raid, and tries again when Roblox
-- doesn't manage at once. What travels along is only the raid's id; everything
-- else is in the saves and in Rosters.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Places = require(ReplicatedStorage.Shared.Raid.Places)

local Travel = {}

local TRIES = 5
local WAIT = 2 -- seconds before the second try; longer each time

type Trip = { place: number, raid: string?, server: string?, tries: number }

local trips: { [Player]: Trip } = {}
local failed: { (player: Player) -> () } = {}

-- False in Studio and before publishing: nobody can travel there.
function Travel.possible(): boolean
	return not RunService:IsStudio() and Places.lobby ~= 0 and Places.raid ~= 0
end

-- Called with a player who couldn't be moved after several tries.
function Travel.onFailed(listener: (player: Player) -> ())
	table.insert(failed, listener)
end

local go: (players: { Player }) -> ()

local function again(player: Player)
	local trip = trips[player]
	if trip == nil then
		return
	end
	trip.tries += 1
	if trip.tries > TRIES then
		trips[player] = nil
		for _, listener in failed do
			task.spawn(listener, player)
		end
		return
	end
	trip.server = nil -- it may be full or gone; any lobby will do
	task.delay(WAIT * (trip.tries - 1), function()
		if player.Parent and trips[player] == trip then
			go({ player })
		end
	end)
end

-- All of them have the same trip.
function go(players: { Player })
	local trip = trips[players[1]]
	local options = Instance.new("TeleportOptions")
	if trip.raid then
		options.ReservedServerId = trip.raid
		options:SetTeleportData({ raid = trip.raid })
	elseif trip.server then
		options.ServerInstanceId = trip.server
	end
	local ok, problem = pcall(function()
		TeleportService:TeleportAsync(trip.place, players, options)
	end)
	if not ok then
		warn(`[Travel] {problem}`)
		for _, player in players do
			again(player)
		end
	end
end

local function send(players: { Player }, place: number, raid: string?, server: string?)
	local ready: { Player } = {}
	for _, player in players do
		if player.Parent and trips[player] == nil then
			trips[player] = { place = place, raid = raid, server = server, tries = 1 }
			table.insert(ready, player)
		end
	end
	if #ready > 0 then
		go(ready)
	end
end

function Travel.toRaid(players: { Player }, raid: string)
	send(players, Places.raid, raid, nil)
end

-- `server` is the lobby they came from, so that squads meet again.
function Travel.toLobby(player: Player, server: string?)
	send({ player }, Places.lobby, nil, if server ~= "" then server else nil)
end

-- The raid someone says they belong to. Rosters knows whether that's true.
function Travel.ticket(player: Player): string?
	local data: any = player:GetJoinData().TeleportData
	local raid = if type(data) == "table" then data.raid else nil
	return if type(raid) == "string" and #raid <= 50 then raid else nil
end

function Travel.start()
	TeleportService.TeleportInitFailed:Connect(
		function(player: Player, _: Enum.TeleportResult, problem: string)
			warn(`[Travel] {problem}`)
			again(player)
		end
	)
	Players.PlayerRemoving:Connect(function(player)
		trips[player] = nil
	end)
end

return Travel
