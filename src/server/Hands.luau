--!strict
-- One thing at a time: treating a wound, throwing, swinging. Whoever has a
-- player's hands puts the gun down and gives them back when done.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Characters = require("./Characters")
local GunServer = require("./GunServer")
local Movement = require(ReplicatedStorage.Shared.Movement)

local Hands = {}

local busy: { [Player]: { owner: string, character: Model } } = {}

local SPRINT = (Movement.WALK + Movement.SPRINT) / 2 -- studs per second
local EVERY = 0.2

-- What others see these hands do: "pull <item>", "throw", "toss", "swing
-- <weapon>", "heavy <weapon>", "treat <item>", "place <item>" or "yield", nil when done. Enemies too.
function Hands.act(character: Model, act: string?)
	character:SetAttribute("Act", act)
end

-- False when the hands are already doing something else.
function Hands.take(player: Player, owner: string, act: string): boolean
	local character = player.Character
	local now = busy[player]
	if character == nil or (now and now.character == character) then
		return false
	end
	busy[player] = { owner = owner, character = character }
	character:SetAttribute("HandsBusy", owner)
	Hands.act(character, act)
	GunServer.lower(player, true)
	return true
end

function Hands.free(player: Player, owner: string)
	local now = busy[player]
	if now and now.owner == owner then
		busy[player] = nil
		now.character:SetAttribute("HandsBusy", nil)
		Hands.act(now.character, nil)
		GunServer.lower(player, false)
	end
end

-- Whoever sprints carries the gun low, for everyone to see.
function Hands.start()
	-- Getting out with full hands doesn't end what they were doing; a new life does.
	Characters.onSpawn(function(player)
		local now = busy[player]
		if now then
			Hands.free(player, now.owner)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < EVERY then
			return
		end
		waited = 0
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if character and root then
				local speed = (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude
				character:SetAttribute("Low", if speed > SPRINT then true else nil)
			end
		end
	end)
end

return Hands
