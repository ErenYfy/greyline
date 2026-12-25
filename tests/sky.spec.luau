--!strict
-- Time of day and weather, and the server that shows them.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Sky = harness.shared("Sky")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local DAY = 86400

return {
	["two raids to pick from, twelve hours apart"] = function()
		for unix = 1_800_000_000, 1_800_000_000 + DAY, 1777 do
			local one, two = Sky.hour(unix, false), Sky.hour(unix, true)
			assert(one >= 0 and one < 24 and math.abs(math.abs(one - two) - 12) < 1e-6)
		end
		local gone = Sky.hour(1_800_000_000 + 35 * 60, false) - Sky.hour(1_800_000_000, false)
		assert(math.abs(gone % 24 - 35 / 60 * Sky.SPEED) < 1e-6)
		assert(Sky.clock(14.4) == "14:24" and Sky.clock(0) == "00:00" and Sky.clock(23.9999) == "23:59")
	end,
	["all kinds of weather come, and never jump"] = function()
		local seen, before = {}, Sky.weather(1_800_000_000)
		for unix = 1_800_000_010, 1_800_000_000 + 30 * DAY, 10 do
			local now = Sky.weather(unix)
			seen[now.kind] = (seen[now.kind] or 0) + 1
			for _, name in { "cover", "thick", "rain", "fog", "wind", "sun" } do
				assert(math.abs(now[name] - before[name]) < 0.04, name)
			end
			before = now
		end
		for _, kind in { "clear", "cloudy", "overcast", "rain", "fog" } do
			assert((seen[kind] or 0) > 5000, kind)
		end
	end,
	["the light changes softly, and keeps the look the map was made with"] = function()
		local cloudy = Sky.kind("cloudy")
		local before = Sky.look(0, cloudy)
		for minute = 1, 1440 do
			local look = Sky.look(minute / 60 % 24, cloudy)
			assert(math.abs(look.brightness - before.brightness) < 0.03)
			for i = 1, 3 do
				assert(math.abs(look.outdoor[i] - before.outdoor[i]) < 2)
				assert(look.outdoor[i] >= 0 and look.outdoor[i] <= 255)
			end
			before = look
		end
		local made = Sky.look(15.6, cloudy)
		assert(math.abs(made.brightness - 2.4) < 1e-6 and math.abs(made.density - 0.36) < 1e-6)
		assert(math.abs(made.haze - 2.1) < 1e-6 and math.round(made.outdoor[2]) == 112)
		-- Seen in Studio: at 30 the night outside is pure black.
		local night, day = Sky.look(0, cloudy), Sky.look(12, cloudy)
		assert(night.outdoor[2] > 80 and night.outdoor[2] < day.outdoor[2], "the night is black, or no night")
		assert(night.brightness < day.brightness / 3, "the night isn't dark")
	end,
	["enemies see less at night and in fog, and hear less in rain"] = function()
		assert(Sky.daylight(12) == 1 and Sky.daylight(0) == 0.25 and Sky.daylight(23.9) == 0.25)
		assert(Sky.sight(Sky.kind("clear")) == 1 and Sky.sight(Sky.kind("fog")) < 0.5)
		assert(Sky.hearing(Sky.kind("rain")) < 0.7 and Sky.hearing(Sky.kind("fog")) > 0.95)
	end,
	["the server moves the sun and tells the clients about rain"] = function()
		local world = Server.new()
		local spawn = instances.new("Part", "PlayerSpawn", world.workspace)
		spawn.CFrame, spawn.Position = CFrame.new(0, 0, -700), Vector3.new(0, 0, -700)
		spawn:AddTag("PlayerSpawn")
		world.boot({ Range = { build = function() end, hit = function() end } })
		local lighting = world.lighting
		local before = lighting.ClockTime
		world.pass(60)
		local moved = (lighting.ClockTime - before) % 24
		assert(moved > 0.1 and moved < 0.13, moved)
		world.workspace:SetAttribute("SkyHour", 2)
		world.workspace:SetAttribute("SkyKind", "rain")
		world.pass(2)
		assert(lighting.ClockTime == 2 and world.workspace:GetAttribute("Rain") == 1)
		assert(world.load("Weather").light() < 0.25 and world.load("Weather").hearing() < 0.7)
	end,
}
