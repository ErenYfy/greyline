--!strict
-- Watches how fast this screen is and says how much may be drawn on it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Rules = require(ReplicatedStorage.Shared.Speed)

local Speed = {}

local meter = Rules.meter(#Rules.LEVELS)

function Speed.now(): Rules.Level
	return Rules.LEVELS[meter.level]
end

function Speed.start()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		meter.level = 2 -- phones and tablets start lower and may go up
	end
	RunService.RenderStepped:Connect(function(dt)
		Rules.step(meter, dt)
	end)
end

return Speed
