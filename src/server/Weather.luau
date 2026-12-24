--!strict
-- Moves the sun and the weather of a raid. Clients see the light by themselves;
-- for rain and wind they read the attributes Rain, Fog and Wind on Workspace.
--
-- For trying things out, set the attributes SkyHour or SkyKind on Workspace.
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Sky = require(ReplicatedStorage.Shared.Sky)

local Weather = {}

local EVERY = 1 -- seconds; the sun moves a thirtieth of a degree in that time
local GUST = Vector3.new(14, 0, 9) -- studs per second in the strongest wind

local STORM = 0.8 -- rain with thunder in it

local random = Random.new()
local late = false
local hour = 12
local weather: Sky.Weather = assert(Sky.kind("cloudy"))
local air: Atmosphere
local clouds: Clouds
local grade: ColorCorrectionEffect

local function colour(shade: Sky.Shade): Color3
	return Color3.fromRGB(math.round(shade[1]), math.round(shade[2]), math.round(shade[3]))
end

-- The lamps outside. The map can add more of them at any time.
local function lamps()
	local on = Sky.dark(hour, weather)
	for _, light in CollectionService:GetTagged("NightLamp") do
		if (light :: Light).Enabled ~= on then
			(light :: Light).Enabled = on
		end
	end
end

local function show()
	local look = Sky.look(hour, weather)
	Lighting.ClockTime = hour
	Lighting.Brightness = look.brightness
	Lighting.Ambient = colour(look.ambient)
	Lighting.OutdoorAmbient = colour(look.outdoor)
	Lighting.ExposureCompensation = look.exposure
	air.Density = look.density
	air.Haze = look.haze
	air.Color = colour(look.air)
	air.Decay = colour(look.decay)
	clouds.Cover = weather.cover
	clouds.Density = weather.thick
	clouds.Color = colour(look.cloud)
	grade.TintColor = colour(look.tint)
	workspace.GlobalWind = GUST * weather.wind
	workspace:SetAttribute("Rain", weather.rain)
	workspace:SetAttribute("Fog", weather.fog)
	workspace:SetAttribute("Wind", weather.wind)
	lamps()
end

local function update()
	local unix = workspace:GetServerTimeNow()
	local fixedHour, fixedKind = workspace:GetAttribute("SkyHour"), workspace:GetAttribute("SkyKind")
	hour = if type(fixedHour) == "number" then fixedHour % 24 else Sky.hour(unix, late)
	weather = (if type(fixedKind) == "string" then Sky.kind(fixedKind) else nil) or Sky.weather(unix)
	show()
end

-- Which of the two times of day this raid has.
function Weather.setLate(value: boolean)
	late = value
	update()
end

-- 0 to 1: how well enemies see now, in the dark and in fog.
function Weather.light(): number
	return Sky.daylight(hour) * Sky.sight(weather)
end

-- 0 to 1: how much of a noise gets through the rain.
function Weather.hearing(): number
	return Sky.hearing(weather)
end

function Weather.start()
	Lighting.GeographicLatitude = 58
	air = Instance.new("Atmosphere")
	air.Offset = 0.1
	air.Parent = Lighting
	clouds = Instance.new("Clouds")
	clouds.Parent = workspace.Terrain
	grade = Instance.new("ColorCorrectionEffect")
	grade.Contrast = 0.08
	grade.Saturation = -0.12
	grade.Parent = Lighting
	update()
	task.spawn(function()
		while true do
			task.wait(random:NextNumber(20, 70))
			if weather.rain > STORM then
				Net.event("Thunder"):FireAllClients(random:NextNumber(0.6, 7))
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(EVERY)
			update()
		end
	end)
end

return Weather
