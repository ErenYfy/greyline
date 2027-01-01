--!strict
-- Asks Roblox now and then which friends play right now, for the page of the squad.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Picked = require(ReplicatedStorage.Shared.Raid.Friends)

local Friends = {}

local EVERY = 30 -- seconds, as long as Roblox keeps its own answer

local online: { Picked.Online } = {}
local asked = -EVERY
local asking = false

local function ask()
	asking = true
	local ok, list = pcall(function()
		return (Players.LocalPlayer :: any):GetFriendsOnlineAsync(200)
	end)
	asking, asked = false, os.clock()
	if ok and type(list) == "table" then
		online = list -- without an answer the last one stays
	end
end

-- Call it while somebody looks at them. `here` are those who are listed already.
function Friends.list(raid: number?, here: { [number]: boolean }): { Picked.Friend }
	if not asking and os.clock() - asked >= EVERY then
		task.spawn(ask)
	end
	return Picked.pick(online, game.PlaceId, raid, here)
end

-- Whether somebody in this server is one. Yields; without an answer they count as one,
-- so that nobody is offered what they have.
function Friends.knows(id: number): boolean
	local ok, are = pcall(function()
		return Players.LocalPlayer:IsFriendsWithAsync(id)
	end)
	return not ok or are
end

return Friends
