--!strict
-- Doors that open, close or get unlocked, a locked one that won't, and the
-- click of a mine. Doors are models tagged "Door" with the attributes Material,
-- Open and Locked.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local DoorSounds = {}

-- Studs each of them carries.
local FAR = Senses.carries(Senses.LOUDNESS.door)
local LOCK = Senses.carries(Senses.LOUDNESS.key)
local EASED = Senses.carries(Senses.LOUDNESS.doorEased) -- somebody opens it so nobody hears
local KICKED = Senses.carries(Senses.LOUDNESS.doorKick) -- heard through the whole street
local BURST = Senses.carries(Senses.LOUDNESS.doorBurst)
local BELL = 160 -- Raid/Mains.BELL
local KEY = 0.42 -- seconds until the hand has the key at the lock

-- One that streams out and in again may be the same one, still listened to.
local watched: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local turned: Instance? = nil -- the lock the player just turned themselves

local function at(door: PVInstance, name: string, volume: number, far: number)
	Sfx.at(Sounds.takes(name), door:GetPivot().Position, volume, far)
end

-- A thud and the lock that rattles; steel booms.
local function kicked(door: PVInstance)
	local place, metal = door:GetPivot().Position, door:GetAttribute("Material") == "metal"
	local own = Sounds.takes(if metal then "doors/kick_metal" else "doors/kick_wood")
	if #own > 0 then
		Sfx.at(own, place, 1, KICKED)
		return
	end
	-- Until those are uploaded.
	Sfx.at(Sounds.takes(if metal then "impacts/sheet" else "impacts/wood"), place, 1.2, KICKED, nil, nil, 0.5)
	at(door, "doors/locked", 0.6, FAR)
end

local function burst(door: PVInstance)
	local place, metal = door:GetPivot().Position, door:GetAttribute("Material") == "metal"
	local own = Sounds.takes(if metal then "doors/burst_metal" else "doors/burst_wood")
	if #own > 0 then
		Sfx.at(own, place, 1.2, BURST)
		return
	end
	Sfx.at(Sounds.takes(if metal then "impacts/sheet" else "impacts/wood"), place, 1.4, BURST, nil, nil, 0.45)
	Sfx.at(Sounds.takes("impacts/splinter"), place, 1, KICKED, nil, nil, 0.8)
	Sfx.at(
		Sounds.takes(WorldSounds.door(if metal then "metal" else "wood", true)),
		place,
		1.2,
		BURST,
		nil,
		nil,
		1.25
	)
end

local function watch(door: Instance)
	if not door:IsA("PVInstance") or watched[door] then
		return
	end
	watched[door] = true
	local burstAt = -1
	door:GetAttributeChangedSignal("Kicks"):Connect(function()
		kicked(door)
	end)
	door:GetAttributeChangedSignal("Bursts"):Connect(function()
		burstAt = os.clock()
		burst(door)
	end)
	door:GetAttributeChangedSignal("Open"):Connect(function()
		if os.clock() - burstAt < 0.2 then
			return -- the boot was louder
		end
		local material = door:GetAttribute("Material")
		local open = door:GetAttribute("Open") == true
		if door:GetAttribute("Slow") then
			if not open then
				at(door, "handles/latch", 0.4, EASED)
			end
			return
		end
		at(door, WorldSounds.door(if type(material) == "string" then material else "wood", open), 0.7, FAR)
	end)
	-- The hinge complains for as long as it's eased.
	local quiet: (() -> ())? = nil
	door:GetAttributeChangedSignal("Slow"):Connect(function()
		if quiet then
			quiet()
			quiet = nil
		end
		if door:GetAttribute("Slow") then
			local material = door:GetAttribute("Material")
			if not door:GetAttribute("Open") then
				at(door, "handles/latch", 0.35, EASED)
			end
			quiet = Sfx.at(
				Sounds.takes(if material == "metal" then "handles/metal_ease" else "handles/wood_ease"),
				door:GetPivot().Position,
				0.4,
				EASED
			)
		end
	end)
	door:GetAttributeChangedSignal("Locked"):Connect(function()
		if not door:GetAttribute("Locked") and turned ~= door and not door:GetAttribute("Broken") then
			local electric = door:GetAttribute("Mains")
			if electric then
				-- The bell and the bolt in one, or the bolt alone as long as that isn't uploaded.
				local takes = Sounds.either("power/unlock", "doors/unlock")
				Sfx.at(takes, door:GetPivot().Position, 0.8, BELL)
			else
				at(door, "doors/unlock", 0.6, LOCK)
			end
		end
	end)
end

-- The key goes in and turns: heard when the player's own hand does it, not when
-- the server has opened the lock.
function DoorSounds.turnKey(door: PVInstance)
	turned = door
	task.delay(KEY, function()
		if turned == door then
			at(door, "doors/unlock", 0.6, LOCK)
		end
	end)
	task.delay(3, function()
		turned = nil
	end)
end

function DoorSounds.start()
	Sfx.ready(Sounds.under("doors/"))
	Sfx.ready(Sounds.under("handles/"))
	CollectionService:GetInstanceAddedSignal("Door"):Connect(watch)
	for _, door in CollectionService:GetTagged("Door") do
		watch(door)
	end
	Net.event("DoorNo").OnClientEvent:Connect(function(door: Instance?)
		if door and door:IsA("PVInstance") then
			at(door, if #Sounds.takes("doors/rattle") > 0 then "doors/rattle" else "doors/locked", 0.6, LOCK)
		end
	end)
	Net.event("MineClick").OnClientEvent:Connect(function(position: Vector3)
		Sfx.at(Sounds.takes("mines/click"), position, 0.9, LOCK)
	end)
end

return DoorSounds
