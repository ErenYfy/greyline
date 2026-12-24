--!strict
-- Insuring gear and collecting parcels, in the lobby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Insurance = require(ReplicatedStorage.Shared.Economy.Insurance)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Money = require(ReplicatedStorage.Shared.Economy.Money)
local Net = require(ReplicatedStorage.Shared.Net)
local Parcels = require(ReplicatedStorage.Shared.Economy.Parcels)
local Post = require(ServerScriptService.Common.Post)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local InsuranceDesk = {}

local limit = RateLimiter.new(4, 8)

local function insure(player: Player, data: Saves.Data, id: string?): string?
	if data.person == nil or data.stash == nil then
		return "Your gear is still loading"
	end
	local list, price = Insurance.open(data.person, player.UserId, id)
	if #list == 0 then
		return "There is nothing to insure"
	elseif not Money.take(data.stash, price) then
		return "You don't have enough Marks in your stash"
	end
	for _, item in list do
		item.insured = player.UserId
	end
	return nil
end

local function collect(_: Player, data: Saves.Data, id: string?): string?
	if data.stash == nil or id == nil then
		return "This parcel isn't here"
	end
	local left = Parcels.collect(data.parcels, id, data.stash, os.time(), Saves.newUid)
	if left == nil then
		return "This parcel isn't here"
	end
	return if left > 0 then `Make room in your stash, {left} more to collect` else nil
end

type Action = (player: Player, data: Saves.Data, id: string?) -> string?

local actions: { [string]: Action } = { insure = insure, collect = collect }

function InsuranceDesk.start()
	Net.event("InsuranceAsk").OnServerEvent:Connect(function(player: Player, name: unknown, id: unknown)
		local action = if type(name) == "string" then actions[name] else nil
		local data = Saves.data(player)
		if action == nil or data == nil or not (id == nil or Validate.string(id, 64)) then
			return
		elseif not limit:allow(player, os.clock()) then
			return
		end
		local why = action(player, data, id :: string?)
		if why then
			Progress.say(player, why)
		end
		InventoryServer.lobby(player)
		Post.send(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return InsuranceDesk
