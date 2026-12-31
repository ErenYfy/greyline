--!strict
-- What a hit sounds like to the one who takes it: inside the helmet, dull through
-- the plate, or in the body. Everybody else hears it from outside (HitSounds).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Hurt = {}

local CLOSE = 4 -- studs around the own body

-- True for a hit on this player that is heard from inside instead.
function Hurt.takes(what: string, position: Vector3): boolean
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root ~= nil and (root.Position - position).Magnitude < CLOSE and #Sounds.takes(`hurt/{what}`) > 0
end

function Hurt.play(zone: string?, stopped: boolean)
	local camera = workspace.CurrentCamera
	if zone and camera then
		local what = if not stopped then "flesh" elseif zone == "head" then "helmet" else "plate"
		Sfx.at(Sounds.takes(`hurt/{what}`), camera.CFrame.Position, 0.8, 30)
	end
end

return Hurt
