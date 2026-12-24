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

local function treat(player: Player, data: Saves.Data)
	local price = Injuries.price(Injuries.now(data.injuries, os.time(), Home.help(player, "mend")))
	if price == 0 then
		return
	elseif data.stash == nil or not Money.take(data.stash, price) then
		Progress.say(player, "You don't have enough Marks in your stash")
		return
	end
	data.injuries = Injuries.new()
	InventoryServer.lobby(player)
end

function CareDesk.start()
	Saves.onLoaded(send)
	Net.event("Injuries").OnServerEvent:Connect(function(player)
		local data = Saves.data(player)
		if data and limit:allow(player, os.clock()) then
			treat(player, data)
			send(player, data)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return CareDesk
