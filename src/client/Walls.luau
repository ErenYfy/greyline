--!strict
-- Muffles a sound by the walls between it and the camera, as they are when it starts.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Muffling = require(ReplicatedStorage.Shared.Muffling)
local Own = require("./Own")

local Walls = {}

-- Everything else stops sound like brick.
local THIN: { [Enum.Material]: number } = {
	[Enum.Material.Glass] = 0.5,
	[Enum.Material.Wood] = 0.7,
	[Enum.Material.WoodPlanks] = 0.7,
	[Enum.Material.Fabric] = 0.2,
	[Enum.Material.LeafyGrass] = 0.2,
}

-- Call it once the volume is set.
function Walls.muffle(sound: Sound, position: Vector3)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local params = Own.ray()
	local walls = Muffling.walls(camera.CFrame.Position, position, function(from, move)
		local hit = workspace:Raycast(from, move, params)
		if hit == nil then
			return nil, nil
		end
		-- People and loose things are no walls.
		local solid = hit.Instance:IsA("Terrain") or (hit.Instance :: BasePart).Anchored
		return hit.Position, if solid then THIN[hit.Material] or 1 else 0
	end)
	if walls <= 0 then
		return
	end
	local volume, high, mid = Muffling.effect(walls)
	sound.Volume *= volume
	local tones = Instance.new("EqualizerSoundEffect")
	tones.HighGain, tones.MidGain, tones.LowGain = high, mid, 0
	tones.Parent = sound
end

return Walls
