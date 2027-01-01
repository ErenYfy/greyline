--!strict
-- Wind, birds or crickets and rain outside, a low hum and rain on the roof
-- indoors, and thunder. The loops fade into each other as the player walks in
-- and out, it gets dark or the weather turns. Every part of the map adds its own.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local AreaSounds = require(ReplicatedStorage.Shared.AreaSounds)
local Dogs = require(ReplicatedStorage.Shared.Dogs)
local Ears = require("./Ears")
local Echo = require("./Echo")
local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local Ambience = {}

local ALL_TOWN: { [AreaSounds.Area]: number } = { town = 1 }
local FADE = 1.2 -- share of the way per second
local SINGLE, CARRIES = 0.5, 260 -- volume of the single sounds, and studs
local BARK, HEARD, LOUD = 0.8, 420, 45 -- the same for a dog, and studs at which it is still as loud

local function weather(name: string): number
	local value = workspace:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- From all around, so it isn't at any place in the world.
local function around(name: string, volume: number)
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

local function thunder(delay: number)
	task.wait(delay)
	around(WorldSounds.thunder(delay, Echo.place ~= "open"))
end

-- The war far away, now and then.
local function war()
	while true do
		task.wait(WorldSounds.warPause(math.random()))
		around(WorldSounds.war(math.random(), Echo.place ~= "open"))
	end
end

local function loop(name: string, file: string): Sound?
	local takes = Sounds.takes(file)
	if #takes == 0 then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = takes[1]
	sound.Looped = true
	sound.Volume = 0
	sound.SoundGroup = Ears.group
	sound.Parent = SoundService
	sound:Play()
	return sound
end

local function ears(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function dog(at: Vector3)
	Sfx.at(Sounds.either(Dogs.sound((at - ears()).Magnitude)), at, BARK, HEARD, false, LOUD)
end

-- The mining town isn't where the areas of the old map were.
local function town(): boolean
	return workspace:GetAttribute("Mist") == true
end

-- A gull, a creaking beam or a loose shutter, somewhere around.
local function singles()
	while true do
		task.wait(AreaSounds.pause(math.random()) / WorldSounds.hush(Lighting.ClockTime))
		local at = ears()
		local area = if town() then "town" :: AreaSounds.Area else AreaSounds.main(at.X, at.Z)
		local name = if area
			then AreaSounds.single(area, Lighting.ClockTime, weather("Rain"), math.random(), town())
			else nil
		if name then
			local spot = at + AreaSounds.away(math.random(), math.random())
			Sfx.at(Sounds.takes(name), spot, SINGLE, CARRIES)
		end
	end
end

function Ambience.start()
	Net.event("Thunder").OnClientEvent:Connect(thunder)
	Net.event("Dog").OnClientEvent:Connect(dog)
	task.spawn(singles)
	if not town() then
		task.spawn(war) -- the town has its own, which is seen too (client/Afar)
	end
	local places: { [AreaSounds.Area]: Sound } = {}
	for area, file in AreaSounds.LOOPS do
		local sound = loop(area, file)
		if sound then
			places[area] = sound
		end
	end
	local loops: { [WorldSounds.Loop]: Sound } = {}
	for name, file in WorldSounds.LOOPS do
		local sound = loop(name, file)
		if sound then
			loops[name] = sound
		end
	end
	RunService.Heartbeat:Connect(function(dt)
		local indoors = Echo.place ~= "open"
		local wanted = WorldSounds.ambience({
			clock = Lighting.ClockTime,
			indoors = indoors,
			rain = weather("Rain"),
			wind = weather("Wind"),
			floors = Echo.floors,
			hall = Echo.place == "hall" and loops.tin ~= nil,
		})
		for name, sound in loops do
			sound.Volume += (wanted[name] - sound.Volume) * math.min(1, dt * FADE)
		end
		local at = ears()
		local shares = if town() then ALL_TOWN else AreaSounds.at(at.X, at.Z)
		local hush = WorldSounds.hush(Lighting.ClockTime)
		for area, sound in places do
			local volume = AreaSounds.volume(area, shares[area] or 0, indoors) * hush
			sound.Volume += (volume - sound.Volume) * math.min(1, dt * FADE)
		end
	end)
end

return Ambience
