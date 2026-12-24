--!strict
-- Passes someone's call on to their own squad and nobody else.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Calls = require(ReplicatedStorage.Shared.Raid.Calls)
local Health = require("./Health")
local Net = require(ReplicatedStorage.Shared.Net)
local RaidFlow = require("./RaidFlow")
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)
local Validate = require(ReplicatedStorage.Shared.Core.Validate)

local SquadCalls = {}

local limiter = RateLimiter.new(1, 4)
local listeners: { (by: Player, kind: Calls.Kind) -> () } = {}

-- For whoever wants to know of the calls.
function SquadCalls.onCall(listener: (by: Player, kind: Calls.Kind) -> ())
	table.insert(listeners, listener)
end

local function call(player: Player, kind: unknown, position: unknown)
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if
		not limiter:allow(player, os.clock())
		or not Calls.known(kind)
		or character == nil
		or head == nil
		or not head:IsA("BasePart")
		or not Health.alive(character)
	then
		return
	end
	local known = kind :: Calls.Kind
	local at = head.Position
	if not Calls.onSelf(known) then
		if not Validate.position(position, at, Calls.REACH) then
			return
		end
		at = position :: Vector3
	end
	for _, other in Players:GetPlayers() do
		if RaidFlow.sameSquad(player, other) then
			Net.event("SquadCall"):FireClient(other, known, player.UserId, at)
		end
	end
	for _, listener in listeners do
		task.spawn(listener, player, known)
	end
end

function SquadCalls.start()
	Net.event("SquadCall").OnServerEvent:Connect(call)
	Players.PlayerRemoving:Connect(function(player)
		limiter:forget(player)
	end)
end

return SquadCalls
