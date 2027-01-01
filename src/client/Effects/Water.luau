--!strict
-- People in the canal: rings and spray around their legs, a splash when they
-- fall in. Bullets that hit water are in Bullets, grenades in Grenades/Bangs.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Here = require(ReplicatedStorage.Shared.Map.Here)
local Pool = require("./Pool")
local Sfx = require("../Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)

local Water = {}

local EVERY = 0.1 -- seconds
local FAR = 120 -- studs
local STRIDE = 3.2 -- studs from one splash to the next
local SOLES, HEAD = 3, 2 -- studs from the middle of a body
local FALLING = 14 -- studs per second at which going in makes a big splash
local UP = CFrame.lookAt(Vector3.zero, Vector3.yAxis, Vector3.xAxis)

type Wader = { last: Vector3, moved: number, wet: boolean }
local waders: { [Instance]: Wader } = setmetatable({}, { __mode = "k" }) :: any

-- Whether there is water at this place, not just air as low as the canal's. The new
-- town has none.
function Water.at(place: Vector3): boolean
	return Here.has(Here.OLD) and Ground.height(place.X, place.Z) < Ground.WATER
end

local function surface(place: Vector3): CFrame
	return UP + Vector3.new(place.X, Ground.WATER + 0.05, place.Z)
end

local function step(root: BasePart, dt: number)
	local now = root.Position
	local wet = now.Y - SOLES < Ground.WATER and now.Y + HEAD > Ground.WATER and Water.at(now)
	local wader = waders[root]
	if wader == nil then
		wader = { last = now, moved = 0, wet = wet }
		waders[root] = wader
	end
	local way = now - wader.last
	wader.last = now
	if wet and not wader.wet and -way.Y / dt > FALLING then
		Pool.play("plunge", surface(now), 1)
		Sfx.at(Sounds.takes("water/plunge"), now, 0.9, 180)
	elseif wet then
		wader.moved += Vector3.new(way.X, 0, way.Z).Magnitude
		if wader.moved > STRIDE then
			wader.moved = 0
			Pool.play("wade", surface(now), 1) -- Footsteps makes the sound
		end
	end
	wader.wet = wet
end

-- A grenade went off in or just over it. Says whether it did.
function Water.blast(place: Vector3): boolean
	if place.Y > Ground.WATER + 1.5 or not Water.at(place) then
		return false
	end
	Pool.play("plume", surface(place), 1)
	Sfx.at(Sounds.takes("water/blast"), place, 1.6, 600)
	return true
end

function Water.start()
	local since = 0
	RunService.Heartbeat:Connect(function(dt)
		since += dt
		local camera = workspace.CurrentCamera
		if since < EVERY or camera == nil then
			return
		end
		for _, soldier in CollectionService:GetTagged("Soldier") do
			local root = soldier:FindFirstChild("HumanoidRootPart")
			if
				root
				and root:IsA("BasePart")
				and root.Position.Y - SOLES < Ground.WATER + 4
				and (root.Position - camera.CFrame.Position).Magnitude < FAR
			then
				step(root, since)
			end
		end
		since = 0
	end)
end

return Water
