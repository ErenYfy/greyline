--!strict
-- What is drawn of the lights and lasers on guns, on a pretend computer.
local machine = require("./machine")
local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local WALL = 40 -- studs in front of whatever is shone at it

type Lamp = { kind: string, id: string }

-- The own gun in the hands with these on it, and another one held by somebody
-- 20 studs ahead, pointing back at the eyes.
local function look(
	own: { Lamp },
	mode: string?,
	through: string?,
	others: { Lamp }?,
	theirs: string?,
	wall: number?,
	busy: boolean? -- the gun hangs on its sling, the hands do something else
): any
	local WALL = wall or WALL
	local pc = machine.new({ width = 1280, height = 720 } :: any)
	local lamps: { any } = {}
	for i, lamp in own do
		lamps[i] = { kind = lamp.kind, id = lamp.id, frame = CFrame.new(0.1, 0, -1) }
	end
	local gun = pc.shared("Guns").get("ar556_sentry")
	pc.client("GunController").view = function()
		return { gun = gun, frame = CFrame.new(0, -0.3, -1), lamps = lamps, aimed = true }
	end
	if busy then
		pc.client("GunController").view = function() end
		pc.client("GunController").slung = function()
			return lamps
		end
	end
	pc.client("Vision").through = function()
		return through
	end
	rawset(pc.workspace, "Raycast", function(_, from: any, way: any)
		return if way.Magnitude < WALL
			then nil
			else { Position = from + way.Unit * WALL, Normal = -way.Unit, Distance = WALL }
	end)
	pc.camera.CFrame = CFrame.new(0, 5, 0)
	local me = pc.make("Model", "Me", pc.workspace)
	me:SetAttribute("Lamps", mode)
	pc.player.Character = me
	if others then
		local soldier = pc.make("Model", "Other", pc.workspace)
		soldier:SetAttribute("Lamps", theirs)
		local mount = pc.make("Part", "HeldGun", soldier)
		mount.CFrame = CFrame.new(0, 5, -20) * CFrame.Angles(0, math.pi, 0)
		for _, lamp in others do
			local point = pc.make("Attachment", "Lamp", mount)
			point:SetAttribute("Lamp", lamp.kind)
			point:SetAttribute("Of", lamp.id)
			rawset(point, "WorldCFrame", mount.CFrame)
		end
		soldier:AddTag("Soldier")
	end
	pc.client("GunLamps").start()
	for _ = 1, if busy then 60 else 2 do
		pc.step(1 / 60)
	end
	local seen: any = { pc = pc, lights = {}, dots = {}, lines = 0, glares = {}, near = 0 }
	for _, thing in pc.workspace.GunLamps:GetDescendants() do
		if thing:IsA("SpotLight") and thing.Enabled then
			table.insert(seen.lights, thing)
		elseif thing:IsA("Part") and thing.Shape == roblox.Enum.PartType.Ball and thing.Transparency < 1 then
			table.insert(seen.dots, thing)
		elseif thing:IsA("PointLight") and thing.Enabled and thing.Range < 10 then
			seen.near = thing.Brightness
		elseif thing:IsA("Beam") and thing.Enabled and thing.Texture == "" then
			seen.lines += 1
		elseif thing:IsA("BillboardGui") and thing.Enabled and #thing:GetChildren() == 2 then
			table.insert(seen.glares, thing)
		end
	end
	return seen
end

local function part(id: string, ...: string): { Lamp }
	local list = {}
	for _, kind in { ... } do
		table.insert(list, { kind = kind, id = id })
	end
	return list
end

