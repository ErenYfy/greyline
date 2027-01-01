--!strict
-- Watches how fast this screen is and says how much may be drawn on it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Rules = require(ReplicatedStorage.Shared.Speed)

local Speed = {}

local meter = Rules.meter(#Rules.LEVELS)
local since, count, frames = 0, 0, 0
local wish = 0 -- the level the player wants; 0 is what the screen can do
local parts: { [string]: number } = {} -- and for some parts of it
local level = Rules.LEVELS[meter.level]

local function mix()
	level = Rules.mix(if wish > 0 then wish else meter.level, parts)
end

function Speed.now(): Rules.Level
	return level
end

-- 1 to 3, for the settings page.
function Speed.level(): number
	return if wish > 0 then wish else meter.level
end

-- What the player set, see Settings.DRAWN.
function Speed.set(settings: { [string]: any })
	wish, parts = settings.detail, settings :: any
	mix()
end

-- Pictures in the last second.
function Speed.frames(): number
	return frames
end

function Speed.start()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		meter.level = 2 -- phones and tablets start lower and may go up
		mix()
	end
	RunService.RenderStepped:Connect(function(dt)
		if wish == 0 and Rules.step(meter, dt) then
			mix()
		end
		since += dt
		count += 1
		if since >= 1 then
			frames, since, count = math.round(count / since), 0, 0
		end
	end)
end

return Speed
