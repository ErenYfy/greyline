--!strict
-- Adds echo to every sound while the player is indoors, and none outside.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Own = require("./Own")
local Surroundings = require(ReplicatedStorage.Shared.Surroundings)

local Echo = {}

Echo.place = "open" :: Surroundings.Place -- where the player is standing

local EVERY = 0.4 -- seconds between looks around

local REVERB: { [Surroundings.Place]: Enum.ReverbType } = {
	open = Enum.ReverbType.NoReverb,
	room = Enum.ReverbType.Room,
	hall = Enum.ReverbType.StoneRoom,
}

local function look(from: Vector3): Surroundings.Place
	local params = Own.ray()
	local distances: { number | false } = {}
	for i, way in Surroundings.LOOKS do
		local result =
			workspace:Raycast(from, Vector3.new(way.x, way.y, way.z).Unit * Surroundings.REACH, params)
		distances[i] = if result then result.Distance else false
	end
	return Surroundings.judge(distances)
end

function Echo.start()
	task.spawn(function()
		while true do
			local camera = workspace.CurrentCamera
			if camera then
				Echo.place = look(camera.CFrame.Position)
				SoundService.AmbientReverb = REVERB[Echo.place]
			end
			task.wait(EVERY)
		end
	end)
end

return Echo
