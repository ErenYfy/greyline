--!strict
-- Plays gun sounds. Shots rotate through several takes with a hint of pitch
-- change, and each plays out fully so automatic fire overlaps like it should.
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Ears = require("./Ears")
local Sounds = require(ReplicatedStorage.Shared.Guns.Sounds)

local GunSounds = {}

local FAR = 260 -- studs, from here on the distant recording takes over
local SPEED_OF_SOUND = 1225 -- studs per second

local takes = 0

local function play(id: string, volume: number, pitch: number, parent: Instance, range: number?)
	if id == "" then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Volume = volume
	sound.PlaybackSpeed = pitch
	if range then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = range
	end
	sound.SoundGroup = Ears.group
	sound.Parent = parent
	sound:Play()
	Debris:AddItem(sound, 6)
end

local function take(list: { string }): string
	if #list == 0 then
		return ""
	end
	takes += 1
	return list[takes % #list + 1]
end

local function pitch(): number
	return 1 + (math.random() - 0.5) * 0.04
end

-- The player's own gun.
function GunSounds.shot(set: string, loud: number)
	local sounds = Sounds[set]
	play(take(sounds.shot), sounds.volume * loud, pitch(), SoundService)
end

export type Handling = "magOut" | "magOutLoaded" | "magIn" | "boltRelease" | "dry" | "selector"

function GunSounds.handling(set: string, name: Handling)
	local sounds = Sounds[set]
	play((sounds :: any)[name], sounds.volume * 0.45, pitch(), SoundService)
end

-- Someone else's gun, arriving as late as real sound would.
function GunSounds.shotAt(set: string, position: Vector3, loud: number)
	local sounds = Sounds[set]
	local camera = workspace.CurrentCamera
	local distance = if camera then (camera.CFrame.Position - position).Magnitude else 0
	task.delay(distance / SPEED_OF_SOUND, function()
		local spot = Instance.new("Attachment")
		spot.WorldPosition = position
		spot.Parent = workspace.Terrain
		if distance < FAR then
			play(take(sounds.shot), sounds.volume * loud, pitch(), spot, 1200 * loud)
		else
			play(take(sounds.far), sounds.volume * loud, pitch(), spot, 3500 * loud)
		end
		Debris:AddItem(spot, 6)
	end)
end

return GunSounds
