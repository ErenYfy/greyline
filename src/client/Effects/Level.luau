--!strict
-- How much this device can draw right now. Everything here asks `Level.now`.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Quality = require(ReplicatedStorage.Shared.Effects.Quality)

local Level = {}

local MOST = #Quality.levels
Level.now = Quality.levels[MOST] :: Quality.Level

-- Someone who turned their graphics down wants fewer effects as well.
local function wanted(): number
	local ok, chosen = pcall(function()
		return (UserSettings():GetService("UserGameSettings") :: UserGameSettings).SavedQualityLevel.Value
	end)
	if ok and chosen > 0 then
		return if chosen <= 3 then 1 elseif chosen <= 6 then 2 else MOST
	end
	return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then 2 else MOST
end

function Level.start()
	local most = wanted()
	local state = Quality.new(most)
	Level.now = Quality.levels[most]
	RunService.Heartbeat:Connect(function(dt)
		if Quality.step(state, dt) then
			state.level = math.min(state.level, most)
			Level.now = Quality.levels[state.level]
		end
	end)
	task.spawn(function()
		while true do
			task.wait(5)
			local new = wanted()
			if new ~= most then
				most = new
				state = Quality.new(most)
				Level.now = Quality.levels[most]
			end
		end
	end)
end

return Level
