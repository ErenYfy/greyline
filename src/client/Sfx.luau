--!strict
-- One sound at a place in the world. Without takes it is silent.
local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")

local Ears = require("./Ears")
local Walls = require("./Walls")

local Sfx = {}

local APPROACH = 20 -- studs somebody may come closer while it plays
local LAST = 20 -- seconds until it is cleaned up; the longest takes 12, and may still have to load

-- Plays one of the takes. Returns how to stop it early. `dull` ones were
-- recorded through a floor or a wall already. Within `full` studs it is at its
-- loudest, more for what is loud itself. `pitch` times as high as recorded.
function Sfx.at(
	takes: { string },
	position: Vector3,
	volume: number,
	range: number,
	dull: boolean?,
	full: number?,
	pitch: number?
): () -> ()
	if #takes == 0 then
		return function() end
	end
	volume, range = Ears.through(position, volume, range)
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position - position).Magnitude > range + APPROACH then
		return function() end
	end
	local spot = Instance.new("Attachment")
	spot.WorldPosition = position
	spot.Parent = workspace.Terrain
	local sound = Instance.new("Sound")
	sound.SoundId = takes[math.random(#takes)]
	sound.Volume = volume
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = full or 10
	sound.RollOffMaxDistance = range
	sound.PlaybackSpeed = (pitch or 1) * (0.97 + math.random() * 0.06)
	sound.SoundGroup = Ears.group
	Walls.muffle(sound, position, dull, true)
	sound.Parent = spot
	sound:Play()
	Debris:AddItem(spot, LAST)
	return function()
		spot:Destroy()
	end
end

-- Loads sounds ahead. One that still has to come starts too late for the hand.
function Sfx.ready(takes: { string })
	task.spawn(function()
		local sounds: { Instance } = {}
		for _, id in takes do
			local sound = Instance.new("Sound")
			sound.SoundId = id
			table.insert(sounds, sound)
		end
		ContentProvider:PreloadAsync(sounds)
	end)
end

return Sfx
