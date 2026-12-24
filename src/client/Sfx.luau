--!strict
-- One sound at a place in the world. An empty id plays nothing.
local Debris = game:GetService("Debris")

local Ears = require("./Ears")

local Sfx = {}

function Sfx.at(id: string, position: Vector3, volume: number, range: number)
	if id == "" then
		return
	end
	local spot = Instance.new("Attachment")
	spot.WorldPosition = position
	spot.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = range
	sound.PlaybackSpeed = 0.97 + math.random() * 0.06
	sound.SoundGroup = Ears.group
	sound.Parent = spot
	sound:Play()
	Debris:AddItem(spot, 12)
end

return Sfx
