--!strict
-- Watches how fast this screen is and says how much may be drawn on it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage.Shared.Speed)

local Speed = {}

local meter = Rules.meter(2) -- a good computer goes up soon, a weak one never stutters first
local since, count, frames = 0, 0, 0
local wish = 0 -- the level the player wants; 0 is what the screen can do
local changed: ((level: number) -> ())? = nil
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

-- Starts where the last raid on it ended up; 0 is not known.
function Speed.begin(found: number)
	if found > 0 then
		meter.level = found
		mix()
	end
end

-- Calls back when it found another level by itself.
function Speed.onChange(callback: (level: number) -> ())
	changed = callback
end

-- Pictures in the last second.
function Speed.frames(): number
	return frames
end

function Speed.start()
	RunService.RenderStepped:Connect(function(dt)
		if wish == 0 and Rules.step(meter, dt) then
			mix()
			if changed then
				changed(meter.level)
			end
		end
		since += dt
		count += 1
		if since >= 1 then
			frames, since, count = math.round(count / since), 0, 0
		end
	end)
end

return Speed
