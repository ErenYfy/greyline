--!strict
-- One sound at a place in the world. Without takes it is silent.
local Debris = game:GetService("Debris")

local Ears = require("./Ears")

local Sfx = {}

-- Plays one of the takes. Returns how to stop it early.
function Sfx.at(takes: { string }, position: Vector3, volume: number, range: number): () -> ()
	if #takes == 0 then
		return function() end
	end
	volume, range = Ears.through(position, volume, range)
	local spot = Instance.new("Attachment")
	spot.WorldPosition = position
	spot.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = takes[math.random(#takes)]
	sound.Volume = volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = range
	sound.PlaybackSpeed = 0.97 + math.random() * 0.06
	sound.SoundGroup = Ears.group
	sound.Parent = spot
	sound:Play()
	Debris:AddItem(spot, 12)
	return function()
		spot:Destroy()
	end
end

return Sfx
