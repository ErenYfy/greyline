--!strict
-- Watches how fast this screen is and says how much may be drawn on it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Rules = require(ReplicatedStorage.Shared.Speed)

local Speed = {}

local meter = Rules.meter(#Rules.LEVELS)
local since, count, frames = 0, 0, 0

function Speed.now(): Rules.Level
	return Rules.LEVELS[meter.level]
end

-- Pictures in the last second.
function Speed.frames(): number
	return frames
end

function Speed.start()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		meter.level = 2 -- phones and tablets start lower and may go up
	end
	RunService.RenderStepped:Connect(function(dt)
		Rules.step(meter, dt)
		since += dt
		count += 1
		if since >= 1 then
			frames, since, count = math.round(count / since), 0, 0
		end
	end)
end

return Speed
