--!strict
-- Enemies in the map's real buildings: they get into every room, and nobody
-- hangs on a staircase, in a doorway or behind a table.
local arena = require("./arena")
local buildings = require("./buildings")
local field = require("./field")
local harness = require("./harness")
local instances = require("./instances")
local Walk = require("./walk")
local Ground = harness.shared("Map/Ground")
local Map = harness.shared("Map")
local Waves = harness.shared("Ai/Waves")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local PLAYER, ENEMY = 0.9, 1.6 -- half widths; enemies' is the pathfinder's
local SECONDS = 25
local HANGING = 6 -- seconds in one place while wanting to be elsewhere

local areas: { any } = table.clone(Map.areas)
table.move(Map.planned, 1, #Map.planned, #areas + 1, areas)

-- Squares, with their height, that players reach and enemies don't. Ledges
-- narrower than 3 studs and nooks behind furniture don't count.
local function missed(players: any, seen: { boolean }, enemies: any, reached: { boolean }): { string }
	local lost: { [number]: boolean } = {}
	for id, there in seen do
		if there then
			local i = players.square[id]
			local x, z = (i - 1) % players.w + players.x0, (i - 1) // players.w + players.z0
			if not Walk.near(enemies, reached, x, players.high[id], z, 6, 2, 2) then
				lost[id] = true
			end
		end
	end
	local found = {}
	for id in lost do
		local i, y = players.square[id], players.high[id]
		local wide = 0
		for dx = -1, 1 do
			for dz = -1, 1 do
				local n = i + dz * players.w + dx
				for other = players.first[n] or 1, (players.first[n + 1] or 1) - 1 do
					if lost[other] and math.abs(players.high[other] - y) < 1 then
						wide += 1
						break
					end
				end
			end
		end
		if wide == 9 then
			local x, z = (i - 1) % players.w + players.x0, (i - 1) // players.w + players.z0
			table.insert(found, `{x}, {math.floor(y)}, {z}`)
		end
	end
	return found
end

-- One player who turns up all over the area and makes noise, so that enemies
-- patrol, search and hunt on every floor.
local function chase(zone: string, seed: number)
	local area = nil
	for _, one in areas do
		area = if one.zone == zone then one else area
	end
	local world = buildings.new(assert(area, zone), seed)
	local random = arena.random(seed)
	world.boot({ Range = { build = function() end, hit = function() end } })
	local spots = {}
	for _, mark in world.sketch.marks do
		if mark.tag == "LootPoint" then
			table.insert(spots, mark.at)
		end
	end
	local x, z = world.bounds.x0 + 3, world.bounds.z0 + 3
	local start = Vector3.new(x, world.ground(x, z) + 3, z)
	local health, characters, ai = world.load("Health"), world.load("Characters"), world.load("Ai")
	local player, lives = world.join(1, start), 1
	local still: { [any]: { at: any, since: number } } = {}
	local ends, spotAt, walked = world.now + SECONDS, world.now + 6, 0
	while world.now < ends do
		world.pass(0.25)
		if player.Character == nil or not health.alive(player.Character) then
			lives += 1
			player = world.join(lives, start)
			world.pass(0.5)
		end
		if world.now > spotAt then
			spotAt = world.now + 8
			local spot = spots[1 + math.floor(random() * #spots)]
			for k = 0, 23 do
				local turn, away = k * math.pi / 4, 1 + k // 8 * 2
				local px, pz = spot[1] + math.cos(turn) * away, spot[3] + math.sin(turn) * away
				local high = world.free(px, pz, spot[2] - 1.5)
				if high and math.abs(high - spot[2]) < 5 then
					local at = Vector3.new(px, high + 3, pz)
					instances.move(player.Character, CFrame.new(at))
					characters.moved(player, at)
					ai.hear(at, 150, player.Character)
					break
				end
			end
		end
		for _, model in field.characters(world) do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			if model:GetAttribute("Enemy") == nil or humanoid.Health <= 0 then
				continue
			end
			local at, before = model.PrimaryPart.Position, still[model]
			local far = humanoid.goal and ((humanoid.goal - at) * Vector3.new(1, 0, 1)).Magnitude > 2.5
			if before == nil or not far or (at - before.at).Magnitude > 2 then
				still[model] = { at = at, since = world.now }
				walked += if before and far then 1 else 0
			elseif world.now - before.since > HANGING then
				error(`{model:GetAttribute("Doing")} hangs at {at} on the way to {humanoid.goal}`)
			end
		end
	end
	assert(walked > 20, `only {walked} steps`)
end

-- A single player would meet one or two, too few to try every room, so the areas'
-- own numbers are put aside for as long as it runs.
local function hunt(zone: string, seed: number)
	local numbers = Waves.areas
	Waves.areas = {}
	local ok, problem = pcall(chase, zone, seed)
	Waves.areas = numbers
	assert(ok, problem)
end

return {
	["enemies get into every room players can, and never need a key or a ladder on patrol"] = function()
		local problems = {}
		for _, area in areas do
			local b = area.bounds
			local bounds = {
				x0 = math.floor(b.x0),
				z0 = math.floor(b.z0),
				x1 = math.ceil(b.x1),
				z1 = math.ceil(b.z1),
			}
			local sketch = area.build()
			local blocks, floor = Walk.blocks(sketch), Walk.ground(bounds)
			local from, shut = {}, {}
			for x = bounds.x0 + 2, bounds.x1 - 2, 6 do
				for _, z in { bounds.z0 + 1, bounds.z1 - 1 } do
					table.insert(from, { x, Ground.height(x, z), z })
				end
			end
			for _, mark in sketch.marks do
				if mark.attributes.Key and (mark.tag == "DoorPoint" or mark.tag == "LockedDoor") then
					-- A real door's mark is at its hinge.
					local out, turn = if mark.tag == "DoorPoint" then 2 else 0, math.rad(mark.turn)
					local along, across = math.abs(math.cos(turn)), math.abs(math.sin(turn))
					table.insert(shut, {
						mark.at[1] + math.cos(turn) * out,
						mark.at[2],
						mark.at[3] - math.sin(turn) * out,
						1.5 + along * 2,
						1.5 + across * 2,
					})
				end
			end
			local players = Walk.grid(bounds, sketch, blocks, floor, PLAYER)
			local enemies = Walk.grid(bounds, sketch, blocks, floor, ENEMY)
			players.climbs, enemies.climbs = {}, {}
			local reached = Walk.reach(enemies, from, false, shut)
			local back = Walk.reach(enemies, from, true, shut)
			local rooms = missed(players, Walk.reach(players, from, false, shut), enemies, reached)
			if #rooms > 0 then
				table.insert(
					problems,
					`{area.zone}: {#rooms} squares enemies can't get to, one at {rooms[1]}`
				)
			end
			for _, mark in sketch.marks do
				if mark.tag == "EnemyPatrol" or mark.tag == "EnemySpawn" then
					local x, y, z = mark.at[1], mark.at[2], mark.at[3]
					if
						not Walk.near(enemies, reached, x, y, z, 1, 1, 1)
						or not Walk.near(enemies, back, x, y, z, 1, 1, 1)
					then
						table.insert(problems, `{area.zone}: {mark.tag} at {x}, {y}, {z}`)
					end
				end
			end
		end
		assert(#problems == 0, table.concat(problems, "\n      "))
	end,
	["everything lying about can be taken by someone who stands next to it"] = function()
		local problems = {}
		for _, area in areas do
			local world = buildings.new(area, 1)
			world.load("Walls")
			local sight = world.load("Sight")
			for _, mark in world.sketch.marks do
				local at = Vector3.new(mark.at[1], mark.at[2], mark.at[3])
				local taken = mark.tag ~= "LootPoint"
				for k = 0, 47 do
					if taken then
						break
					end
					local turn, away = k * math.pi / 8, 2 + k // 16 * 1.5
					local x, z = at.X + math.cos(turn) * away, at.Z + math.sin(turn) * away
					for _, below in { 0, 2, 4 } do
						local high = world.free(x, z, at.Y - below)
						local body = high and Vector3.new(x, high + 3, z)
						if body and (at - body).Magnitude <= 7 and sight.reaches(body, at) then
							taken = true
							break
						end
					end
				end
				if not taken then
					table.insert(problems, `{area.zone}: {at}`)
				end
			end
		end
		assert(#problems == 0, table.concat(problems, "\n      "))
	end,
	["nobody hangs in the flats"] = function()
		hunt("Apartment blocks", 2)
	end,
	["nobody hangs in the station and its yard"] = function()
		hunt("Gas station", 3)
	end,
	["nobody hangs at the checkpoint"] = function()
		hunt("South checkpoint", 2)
	end,
}
