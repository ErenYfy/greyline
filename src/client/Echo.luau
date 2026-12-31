--!strict
-- Adds echo to every sound while the player is indoors, and none outside.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Own = require("./Own")
local Surroundings = require(ReplicatedStorage.Shared.Surroundings)

local Echo = {}

Echo.place = "open" :: Surroundings.Place -- where the player is standing
Echo.tail = "open" :: Surroundings.Tail -- what their own shots come back from

local EVERY = 0.4 -- seconds between looks around

local REVERB: { [Surroundings.Place]: Enum.ReverbType } = {
	open = Enum.ReverbType.NoReverb,
	room = Enum.ReverbType.Room,
	hall = Enum.ReverbType.StoneRoom,
}

-- How far it is to the first thing each way.
local function look(from: Vector3): { number | false }
	local params = Own.ray()
	local distances: { number | false } = {}
	for i, way in Surroundings.LOOKS do
		local result =
			workspace:Raycast(from, Vector3.new(way.x, way.y, way.z).Unit * Surroundings.REACH, params)
		distances[i] = if result then result.Distance else false
	end
	return distances
end

-- What a shot fired there comes back from.
function Echo.around(from: Vector3): Surroundings.Tail
	return Surroundings.tail(look(from))
end

function Echo.start()
	task.spawn(function()
		while true do
			local camera = workspace.CurrentCamera
			if camera then
				local distances = look(camera.CFrame.Position)
				Echo.place = Surroundings.judge(distances)
				Echo.tail = Surroundings.tail(distances)
				SoundService.AmbientReverb = REVERB[Echo.place]
			end
			task.wait(EVERY)
		end
	end)
end

return Echo
