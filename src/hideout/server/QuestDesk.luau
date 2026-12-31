--!strict
-- Taking quests, handing things in and getting the reward, in the lobby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Home = require(ServerScriptService.Common.Home)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require(ServerScriptService.Common.Progress)
local Quests = require(ReplicatedStorage.Shared.Progress.Quests)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local QuestDesk = {}

local limit = RateLimiter.new(4, 8)
local trustListeners: { (player: Player, trader: Quests.Trader, amount: number) -> () } = {}

-- Runs when a finished quest earns trust with a trader.
function QuestDesk.onTrust(listener: (player: Player, trader: Quests.Trader, amount: number) -> ())
	table.insert(trustListeners, listener)
end

local actions: { [string]: (player: Player, id: string, data: Saves.Data, uid: string?) -> string? } = {
	take = function(_, id, data)
		return if Quests.take(data.progress, id, os.time()) then nil else "This quest can't be taken now"
	end,
	give = function(player, id, data, uid)
		if data.stash == nil or Quests.give(data.progress, id, data.stash, uid) == 0 then
			return "Nothing in your stash that fits"
		end
		InventoryServer.lobby(player) -- shows the stash as it is now
		return nil
	end,
	finish = function(player, id, data)
		local quest = Quests.get(id)
		if data.stash == nil or quest == nil then
			return "This quest isn't finished"
		end
		local why: string? = nil
		Progress.changed(player, function(progress)
			why = Quests.finish(progress, id, data.stash :: any, Saves.newUid, Home.help(player, "reward"))
		end)
		if why then
			return if why == "space"
				then "Make room in your stash for the reward"
				else "This quest isn't finished"
		end
		InventoryServer.lobby(player)
		for _, listener in trustListeners do
			listener(player, quest.trader, quest.reward.trust)
		end
		return nil
	end,
}

function QuestDesk.start()
	Net.event("ProgressAsk").OnServerEvent
		:Connect(function(player: Player, name: unknown, id: unknown, uid: unknown)
			local action = if type(name) == "string" then actions[name] else nil
			local data = Saves.data(player)
			if action == nil or data == nil or not Validate.string(id, 40) then
				return
			elseif uid ~= nil and not Validate.string(uid, 64) then
				return
			elseif not limit:allow(player, os.clock()) then
				return
			end
			local why = action(player, id :: string, data, uid :: string?)
			if why then
				Progress.say(player, why)
			else
				Progress.send(player)
			end
		end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return QuestDesk
