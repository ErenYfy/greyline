--!strict
-- Adds echo to every sound while the player is indoors, and none outside.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Own = require("./Own")
local Surroundings = require(ReplicatedStorage.Shared.Surroundings)

local Echo = {}

Echo.place = "open" :: Surroundings.Place -- where the player is standing
Echo.tail = "open" :: Surroundings.Tail -- what their own shots come back from

Echo.floors = 0 -- between them and the sky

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

local STOREYS, HIGH = 3, 90 -- counted at most, and studs up to the sky
local THICK = 1.5 -- studs behind a ceiling where the next one may begin

local function over(from: Vector3): number
	local params = Own.ray()
	local count, left = 0, HIGH
	while count < STOREYS and left > 0 do
		local hit = workspace:Raycast(from, Vector3.new(0, left, 0), params)
		if hit == nil then
			break
		end
		count += 1
		left -= hit.Distance + THICK
		from = hit.Position + Vector3.new(0, THICK, 0)
	end
	return count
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
				Echo.floors = if Echo.place == "open" then 0 else over(camera.CFrame.Position)
				SoundService.AmbientReverb = REVERB[Echo.place]
			end
			task.wait(EVERY)
		end
	end)
end

return Echo
