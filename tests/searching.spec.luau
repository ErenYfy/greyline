--!strict
-- Looking for somebody at night: where the light goes, and who gets found.
local arena = require("./arena")
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Beam = harness.shared("Ai/Beam")
local Quiet = harness.shared("Ai/Quiet")
local Sweep = harness.shared("Ai/Sweep")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local EYE, CHEST = Vector3.new(0, 4.6, 0), Vector3.new(0, 3.2, 0)
local AHEAD = Vector3.new(0, 0, -1)

local function box(x: number, z: number, w: number, d: number, height: number?): any
	return { x0 = x - w / 2, x1 = x + w / 2, z0 = z - d / 2, z1 = z + d / 2, height = height or 12 }
end

local YARD = {
	box(0, -40, 16, 3),
	box(18, -28, 3, 14),
	box(-20, -34, 10, 8),
	box(-10, -62, 4, 12),
	box(14, -58, 14, 3),
	box(30, -46, 6, 6),
	box(-34, -52, 3, 14),
}
local LAST = Vector3.new(0, 0, -36) -- where they were seen last

-- Somewhere they could have got to in a few seconds, out of sight from there.
local function hiding(a: any): any
	while true do
		local angle, far = a.random() * 2 * math.pi, 12 + 48 * a.random()
		local at = LAST + Vector3.new(math.cos(angle) * far, 0, math.sin(angle) * far)
		if at.Z < -12 and a:free(at.X, at.Z) and not a:clear(LAST + EYE, at + CHEST) then
			return at
		end
	end
end

-- How often somebody who hides and keeps still is found within 45 seconds.
local function found(times: number, dark: boolean, lamp: boolean): (number, number)
	local count, quick = 0, 0
	for seed = 1, times do
		local a = arena.new(YARD, seed, 300)
		a.dark, a.reach = dark, 110
		local one = a:add({ side = "a", at = Vector3.new(0, 0, 0), lamp = lamp, kind = "drifter" })
		local two = a:add({
			side = "a",
			at = Vector3.new(7, 0, 2),
			lamp = lamp,
			kind = "drifter",
			squad = one.mind.squad,
		})
		local hidden = a:add({ side = "b", at = hiding(a), crouched = true, walk = function() end })
		hidden.mind = nil
		for _, seeker in { one, two } do
			Quiet.startSearch(
				seeker.mind,
				arena.world(a, seeker),
				Vector3.new(0, 0, -36),
				Vector3.new(0, 0, -10)
			)
		end
		for _ = 1, 45 * 20 do
			a:step()
			if one.noticed or two.noticed then
				count += 1
				quick += a.now
				break
			end
		end
	end
	return count / times, quick / math.max(1, count)
end

return {
	["a light shows who stands in it, not who stands beside it or behind"] = function()
		local straight = Beam.lights(Vector3.new(0, 0, -20), AHEAD, Beam.GUN)
		local aside = Beam.lights(Vector3.new(9, 0, -20), AHEAD, Beam.GUN)
		assert(straight > 0.8 and aside > 0.4 and aside < straight)
		assert(Beam.lights(Vector3.new(20, 0, -20), AHEAD, Beam.GUN) == 0)
		assert(Beam.lights(Vector3.new(0, 0, 20), AHEAD, Beam.GUN) == 0)
		assert(Beam.lights(Vector3.new(0, 0, -61), AHEAD, Beam.GUN) == 0)
	end,
	["the light goes round, from one place to the next, and stays a moment on each"] = function()
		local a = arena.new(YARD, 4, 300)
		local p = a:add({ side = "a", at = Vector3.new(0, 0, -28) })
		local w = arena.world(a, p)
		w.now = 0
		local sweep, look, changes, turned = nil, AHEAD, 0, 0
		local seen: { [number]: boolean } = {}
		for _ = 1, 150 do
			w.now += 0.2
			local before = sweep and sweep.at
			sweep = Sweep.step(sweep, w, p.position, look, nil)
			if sweep.at ~= before then
				changes += 1
				local way = ((sweep.at - p.position) * Vector3.new(1, 0, 1)).Unit
				turned += math.deg(math.acos(math.clamp(way:Dot(look), -1, 1)))
				look = way
				seen[math.floor(math.atan2(way.X, way.Z) / (math.pi / 3))] = true
			end
		end
		local sides = 0
		for _ in seen do
			sides += 1
		end
		assert(changes > 10 and changes < 40, `{changes} places in half a minute`)
		assert(turned / changes < 85, `jumps about: {turned / changes} degrees a time`)
		assert(sides >= 4, `only looks to {sides} sides of six`)
	end,
	["on the way it looks left and right of where it goes, not behind"] = function()
		local a = arena.new(YARD, 9, 300)
		local p = a:add({ side = "a", at = Vector3.zero })
		local w = arena.world(a, p)
		local sweep, look = nil, AHEAD
		for _ = 1, 100 do
			w.now += 0.3
			sweep = Sweep.step(sweep, w, p.position, look, AHEAD)
			look = ((sweep.at - p.position) * Vector3.new(1, 0, 1)).Unit
			assert(look:Dot(AHEAD) > 0.2, "walks one way and looks the other")
		end
	end,
	["at night a light finds more than eyes alone, and hiding still works"] = function()
		local day, first = found(60, false, false)
		local blind, second = found(60, true, false)
		local lit, seconds = found(60, true, true)
		print(
			`found: by day {day} after {first}, at night without a light {blind} after {second}, with one {lit} after {seconds} s`
		)
		assert(lit > blind, "the light is no use")
		assert(lit > 0.35 and lit < 0.9, `{lit} are found`)
	end,
	["the spot of a player's light brings them, though nobody sees the player"] = function()
		-- He stands behind one wall and lights up another, which they can see.
		local function noticed(on: boolean): boolean
			local world = field.new({
				field.block("Hide", Vector3.new(180, 0, -30), Vector3.new(182, 20, 30)),
				field.block("Lit", Vector3.new(150, 0, 45), Vector3.new(200, 20, 47)),
			}, 5)
			world.workspace:SetAttribute("Mist", true)
			world.workspace:SetAttribute("SkyHour", 1)
			world.workspace:SetAttribute("SkyKind", "cloudy")
			field.marker(world, "EnemySpawn", Vector3.new(228, 0, 10), { Zone = "Yard", Danger = 0.5 })
			for _, at in { { 240, 10 }, { 220, 25 }, { 215, 0 }, { 230, -10 } } do
				field.marker(world, "EnemyPatrol", Vector3.new(at[1], 0, at[2]), { Zone = "Yard" })
			end
			world.boot({ Range = { build = function() end, hit = function() end } })
			local player = world.join(1, Vector3.new(-300, 3, 0))
			world.pass(10)
			local at = CFrame.lookAt(Vector3.new(170, 3, 0), Vector3.new(172, 3, 40))
			instances.move(player.Character, at)
			world.load("Characters").moved(player, at.Position)
			player.Character:SetAttribute("Lamps", if on then "light" else nil)
			for _ = 1, 30 do
				world.pass(0.5)
				for _, model in world.workspace:FindFirstChild("Enemies"):GetChildren() do
					local doing = model:GetAttribute("Doing")
					if doing == "check" or doing == "listen" or doing == "search" then
						return true
					end
				end
			end
			return false
		end
		assert(not noticed(false), "they come without any light")
		assert(noticed(true), "nobody minds the light on the wall")
	end,
}
