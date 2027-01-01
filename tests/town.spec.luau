--!strict
-- Day and night in the mining town, and its lamps.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Sky = harness.shared("Sky")
local Town = harness.shared("Sky/Town")
local Gunsmith = harness.shared("Gunsmith")
local HeadLight = harness.shared("Wear/HeadLight")
local Kinds = harness.shared("Ai/Kinds")
local Kit = harness.shared("Ai/Kit")
local Lamps = harness.shared("Guns/Lamps")
local Senses = harness.shared("Ai/Senses")
local Worn = harness.shared("Wear/Worn")
local arena = require("./arena")
local Vector3 = harness.Vector3

local function near(a: { number }, b: { number }): boolean
	return math.abs(a[1] - b[1]) < 0.5 and math.abs(a[2] - b[2]) < 0.5 and math.abs(a[3] - b[3]) < 0.5
end

-- A raid in the town with one street lamp, one lamp in a room and one window.
local function start(): any
	local world = Server.new()
	world.workspace:SetAttribute("Mist", true)
	local folder = instances.new("Folder", "Lamps", world.workspace)
	local function lamp(kind: string, at: any, range: number, marks: { string }): any
		local part = instances.new("Part", "Part", folder)
		part.Position, part.CFrame = at, harness.CFrame.new(at)
		for _, mark in marks do
			part:SetAttribute(mark, true)
		end
		local light = instances.new(kind, "Light", part)
		light.Range, light.Brightness, light.Angle = range, 2.4, 128
		return part
	end
	return {
		world = world,
		street = lamp("SpotLight", Vector3.new(0, 14, 0), 34, {}),
		glow = lamp("PointLight", Vector3.new(0, 13.7, 0), 9, { "Plain" }),
		room = lamp("PointLight", Vector3.new(40, 9, 0), 14, {}),
		way = lamp("PointLight", Vector3.new(90, 9, 0), 13, { "WayOut" }),
		dead = lamp("SpotLight", Vector3.new(28.1, 8, 331), 34, {}),
		window = lamp("SpotLight", Vector3.new(60, 9, 0), 26, { "Window" }),
	}
end

