--!strict
-- Moves players between the lobby and a raid, and tries again when Roblox
-- doesn't manage at once. What travels along is only the raid's id; everything
-- else is in the saves and in Rosters.
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Meets = require("./Meets")
local Places = require(ReplicatedStorage.Shared.Raid.Places)

local Travel = {}

local TRIES = 5
local WAIT = 2 -- seconds before the second try; longer each time

type Trip = { place: number, raid: string?, server: string?, visit: number?, tries: number }

local trips: { [Player]: Trip } = {}
local failed: { (player: Player) -> () } = {}

local function find(): { lobby: number, raid: number }?
	if RunService:IsStudio() or game.PlaceId == 0 then
		return nil
	end
	for try = 1, TRIES do
		local ok, found = pcall(function()
			local pages, all = AssetService:GetGamePlacesAsync() :: StandardPages, {}
			while true do
				for _, place in pages:GetCurrentPage() do
					table.insert(all, place)
				end
				if pages.IsFinished then
					return all
				end
				pages:AdvanceToNextPageAsync()
			end
		end)
		if ok then
			local places = Places.pick(found)
			if places == nil then
				warn('[Travel] the game needs two places, one of them with "raid" in its name')
			end
			return places
		end
		warn(`[Travel] {found}`)
		task.wait(WAIT * try)
	end
	return nil
end

-- Asked once, before anything on the server starts.
local places = find()

-- False in Studio and before both places are published: nobody can travel there.
function Travel.possible(): boolean
	return places ~= nil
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
	if trip.tries > TRIES or trip.visit then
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
		if trip.visit then
			options:SetTeleportData({ visit = trip.visit })
		end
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
	assert(places, "there is no raid place")
	send(players, places.raid, raid, nil)
end

-- `server` is the lobby they came from, so that squads meet again. That one closed if
-- nobody stayed there; then it is where the first of them came home to. Yields.
function Travel.toLobby(player: Player, server: string?)
	assert(places, "there is no lobby place")
	local home = Meets.home(player.UserId) or server
	send({ player }, places.lobby, nil, if home ~= "" then home else nil)
end

-- From this lobby into another one, where somebody of their squad is.
function Travel.toServer(player: Player, server: string)
	assert(places, "there is no lobby place")
	send({ player }, places.lobby, nil, server)
end

-- Into the lobby where this friend is now. Only there makes sense, so it isn't tried
-- again elsewhere. Says why it can't be done. Yields.
function Travel.toFriend(player: Player, friend: number): string?
	assert(places, "there is no lobby place")
	local ok, here, _, place, server = pcall(function()
		return TeleportService:GetPlayerPlaceInstanceAsync(friend)
	end)
	if not ok or type(server) ~= "string" or server == "" then
		return "They aren't playing any more"
	elseif here or server == game.JobId then
		return "They are here already"
	elseif place ~= places.lobby then
		return "They are in a raid now"
	elseif player.Parent and trips[player] == nil then
		trips[player] = { place = places.lobby, server = server, visit = friend, tries = 1 }
		go({ player })
	end
	return nil
end

-- The friend someone says they came for.
function Travel.visits(player: Player): number?
	local data: any = player:GetJoinData().TeleportData
	local friend = if type(data) == "table" then data.visit else nil
	return if type(friend) == "number" and friend % 1 == 0 then friend else nil
end

-- The place the raids are in, once there is one.
function Travel.raids(): number?
	return places and places.raid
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
