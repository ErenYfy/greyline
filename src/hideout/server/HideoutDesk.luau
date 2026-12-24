--!strict
-- Building the hideout and making things in it, in the lobby. The rules are in
-- Shared/Hideout.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Hideout = require(ReplicatedStorage.Shared.Hideout)
local InventoryServer = require(ServerScriptService.Common.InventoryServer)
local Items = require(ReplicatedStorage.Shared.Items)
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require(ServerScriptService.Common.Progress)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require(ServerScriptService.Common.Saves)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local HideoutDesk = {}

local limit = RateLimiter.new(4, 8)

-- `id` is a room, or a recipe for `make`.
type Action = (state: Hideout.State, stash: Items.Item, id: string, now: number) -> string?

local actions: { [string]: Action } = {
	build = Hideout.build,
	finish = Hideout.finish,
	make = Hideout.make,
	collect = function(state, stash, id, now)
		return Hideout.collect(state, stash, id, now, Saves.newUid)
	end,
	fuel = function(state, stash, _, now)
		return Hideout.fuel(state, stash, now)
	end,
	switch = function(state, _, _, now)
		return Hideout.switch(state, now)
	end,
}

local function send(player: Player, data: Saves.Data)
	Net.event("HideoutState"):FireClient(player, data.hideout)
end

function HideoutDesk.start()
	Net.event("HideoutAsk").OnServerEvent:Connect(function(player: Player, name: unknown, id: unknown)
		local action = if type(name) == "string" then actions[name] else nil
		local data = Saves.data(player)
		if action == nil or data == nil or data.stash == nil or not Validate.string(id, 40) then
			return
		elseif not limit:allow(player, os.clock()) then
			return
		end
		local why = action(data.hideout, data.stash, id :: string, os.time())
		if why then
			Progress.say(player, why)
		else
			InventoryServer.lobby(player)
		end
		send(player, data)
	end)
	Saves.onLoaded(send)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return HideoutDesk
