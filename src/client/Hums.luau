--!strict
-- Machines that make a sound for as long as they run: everything tagged `Hum`
-- plays the file its attribute `Sound` names, unless `On` is false.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Ears = require("./Ears")
local Machines = require(ReplicatedStorage.Shared.Machines)
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Hums = {}

local TAG = "Hum"
local START = TweenInfo.new(1.2) -- a machine doesn't start or stop at once

local cleanups: { [Instance]: () -> () } = {}

local function partOf(thing: Instance): BasePart?
	if thing:IsA("BasePart") then
		return thing
	elseif thing:IsA("Model") and thing.PrimaryPart then
		return thing.PrimaryPart
	end
	return thing:FindFirstChildWhichIsA("BasePart", true)
end

local function add(thing: Instance)
	local part, kind = partOf(thing), thing:GetAttribute("Sound")
	local machine = if type(kind) == "string" then Machines.list[kind] else nil
	if part == nil or machine == nil or cleanups[thing] then
		return
	end
	local takes = Sounds.takes(machine.file or `hideout/{kind}`)
	if #takes == 0 then
		return
	end
	local sound = Instance.new("Sound")
	sound.Name = "Hum"
	sound.SoundId = takes[1]
	sound.Looped = true
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = machine.near or 4
	sound.RollOffMaxDistance = machine.carries
	sound.SoundGroup = Ears.group
	sound.Parent = part
	sound:Play()
	-- Two of the same next to each other shouldn't run in step.
	sound.TimePosition = math.random() * 10
	local function turn()
		local on = thing:GetAttribute("On") ~= false
		TweenService:Create(sound, START, { Volume = if on then machine.volume else 0 }):Play()
	end
	local changed = thing:GetAttributeChangedSignal("On"):Connect(turn)
	cleanups[thing] = function()
		changed:Disconnect()
		sound:Destroy()
	end
	turn()
end

local function remove(thing: Instance)
	local cleanup = cleanups[thing]
	if cleanup then
		cleanups[thing] = nil
		cleanup()
	end
end

function Hums.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(remove)
	for _, thing in CollectionService:GetTagged(TAG) do
		add(thing)
	end
end

return Hums
