--!strict
-- Who is close enough to know about something. Whatever a client is sent, a
-- cheat can show, so nobody gets told what they couldn't see or hear anyway.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Guns = require(ReplicatedStorage.Shared.Guns)
local Sounds = require(ReplicatedStorage.Shared.Guns.Sounds)

local Near = {}

local PASSING = 80 -- studs from a bullet's way at which its crack or its trail is noticed
local FLIES = 6000 -- studs a bullet is followed for this
local FAR = 800 -- from here on bodies aren't sent to the client either
local BLUR = 0.05 -- share of the distance a far shot is off by

local random = Random.new()

-- Whoever watches a squad mate is where that mate is (RaidFlow).
function Near.position(player: Player): Vector3?
	local focus = player.ReplicationFocus
	if focus and focus:IsA("BasePart") then
		return focus.Position
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

-- The middle of somebody who is alive, or nil.
function Near.standing(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid.RootPart else nil
end

function Near.players(at: Vector3, radius: number): { Player }
	local list = {}
	for _, player in Players:GetPlayers() do
		local position = Near.position(player)
		if position and (position - at).Magnitude <= radius then
			table.insert(list, player)
		end
	end
	return list
end

-- Where somebody standing at `ear` may think a shot came from: nil when they
-- can't hear it, and only roughly there when it's far away.
function Near.shot(gun: Guns.Gun, loud: number, origin: Vector3, direction: Vector3, ear: Vector3): Vector3?
	local away = ear - origin
	local along = math.clamp(away:Dot(direction), 0, FLIES)
	if (away - direction * along).Magnitude <= PASSING then
		return origin
	end
	local _, _, carries = Sounds.fired(gun.sounds, loud)
	local distance = away.Magnitude
	if distance > carries then
		return nil
	elseif distance < FAR then
		return origin
	end
	return origin + random:NextUnitVector() * Vector3.new(1, 0, 1) * distance * BLUR
end

return Near
