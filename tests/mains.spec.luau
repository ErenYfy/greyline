--!strict
-- The town's main switch: who can throw it, what comes on when, which door it
-- opens, and that enemies come to look.
local harness = require("./harness")
local instances = require("./instances")
local Rules = harness.shared("Raid/Mains")
local Server = require("./server")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local AT = Vector3.new(0, 3, 0)
local FAR = Vector3.new(0, 14, 110)

-- A small town at night: a switch, a street lamp close to it and one far away,
-- a fire, and a steel door with an electric lock.
local function start(hour: number?): any
	local world = Server.new()
	world.workspace:SetAttribute("Mist", true)
	world.workspace:SetAttribute("SkyHour", hour or 1)
	world.workspace:SetAttribute("SkyKind", "cloudy")
	local folder = instances.new("Folder", "Lamps", world.workspace)
	local function lamp(kind: string, at: any): any
		local part = instances.new("Part", "Part", folder)
		part.Position, part.CFrame = at, CFrame.new(at)
		local light = instances.new(kind, "Light", part)
		light.Range, light.Brightness, light.Angle = 34, 2.4, 128
		return part
	end
	local function mark(tag: string, at: any): any
		local part = instances.new("Part", tag, world.workspace)
		part.CFrame, part.Position = CFrame.new(at), at
		part:AddTag(tag)
		return part
	end
	mark("PlayerSpawn", Vector3.new(0, 0, -700))
	mark("DoorPoint", Vector3.new(60, 0, 0)):SetAttribute("Prop", "steel_door")
	local other = mark("DoorPoint", Vector3.new(80, 0, 0))
	other:SetAttribute("Prop", "steel_door")
	mark("MainsDoor", Vector3.new(60, 1, 1))
	local s = {
		world = world,
		switch = mark("MainsSwitch", Vector3.new(0, 4.5, -3)),
		near = lamp("SpotLight", Vector3.new(0, 14, 12)),
		far = lamp("SpotLight", FAR),
		shot = lamp("SpotLight", Vector3.new(30, 14, 12)),
		fire = lamp("PointLight", Vector3.new(-40, 3, 0)),
		door = nil :: any,
		player = nil :: any,
	}
	-- The glass of the near one is a piece of its own, that of the shot one too.
	local street = instances.new("Folder", "Street", world.workspace)
	for name, light in { glass_near = s.near, glass_shot = s.shot } do
		local glass = instances.new("Part", name, street)
		glass.Material, glass.Color = "Neon", "warm"
		light:SetAttribute("Bulb", name)
	end
	world.boot({ Range = { build = function() end, hit = function() end } })
	s.player = world.join(1, AT)
	world.pass(0.5)
	for _, door in world.tagged("Door") do
		if door:GetAttribute("Mains") then
			s.door = door
		end
	end
	return s
end

local function noises(world: any): { any }
	local list = {}
	local ai = world.load("Ai")
	local real = ai.hear
	ai.hear = function(at: any, loudness: number, by: any)
		table.insert(list, { at = at, loud = loudness, by = by })
		real(at, loudness, by)
	end
	return list
end

