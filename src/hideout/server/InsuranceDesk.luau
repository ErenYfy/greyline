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

local KINDS = 100 -- of things insured at once, as many as server/Guard lets through

local limit = RateLimiter.new(4, 8)

-- Item ids, as a client sends them.
local function isList(ids: any): boolean
	if type(ids) ~= "table" or #ids > KINDS then
		return false
	end
	for _, id in ids do
		if not Validate.string(id, 64) then
			return false
		end
	end
	return true
end

local function insure(player: Player, data: Saves.Data, ids: any): string?
	if not (ids == nil or isList(ids)) then
		return nil
	elseif data.person == nil or data.stash == nil then
		return "Your gear is still loading"
	end
	local list, price = Insurance.open(data.person, player.UserId, ids)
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

local function collect(_: Player, data: Saves.Data, id: any): string?
	if data.stash == nil or not Validate.string(id, 64) then
		return "This parcel isn't here"
	end
	local left = Parcels.collect(data.parcels, id, data.stash, os.time(), Saves.newUid, data.unknown)
	if left == nil then
		return "This parcel isn't here"
	end
	return if left > 0 then `Make room in your stash, {left} more to collect` else nil
end

type Action = (player: Player, data: Saves.Data, what: any) -> string?

local actions: { [string]: Action } = { insure = insure, collect = collect }

function InsuranceDesk.start()
	Net.event("InsuranceAsk").OnServerEvent:Connect(function(player: Player, name: unknown, what: any)
		local action = if type(name) == "string" then actions[name] else nil
		local data = Saves.data(player)
		if action == nil or data == nil then
			return
		elseif not limit:allow(player, os.clock()) then
			return
		end
		local why = action(player, data, what)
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
