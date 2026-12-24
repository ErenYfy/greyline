--!strict
-- The hideout as the server last told it, and what it does for its owner.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hideout = require(ReplicatedStorage.Shared.Hideout)
local Net = require(ReplicatedStorage.Shared.Net)
local Rooms = require(ReplicatedStorage.Shared.Hideout.Rooms)

local HomeClient = {}

local state: Hideout.State? = nil

Net.event("HideoutState").OnClientEvent:Connect(function(new: Hideout.State)
	state = new
end)

-- As it is now.
function HomeClient.state(): Hideout.State?
	return if state then Hideout.at(state, workspace:GetServerTimeNow()) else nil
end

-- A multiplier, 1 when it does nothing.
function HomeClient.help(what: Rooms.Help): number
	return if state then Hideout.help(state, what) else 1
end

return HomeClient
