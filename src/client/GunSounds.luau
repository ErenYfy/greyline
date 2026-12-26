--!strict
-- Plays gun sounds. Shots rotate through several takes with a hint of pitch
-- change, and each plays out fully so automatic fire overlaps like it should.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Ears = require("./Ears")
local Sounds = require(ReplicatedStorage.Shared.Guns.Sounds)
local Walls = require("./Walls")

local GunSounds = {}

local FAR = 260 -- studs, from here on the distant recording takes over
local SPEED_OF_SOUND = 1225 -- studs per second

local turn = 0

local function play(takes: { string }, volume: number, parent: Instance, range: number?, from: Vector3?)
	if #takes == 0 then
		return
	end
	turn += 1
	local sound = Instance.new("Sound")
	sound.SoundId = takes[turn % #takes + 1]
	sound.Volume = volume
	sound.PlaybackSpeed = 1 + (math.random() - 0.5) * 0.04
	if range then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = range
	end
	sound.SoundGroup = Ears.group
	if from then
		Walls.muffle(sound, from)
	end
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 6)
end

-- The player's own gun. `loud` is 1, or less with a silencer.
function GunSounds.shot(set: string, loud: number)
	local sounds, volume = Sounds.fired(set, loud)
	play(sounds.shot, volume, SoundService)
end

function GunSounds.handling(set: string, name: Sounds.Handling)
	play(Sounds.part(set, name), 0.45, SoundService)
end

-- Someone else's gun, arriving as late as real sound would.
function GunSounds.shotAt(set: string, position: Vector3, loud: number)
	local sounds, volume, carries = Sounds.fired(set, loud)
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
	if distance > carries then
		return
	end
	task.delay(distance / SPEED_OF_SOUND, function()
		local spot = Instance.new("Attachment")
		spot.WorldPosition = position
		spot.Parent = workspace.Terrain
		-- A silenced gun has no far recording: nobody is meant to hear it there.
		if distance < FAR or #sounds.far == 0 then
			play(sounds.shot, volume, spot, math.min(1200, carries), position)
		else
			play(sounds.far, volume, spot, carries, position)
		end
		Debris:AddItem(spot, 6)
	end)
end

return GunSounds
