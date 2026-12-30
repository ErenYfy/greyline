--!strict
-- Asks whoever lost the connection in a raid whether they want to go back to
-- their soldier. Until they answer their gear isn't loaded (Saves.setGate), so
-- nothing can change that the raid would have to know about.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage.Shared.Net)
local Queue = require(ReplicatedStorage.Shared.Raid.Queue)
local Rosters = require(ServerScriptService.Common.Rosters)
local Saves = require(ServerScriptService.Common.Saves)
local Travel = require(ServerScriptService.Common.Travel)

local Returning = {}

local ENDED = "The raid ended while you were gone. Your soldier didn't get out"
local REFUSED = 2
local LOOK = 0.5 -- seconds between looks at the answer
local AGAIN = 10 -- and at the raid

local answers: { [Player]: boolean } = {}
local asked: { [Player]: Saves.Away } = {}
local going: { [Player]: Saves.Away } = {}

local function lost(player: Player, away: Saves.Away): string?
	-- A server that crashed can't say that it is gone, so its raid says no each time.
	if os.time() >= away.till or (away.refused or 0) >= REFUSED then
		return ENDED
	end
	local raid = Rosters.read(away.raid)
	return if raid then Queue.lost(raid, player.UserId, away.id) else nil -- no answer: let them try
end

local function ask(player: Player, away: Saves.Away): boolean
	if not Travel.possible() then
		return false
	end
	local why = lost(player, away)
	if why == nil then
		asked[player], answers[player] = away, nil
		Net.event("RaidReturn"):FireClient(player, away.till)
		local looked = os.clock()
		while player.Parent == Players and answers[player] == nil and why == nil do
			task.wait(LOOK)
			if os.time() >= away.till then
				why = ENDED
			elseif os.clock() - looked >= AGAIN then
				looked = os.clock()
				why = lost(player, away)
			end
		end
	end
	local yes = answers[player] == true and why == nil and player.Parent == Players
	asked[player], answers[player] = nil, nil
	if yes then
		going[player] = away
	elseif player.Parent == Players then
		Net.event("RaidReturn"):FireClient(player, nil)
		if why then
			Net.event("LobbyNo"):FireClient(player, why)
		end
	end
	return yes
end

-- Where somebody who said yes is on the way to.
function Returning.going(player: Player): Saves.Away?
	return going[player]
end

function Returning.start()
	Saves.setGate(ask)
	Net.event("RaidReturn").OnServerEvent:Connect(function(player: Player, yes: unknown)
		if asked[player] and type(yes) == "boolean" then
			answers[player] = yes
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		asked[player], answers[player], going[player] = nil, nil, nil
	end)
end

return Returning
