--!strict
-- Wind, birds or crickets and rain outside, a low hum and rain on the roof
-- indoors, and thunder. The loops fade into each other as the player walks in
-- and out, it gets dark or the weather turns.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Ears = require("./Ears")
local Echo = require("./Echo")
local Net = require(ReplicatedStorage.Shared.Net)
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Ambience = {}

local FADE = 1.2 -- share of the way per second

local function weather(name: string): number
	local value = workspace:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- From all around, so it isn't at any place in the world.
local function thunder(delay: number)
	task.wait(delay)
	local name, volume = WorldSounds.thunder(delay, Echo.place ~= "open")
	local takes = Sounds.takes(name)
	if #takes == 0 then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = takes[math.random(#takes)]
	sound.Volume = volume
	sound.PlaybackSpeed = 0.9 + math.random() * 0.2
	sound.SoundGroup = Ears.group
	sound.Parent = SoundService
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

function Ambience.start()
	Net.event("Thunder").OnClientEvent:Connect(thunder)
	local loops: { [WorldSounds.Loop]: Sound } = {}
	for name, file in WorldSounds.LOOPS do
		local takes = Sounds.takes(file)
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
		local wanted = WorldSounds.ambience({
			clock = Lighting.ClockTime,
			indoors = Echo.place ~= "open",
			rain = weather("Rain"),
			wind = weather("Wind"),
		})
		for name, sound in loops do
			sound.Volume += (wanted[name] - sound.Volume) * math.min(1, dt * FADE)
		end
	end)
end

return Ambience
