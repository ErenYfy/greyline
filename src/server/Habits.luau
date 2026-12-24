--!strict
-- What a player remembers from raid to raid: the kinds of things they have
-- examined and what is on their keys 4 to 9. The rules are in
-- Shared/Inventory/Examine and Quick.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Examine = require(ReplicatedStorage.Shared.Inventory.Examine)
local InventoryServer = require("./InventoryServer")
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require("./Progress")
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")

local Habits = {}

local limit = RateLimiter.new(6, 6)

local function onKey(player: Player, key: unknown, id: unknown)
	local data = Saves.data(player)
	if data == nil or not limit:allow(player, os.clock()) then
		return
	end
	if type(key) ~= "string" or not table.find(Quick.KEYS, key) then
		return
	end
	if type(id) ~= "string" or not Quick.can(id) then
		return
	end
	Quick.set(data.keys, key, id)
	Net.event("QuickKeys"):FireClient(player, data.keys)
end

function Habits.start()
	Net.event("QuickKeys").OnServerEvent:Connect(onKey)
	InventoryServer.onExamined(function(player, item)
		local data = Saves.data(player)
		if data and Examine.learn(data.known, item) > 0 then
			Net.event("KnownItems"):FireClient(player, data.known)
			Progress.addXp(player, Examine.XP)
		end
	end)
	Saves.onLoaded(function(player, data)
		for _, root in { data.person, data.stash } do
			Examine.owned(data.known, root)
		end
		Net.event("KnownItems"):FireClient(player, data.known)
		Net.event("QuickKeys"):FireClient(player, data.keys)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Habits
