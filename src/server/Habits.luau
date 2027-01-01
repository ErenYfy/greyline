--!strict
-- What a player remembers from raid to raid: the kinds of things they have
-- examined, what is on their keys 4 to 9 and what they are looking for. The
-- rules are in Shared/Inventory/Examine and Quick and in Shared/Progress/Wanted.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Examine = require(ReplicatedStorage.Shared.Inventory.Examine)
local InventoryServer = require("./InventoryServer")
local Net = require(ReplicatedStorage.Shared.Net)
local Progress = require("./Progress")
local Quick = require(ReplicatedStorage.Shared.Inventory.Quick)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")
local Wanted = require(ReplicatedStorage.Shared.Progress.Wanted)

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

-- In a raid nobody can look at the hideout, so it comes along.
local function tellWanted(player: Player, data: Saves.Data)
	local missing = if data.stash then Wanted.missing(data.hideout, data.stash) else {}
	Net.event("Wanted"):FireClient(player, data.wanted, missing)
end

local function onWanted(player: Player, id: unknown)
	local data = Saves.data(player)
	if data == nil or type(id) ~= "string" or not limit:allow(player, os.clock()) then
		return
	end
	if Wanted.toggle(data.wanted, id) then
		tellWanted(player, data)
	end
end

function Habits.start()
	Net.event("Wanted").OnServerEvent:Connect(onWanted)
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
		Net.event("Brought"):FireClient(player, data.brought)
		Net.event("QuickKeys"):FireClient(player, data.keys)
		tellWanted(player, data)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Habits
