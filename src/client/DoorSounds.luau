--!strict
-- Doors that open, close or get unlocked, a locked one that won't, and the
-- click of a mine. Doors are models tagged "Door" with the attributes Material,
-- Open and Locked.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local DoorSounds = {}

local FAR = 90 -- studs a door carries
local LOCK = 40

local function at(door: PVInstance, name: string, volume: number, far: number)
	Sfx.at(Sounds.takes(name), door:GetPivot().Position, volume, far)
end

-- A door that leaves and comes back can be the same one, still being listened to.
local known: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function watch(door: Instance)
	if not door:IsA("PVInstance") or known[door] then
		return
	end
	known[door] = true
	door:GetAttributeChangedSignal("Open"):Connect(function()
		local material = door:GetAttribute("Material")
		local open = door:GetAttribute("Open") == true
		at(door, WorldSounds.door(if type(material) == "string" then material else "wood", open), 0.7, FAR)
	end)
	door:GetAttributeChangedSignal("Locked"):Connect(function()
		if not door:GetAttribute("Locked") then
			at(door, "doors/unlock", 0.6, LOCK)
		end
	end)
end

function DoorSounds.start()
	CollectionService:GetInstanceAddedSignal("Door"):Connect(watch)
	for _, door in CollectionService:GetTagged("Door") do
		watch(door)
	end
	Net.event("DoorNo").OnClientEvent:Connect(function(door: Instance?)
		if door and door:IsA("PVInstance") then
			at(door, "doors/locked", 0.6, LOCK)
		end
	end)
	Net.event("MineClick").OnClientEvent:Connect(function(position: Vector3)
		Sfx.at(Sounds.takes("mines/click"), position, 0.9, LOCK)
	end)
end

return DoorSounds