return {
	["power goes through the town, near things first, and a lamp flickers before it burns"] = function()
		assert(Rules.after(0, 0) > 1 and Rules.after(400, 0) > Rules.after(100, 1))
		assert(Rules.after(450, 1) < 15, "the last ones take too long")
		assert(Rules.flicker(0.1) == 0 and Rules.flicker(0.65) > 0.8 and Rules.flicker(0.75) < 0.3)
		assert(Rules.flicker(Rules.FLICKER) == 1 and Rules.flicker(1000) == 1)
	end,
	["throwing it brings the lamps back one after another and opens the electric door"] = function()
		local s = start()
		local world = s.world
		assert(s.fire:HasTag("MapLamp") and not s.near:HasTag("MapLamp") and not s.far:HasTag("MapLamp"))
		assert(s.door and s.door:GetAttribute("Locked") and s.door:GetAttribute("Turn") == 0)
		local locked = 0
		for _, door in world.tagged("Door") do
			locked += if door:GetAttribute("Locked") then 1 else 0
		end
		assert(locked == 1, "a door without the mark is locked too")
		local heard = noises(world)
		world.load("Grenades").burst(s.shot.Position, { damage = 0, reach = 0, inner = 1 }, "frag")
		table.clear(heard)

		world.ask(s.player, "MainsThrow")
		-- Who did it learns what it opens, the others only that there is power.
		assert(string.find(world.last(s.player, "ProgressNews")[1], "Post Office"))
		assert(type(s.switch:GetAttribute("On")) == "number")
		local street = world.workspace:FindFirstChild("Street")
		local glass, broken = street:FindFirstChild("glass_near"), street:FindFirstChild("glass_shot")
		assert(glass.Color ~= "warm" and broken.Color ~= "warm", "a dead lamp glows")
		assert(#heard == 1 and heard[1].loud == Rules.LOUD and heard[1].by == nil)
		assert(not s.near:HasTag("MapLamp") and s.door:GetAttribute("Locked"), "at once")
		world.pass(Rules.after(12, 1) + 0.1)
		assert(s.near:HasTag("MapLamp") and s.near:GetAttribute("Fed"))
		assert(glass.Color == "warm")
		world.pass(Rules.after(130, 1))
		assert(s.far:HasTag("MapLamp") and not s.door:GetAttribute("Locked"))
		assert(not s.shot:HasTag("MapLamp"), "a lamp that was shot out burns again")
		assert(broken.Color ~= "warm")
		assert(#heard == 2 and heard[2].loud == Rules.BELL, "no bell over the door")

		-- It stays on, and nobody throws it twice.
		world.ask(s.player, "MainsThrow")
		assert(#heard == 2)
		world.workspace:SetAttribute("SkyHour", 13)
		world.pass(2)
		world.workspace:SetAttribute("SkyHour", 1)
		world.pass(2)
		assert(s.near:HasTag("MapLamp"), "off again after a day")
	end,
	["only from close by, alive, and with nothing solid in between"] = function()
		local s = start()
		local world = s.world
		local root = s.player.Character.PrimaryPart
		local function at(place: any)
			instances.move(s.player.Character, CFrame.new(place))
			world.load("Characters").moved(s.player, place)
			world.pass(2)
			world.ask(s.player, "MainsThrow")
		end
		at(Vector3.new(0, 3, 14))
		assert(s.switch:GetAttribute("On") == nil, "from too far")
		world.wall = function(from: any, move: any): any
			local crosses = from.Z > -1 and from.Z + move.Z < -1
			return if crosses then { Position = Vector3.new(0, 3, -1), Normal = Vector3.zAxis } else nil
		end
		at(AT)
		assert(s.switch:GetAttribute("On") == nil, "through a wall")
		world.wall = function() end
		at(AT)
		assert(root.Parent and s.switch:GetAttribute("On"), "not even from here")
	end,
	["by day the lamps burn anyway, and it still opens the door"] = function()
		local s = start(13)
		assert(s.near:HasTag("MapLamp") and s.door:GetAttribute("Locked"))
		s.world.ask(s.player, "MainsThrow")
		s.world.pass(Rules.after(130, 1))
		assert(not s.door:GetAttribute("Locked") and s.near:GetAttribute("Fed") == nil)
		s.world.workspace:SetAttribute("SkyHour", 1)
		s.world.pass(2)
		assert(s.near:HasTag("MapLamp"), "dead when the night comes")
	end,
	["a locked electric door takes no key and no push"] = function()
		local s = start()
		local world = s.world
		instances.move(s.player.Character, CFrame.new(60, 3, 3))
		world.load("Characters").moved(s.player, Vector3.new(60, 3, 3))
		world.pass(1)
		world.ask(s.player, "DoorUse", s.door)
		assert(s.door:GetAttribute("Turn") == 0 and world.last(s.player, "DoorNo")[1] == s.door)
		world.load("Doors").push(Vector3.new(61, 3, 3), Vector3.new(0, 0, -1))
		assert(s.door:GetAttribute("Turn") == 0, "an enemy opens it")
		s.door:SetAttribute("Material", "wood")
		assert(not harness.shared("Map/Doors").gives(s.door), "a boot opens it")
	end,
}