return {
	["in the dark an enemy without a light is as blind as a player, and by day nothing changed"] = function()
		local eyes = { range = 200, angle = 120, close = 4, ears = 1 }
		local function seen(light: number, far: number, crouched: boolean): number
			return Senses.notice(eyes, Vector3.zero, Vector3.new(0, 0, -1), {
				position = Vector3.new(0, 0, -far),
				speed = 10,
				crouched = crouched,
				light = light,
				reach = 110,
			})
		end
		local dark = Town.daylight(1)
		assert(seen(dark, 13, false) == 0 and seen(dark, 8, true) == 0, "sees in the dark")
		assert(seen(dark, 5, false) > 0 and seen(0.9, 60, false) > 0.5, "blind in the light too")
		assert(Town.daylight(12) == 1)
	end,
	["nearly everybody with a gun has a light at night, those with none do without by day"] = function()
		local function share(kind: string, night: boolean): number
			local with = 0
			for seed = 1, 60 do
				local made = 0
				local person, gun = Kit.make(Kinds.get(kind), 0.5, arena.random(seed), function()
					made += 1
					return `n{made}`
				end, night)
				if
					(gun and #Lamps.of(gun, Gunsmith.gun(gun)) > 0)
					or HeadLight.of(Worn.list(person)) ~= nil
				then
					with += 1
				end
			end
			return with / 60
		end
		assert(share("drifter", true) > 0.85 and share("drifter", false) < 0.75)
		assert(share("mole", true) == 0, "a mole with a light")
	end,
	["two in the afternoon is the town as it was made"] = function()
		local look = Town.look(14, Sky.kind("cloudy"))
		assert(near(look.fog, { 160, 165, 156 }) and near(look.outdoor, { 126, 129, 123 }))
		assert(near(look.ambient, { 112, 113, 108 }) and math.abs(look.brightness - 0.55) < 1e-6)
		assert(math.abs(look.fogEnd - 230) < 1e-6 and look.windows > 0.99 and look.sky == "dry_12")
		assert(math.abs(look.reach - 110) < 1e-6)
	end,
	["the night is black without a light, whatever the screen is set to, and comes softly"] = function()
		for _, kind in { "clear", "cloudy", "overcast", "rain", "fog" } do
			local weather = Sky.kind(kind)
			local before = Town.look(0, weather)
			for minute = 1, 1440 do
				local look = Town.look(minute / 60 % 24, weather)
				for i = 1, 3 do
					assert(math.abs(look.fog[i] - before.fog[i]) < 2.5, `{kind} {minute}`)
					assert(look.fog[i] < look.outdoor[i] * 2.1 + 1, "mist brighter than all else")
				end
				before = look
			end
			-- A white wall in what is left of the light, after contrast and `black`.
			local night = Town.look(1, weather)
			for _, light in { night.ambient, night.outdoor, night.fog } do
				local drawn = math.max(light[1], light[2], light[3]) / 255 * 2 ^ (night.exposure / 2.2)
				assert(drawn < 0.03, `{kind}: too bright by itself`)
				assert(
					(drawn - 0.5) * (1 + night.contrast) + 0.5 - night.black < 0,
					`{kind}: can be brought back`
				)
			end
			assert(night.brightness == 0, "moonlight")
			assert(Town.look(1, weather).windows == 0 and string.match(Town.look(1, weather).sky, "_0$"))
		end
		local night, day = Town.look(1, Sky.kind("cloudy")), Town.look(12, Sky.kind("cloudy"))
		assert(night.outdoor[2] < day.outdoor[2] * 0.45)
		assert(night.outdoor[3] > night.outdoor[1], "the night isn't blue")
	end,
	["the picture of the sky has the colour of the mist it stands behind"] = function()
		local weather = Sky.kind("cloudy")
		for hour = 0, 23.95, 0.05 do
			local step = Town.step(hour)
			local made = Town.look(4.4 + step * 4.2 / Town.STEPS, weather).fog
			local now = Town.look(hour, weather).fog
			assert(math.abs(made[2] - now[2]) < 14, `{hour}: {made[2]} and {now[2]}`)
		end
	end,
	["fog and rain bring the end of what anybody sees closer"] = function()
		local dry, wet = Town.look(12, Sky.kind("cloudy")), Town.look(12, Sky.kind("rain"))
		local thick = Town.look(12, Sky.kind("fog"))
		assert(wet.fogEnd < dry.fogEnd * 0.75 and thick.fogEnd < wet.fogEnd and thick.fogEnd > 100)
		assert(thick.reach < thick.fogEnd / 2 and wet.sky == "wet_12")
		-- On a clear day long sights are worth carrying.
		local clear = Town.look(12, Sky.kind("clear"))
		assert(clear.fogEnd > dry.fogEnd * 1.5 and clear.reach > dry.reach * 1.5)
	end,
	["green lamps, street lamps and lamps in rooms are weaker by day"] = function()
		local s = start()
		local spawn = instances.new("Part", "PlayerSpawn", s.world.workspace)
		spawn.CFrame, spawn.Position = harness.CFrame.new(0, 0, -700), Vector3.new(0, 0, -700)
		spawn:AddTag("PlayerSpawn")
		s.world.workspace:SetAttribute("SkyHour", 1)
		s.world.workspace:SetAttribute("SkyKind", "cloudy")
		s.world.boot({ Range = { build = function() end, hit = function() end } })
		local light = s.way:FindFirstChildWhichIsA("PointLight")
		local night = light.Brightness
		local post = s.street:FindFirstChildWhichIsA("SpotLight")
		local bright = post.Brightness
		s.world.workspace:SetAttribute("Power", true)
		assert(post.Brightness > bright * 0.4 and post.Brightness < bright * 0.8, post.Brightness)
		assert(light.Brightness > 0 and light.Brightness < night * 0.5, light.Brightness)
		-- In a room the lamp makes up for what the windows don't give.
		local lamp = s.room:FindFirstChildWhichIsA("PointLight")
		s.world.workspace:SetAttribute("Windows", 1)
		local noon = lamp.Brightness
		assert(noon > 0.5 and noon < 1.2, `a black gun is grey next to it: {noon}`)
		s.world.workspace:SetAttribute("Windows", 0.2)
		assert(lamp.Brightness > noon * 2, "the room is dark at dawn")
		s.world.workspace:SetAttribute("Power", false)
		assert(light.Brightness == night and post.Brightness == bright and lamp.Brightness == 2.4)
	end,
	["the server lights the town, and its lamps count and break"] = function()
		local s = start()
		local spawn = instances.new("Part", "PlayerSpawn", s.world.workspace)
		spawn.CFrame, spawn.Position = harness.CFrame.new(0, 0, -700), Vector3.new(0, 0, -700)
		spawn:AddTag("PlayerSpawn")
		s.world.workspace:SetAttribute("SkyHour", 1)
		s.world.workspace:SetAttribute("SkyKind", "cloudy")
		s.world.boot({ Range = { build = function() end, hit = function() end } })
		assert(not s.street:HasTag("MapLamp") and not s.glow:HasTag("MapLamp"), "mains at night")
		s.world.load("TownLamps").feed(function(at: any, run: () -> ())
			if at.Z < 100 then
				run()
			end
		end)
		local lighting, weather = s.world.lighting, s.world.load("Weather")
		assert(lighting:FindFirstChildOfClass("Atmosphere") == nil, "mist with an end needs none")
		assert(lighting.FogEnd > 200 and lighting.FogColor.G < 0.1)
		assert(s.world.workspace:GetAttribute("Windows") == 0 and s.world.workspace:GetAttribute("Dark"))
		assert(weather.light() < 0.3 and math.abs(weather.reach() - 110) < 1)

		assert(s.street:HasTag("MapLamp") and s.glow:HasTag("MapLamp") and s.room:HasTag("MapLamp"))
		assert(s.room:GetAttribute("Inside") and not s.street:GetAttribute("Inside"))
		assert(
			not s.dead:HasTag("MapLamp") and s.world.workspace:FindFirstChild("DeadLamp"),
			"power at night"
		)
		s.world.workspace:SetAttribute("SkyHour", 13)
		s.world.pass(2)
		assert(s.dead:HasTag("MapLamp") and s.world.workspace:FindFirstChild("DeadLamp") == nil)
		assert(s.world.workspace:GetAttribute("Windows") > 0.9)
		s.world.workspace:SetAttribute("SkyHour", 1)
		s.world.pass(2)
		assert(not s.dead:HasTag("MapLamp"), "it burns on")
		assert(s.window:HasTag("MapWindow") and not s.window:HasTag("MapLamp"))
		local glow = s.world.load("Ai/Glow")
		local body = instances.character(s.world.workspace, Vector3.new(0, 3, 0))
		assert(glow.on(body, Vector3.new(0, 3, 0), 1) > 0.5, "nobody sees who stands under it")

		local burst = s.world.load("Grenades").burst
		burst(Vector3.new(0, 1, 0), { damage = 0, reach = 0, inner = 1 }, "frag")
		assert(not s.street:HasTag("MapLamp") and s.street:FindFirstChild("Light") == nil, "it still shines")
		assert(not s.glow:HasTag("MapLamp"), "its glow is left")
		assert(s.room:HasTag("MapLamp"), "one far away went out too")
		assert(glow.on(body, Vector3.new(0, 3, 0), 10) < 0.3, "still lit")
	end,
}
