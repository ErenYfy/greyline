--!strict
-- Injuries in the lobby: tells each player what they still have, and treats
-- them for Marks.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Home = require(ServerScriptService.Common.Home)
local Injuries = require(ReplicatedStorage.Shared.Health.Injuries)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Zones = require(ReplicatedStorage.Shared.Health.Zones)

local CareDesk = {}

local limit = RateLimiter.new(2, 4)

local function send(player: Player, data: Saves.Data)
	Net.event("Injuries"):FireClient(player, data.injuries, Home.help(player, "mend"))
end

-- After something that changes how fast they heal.
function CareDesk.send(player: Player)
	local data = Saves.data(player)
	if data then
		send(player, data)
	end
end

-- One part of the body, or all of them.
local function treat(player: Player, data: Saves.Data, zone: Zones.Zone?)
	local now = Injuries.now(data.injuries, os.time(), Home.help(player, "mend"))
	local price = Injuries.price(now, zone)
	if price == 0 then
		return
	elseif data.stash == nil or not Money.take(data.stash, price) then
		Progress.say(player, "You don't have enough Marks in your stash")
		return
	end
	if zone then
		data.injuries.parts[zone] = nil -- the others go on healing from when they were hurt
	else
		data.injuries = Injuries.new()
	end
	InventoryServer.lobby(player)
end

function CareDesk.start()
	Saves.onLoaded(send)
	Net.event("Injuries").OnServerEvent:Connect(function(player, zone: unknown)
		local data = Saves.data(player)
		local fine = zone == nil or type(zone) == "string" and Zones.name[zone :: any] ~= nil
		if data and fine and limit:allow(player, os.clock()) then
			treat(player, data, zone :: any)
			send(player, data)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return CareDesk
