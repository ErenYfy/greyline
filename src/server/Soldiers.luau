--!strict
-- Who each player's soldier is: checks and saves the name and the look they
-- made (client/CreateScreen) and tells everybody the name. Made once; a save
-- that has none yet is asked for one in the lobby.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Looks = require(ReplicatedStorage.Shared.Wear.Looks)
local Names = require(ReplicatedStorage.Shared.Raid.Names)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Saves = require("./Saves")

local Soldiers = {}

local limit = RateLimiter.new(1, 4)
local busy: { [Player]: boolean } = {} -- Roblox is reading the name

-- The look as text for Wear.follow, nil when they have no soldier yet.
function Soldiers.look(player: Player): string?
	local data = Saves.data(player)
	local soldier = data and data.soldier
	return if soldier and Looks.read(soldier.look) then soldier.look else nil
end

local function tell(player: Player, problem: string?)
	local data = Saves.data(player)
	if data then
		local soldier = data.soldier
		player:SetAttribute(Names.ATTRIBUTE, soldier and soldier.name)
		Net.event("Soldier"):FireClient(player, soldier ~= nil, problem)
	end
end

-- Whether Roblox lets everybody read this. Yields.
local function clean(player: Player, name: string): (boolean, string?)
	local asked, answer = pcall(function(): string
		return TextService:FilterStringAsync(name, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if not asked then
		return false, "The name couldn't be checked. Try again"
	elseif answer ~= name then
		return false, "Roblox doesn't allow that name"
	end
	return true, nil
end

local function make(player: Player, typed: unknown, look: unknown)
	local data = Saves.data(player)
	if data == nil or data.soldier or busy[player] or not limit:allow(player, os.clock()) then
		return
	end
	local name, problem = Looks.name(typed)
	local read = Looks.read(look)
	if name == nil or read == nil then
		tell(player, problem or "That look can't be used")
		return
	end
	busy[player] = true
	local fine, why = clean(player, name)
	busy[player] = nil
	-- They can be gone by now, or have another save open.
	if Saves.data(player) ~= data then
		return
	elseif fine then
		data.soldier = { name = name, look = Looks.write(read) }
	end
	tell(player, why)
end

function Soldiers.start()
	Net.event("Soldier").OnServerEvent:Connect(make)
	Saves.onLoaded(function(player)
		tell(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
		busy[player] = nil
	end)
end

return Soldiers