return {
	["every light has its own look, and the own gun stands in it"] = function()
		local far = look(part("tac_light_harbor", "light"), "light").lights
		local wide = look(part("tac_scout", "light"), "light").lights
		assert(#far == 2 and #wide == 2)
		assert(far[1].Angle < wide[1].Angle and far[2].Brightness > wide[2].Brightness)
		assert(far[1].Shadows and far[2].Shadows, "the barrel throws no shadow")
		local old = look(part("tac_hornet_ring", "light"), "light").lights[1]
		assert(old.Color.B < 0.7 and wide[1].Color.B > 0.95, "a bulb is yellow, a diode isn't")
	end,
	["the own gun is lit a little behind its light, more at a wall, and not at all without"] = function()
		local light = part("tac_scout", "light")
		local open = look(light, "light", nil, nil, nil, 1000).near
		local wall = look(light, "light", nil, nil, nil, 4).near
		assert(open > 4 and wall > open and wall <= 9, `{open} {wall}`)
		assert(look(light, nil).near == 0 and look(part("tac_laser", "laser"), "laser").near == 0)
	end,
	["a gun on its sling lights the ground ahead, weaker, without a laser"] = function()
		local all = part("tac_scout", "light", "laser")
		local held = look(all, "light").lights
		local slung = look(all, "light", nil, nil, nil, 1000, true)
		assert(#slung.lights == 2 and slung.lights[2].Brightness < held[2].Brightness * 0.6)
		local way = slung.lights[1].Parent.CFrame.LookVector
		assert(way.Y < -0.5 and way.Z < -0.5, `{way}`)
		assert(slung.near > 2, "the hands are black")
		assert(#look(all, "laser", nil, nil, nil, nil, true).dots == 0)
		assert(#look(all, nil, nil, nil, nil, nil, true).lights == 0)
	end,
	["whoever walks out of the raid keeps the light on that was on, and no other"] = function()
		local function film(mode: string?, dark: number): number
			local pc = look(part("tac_scout", "light"), mode).pc
			pc.player.Character:SetAttribute("Lamps", nil) -- home already
			for _ = 1, dark * 60 do
				pc.step(1 / 60)
			end
			local most = 0
			for i = 1, 180 do
				pc.step(1 / 60)
				pc.camera.CFrame = CFrame.new(0, 5, -i / 60)
				pc.client("Lamps").film(pc.camera.CFrame)
				local lights = 0
				for _, thing in pc.workspace.Lamps:GetDescendants() do
					if thing:IsA("SpotLight") and thing.Enabled then
						lights += 1
						assert(thing.Parent.CFrame.Position.Z <= -i / 60, "it stays behind")
					end
				end
				assert(i == 1 or lights == most, "it goes out on the way")
				most = lights
			end
			return most
		end
		assert(film("light", 0.1) == 2)
		assert(film(nil, 0.1) == 0 and film("light", 3) == 0)
	end,
	["a visible laser is a dot of its own colour and lights nothing"] = function()
		local red = look(part("tac_laser", "laser", "infrared"), "laser")
		local green = look(part("tac_laser_ergo", "laser", "infrared"), "laser")
		for _, seen in { red, green } do
			assert(#seen.lights == 0 and #seen.dots == 1 and seen.lines == 0)
		end
		assert(red.dots[1].Color.R > 0.9 and green.dots[1].Color.G > 0.9)
		assert(math.abs(red.dots[1].Position.Z + WALL) < 4 and red.dots[1].Position.Y < 5.2)
	end,
	["infrared is there for night vision only"] = function()
		local pair = part("tac_laser", "laser", "infrared")
		for _, eyes in { "none", "thermal" } do
			local through = if eyes == "none" then nil else eyes
			local own = look(pair, "infrared", through)
			assert(#own.lights == 0 and #own.dots == 0 and own.lines == 0, eyes)
			local other = look({}, nil, through, pair, "infrared")
			assert(#other.lights == 0 and #other.dots == 0 and #other.glares == 0, eyes)
		end
		local own = look(pair, "infrared", "night")
		assert(#own.lights == 1 and #own.dots == 1 and own.lines == 1)
		local other = look({}, nil, "night", pair, "infrared")
		assert(
			#other.lights == 1 and #other.dots == 1 and #other.glares == 1,
			"nobody sees who points at them"
		)
	end,
	["who points at you with a light or a laser shows where they are"] = function()
		local light = look({}, nil, nil, part("tac_scout", "light"), "light")
		assert(#light.lights == 2 and #light.glares == 1)
		assert(light.lights[1].Shadows, "it would shine through the wall between")
		local laser = look({}, nil, nil, part("tac_laser", "laser"), "laser")
		assert(#laser.glares == 1 and #laser.dots == 1 and #laser.lights == 0)
		assert(laser.glares[1].Size.X.Scale < light.glares[1].Size.X.Scale)
	end,
	["a strong narrow light reaches twice as far as an old bulb, one without a shadow never"] = function()
		local function far(seen: any): number
			local most = 0
			for _, light in seen.lights do
				most = math.max(most, light.Range)
			end
			return most
		end
		local strong = far(look(part("tac_light_harbor", "light"), "light"))
		local bulb = far(look(part("tac_obsidian_light", "light"), "light"))
		assert(strong == 120 and bulb <= 65, `{strong} {bulb}`)
		assert(far(look({}, nil, nil, part("tac_light_harbor", "light"), "light")) == 60)
	end,
}
