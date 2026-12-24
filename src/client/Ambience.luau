--!strict
-- Quiet wind, birds or crickets outside, and a low hum indoors. The loops fade
-- into each other as the player walks in and out or it gets dark.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Ears = require("./Ears")
local Echo = require("./Echo")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Ambience = {}

local FADE = 1.2 -- share of the way per second

function Ambience.start()
	local loops: { [WorldSounds.Loop]: Sound } = {}
	for _, name in WorldSounds.LOOPS do
		local takes = Sounds.takes(`ambience/{name}`)
		if #takes > 0 then
			local sound = Instance.new("Sound")
			sound.Name = name
			sound.SoundId = takes[1]
			sound.Looped = true
			sound.Volume = 0
			sound.SoundGroup = Ears.group
			sound.Parent = SoundService
			sound:Play()
			loops[name] = sound
		end
	end
	if next(loops) == nil then
		return
	end
	RunService.Heartbeat:Connect(function(dt)
		local wanted = WorldSounds.ambience(Lighting.ClockTime, Echo.place ~= "open")
		for name, sound in loops do
			sound.Volume += (wanted[name] - sound.Volume) * math.min(1, dt * FADE)
		end
	end)
end

return Ambience
