--!strict
-- What lies between a sound and the camera, and where it comes from, as it is
-- when the sound starts: walls take the high tones and some of the distance,
-- what is behind the back or a floor below sounds different from what is in front.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Echo = require("./Echo")
local Muffling = require(ReplicatedStorage.Shared.Muffling)
local Own = require("./Own")

local Walls = {}

local AROUND = 4 -- studs, that close it is oneself
local STOREY = 7 -- studs under the ears where the feet of somebody downstairs may be
local ROOF = 40 -- studs up to it
local ROOM = 0.9 -- seconds a room rings on, as heard from the street
local DRY, WET = -1, -9 -- decibels

local function count(ear: Vector3, position: Vector3): number
	local params = Own.ray()
	return Muffling.walls(ear, position, function(from, move)
		local hit = workspace:Raycast(from, move, params)
		if hit == nil then
			return nil, nil
		end
		-- People and loose things are no walls.
		local solid = hit.Instance:IsA("Terrain") or (hit.Instance :: BasePart).Anchored
		return hit.Position, if solid then Muffling.wall(hit.Material.Name) else 0
	end)
end

-- Call it once the volume and the range are set. `dull` sounds were recorded
-- through a floor already, which only brings them less far. With `room` one
-- hears from the street that it is inside a house.
function Walls.muffle(sound: Sound, position: Vector3, dull: boolean?, room: boolean?)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local ear = camera.CFrame.Position
	local way = position - ear
	if way.Magnitude < AROUND then
		return
	end
	local walls = count(ear, position)
	sound.RollOffMaxDistance *= Muffling.reach(walls)
	if dull then
		return
	end
	local volume, high, mid = Muffling.effect(walls)
	local behind = math.max(0, -way.Unit:Dot(camera.CFrame.LookVector))
	local h, m, l = Muffling.tone(behind, walls >= 1 and way.Y < -STOREY)
	sound.Volume *= volume
	if high + h < -0.5 or l > 0 then
		local tones = Instance.new("EqualizerSoundEffect")
		tones.HighGain, tones.MidGain, tones.LowGain = high + h, mid + m, l
		tones.Parent = sound
	end
	-- Whoever is inside themselves hears their own room (Echo).
	if room and Echo.place == "open" then
		local roof = workspace:Raycast(position + Vector3.new(0, 1, 0), Vector3.new(0, ROOF, 0), Own.ray())
		if roof then
			local ring = Instance.new("ReverbSoundEffect")
			ring.DecayTime, ring.DryLevel, ring.WetLevel = ROOM, DRY, WET
			ring.Parent = sound
		end
	end
end

return Walls
