--!strict
-- The hanging rail (tag `Iron`) in the hands of players. A blade, a bullet or
-- something thrown that meets it makes it ring like the Foreman's own strokes:
-- everybody hears it, and he wants to know who that was (Ai/Rollcall).
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ai = require("./Ai")
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local Iron = require(ReplicatedStorage.Shared.Map.Iron)
local Melee = require("./Melee")
local Net = require(ReplicatedStorage.Shared.Net)

local Irons = {}

local AGAIN = 0.35 -- seconds before the same one rings once more
local BLADE, FLIES = 0.35, 0.05 -- studs something may pass it by and still hit it

local irons: { [BasePart]: number } = {} -- and when each rang last

local function passes(from: Vector3, to: Vector3, wide: number)
	local now = os.clock()
	for part, rang in irons do
		if now - rang >= AGAIN and Iron.crossed(part.CFrame, from, to, wide) then
			irons[part] = now
			Net.event("IronStruck"):FireAllClients(part.Position)
			Ai.iron(part.Position)
		end
	end
end

local function flies(from: Vector3, to: Vector3)
	passes(from, to, FLIES)
end

function Irons.start()
	CollectionService:GetInstanceAddedSignal("Iron"):Connect(function(part)
		if part:IsA("BasePart") then
			irons[part] = 0
		end
	end)
	CollectionService:GetInstanceRemovedSignal("Iron"):Connect(function(part)
		irons[part :: BasePart] = nil
	end)
	for _, part in CollectionService:GetTagged("Iron") do
		if part:IsA("BasePart") then
			irons[part] = 0
		end
	end
	Melee.onMiss(function(from, to)
		passes(from, to, BLADE)
	end)
	GunServer.onPath(flies)
	Grenades.onPath(flies)
end

return Irons
