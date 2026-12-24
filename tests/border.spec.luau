--!strict
-- The mines and the sniper behind the edge of the map.
local roblox = require("@lune/roblox")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Edge = harness.shared("Raid/Edge")
local Map = harness.shared("Map")
local Plan = harness.shared("Map/Plan")
local CFrame, Vector3 = harness.CFrame, harness.Vector3

local HALF = Plan.HALF

local function raid(): (any, any)
	local world = Server.new()
	local spawn = instances.new("Part", "PlayerSpawn", world.workspace)
	spawn.CFrame, spawn.Position = CFrame.new(0, 3, 0), Vector3.new(0, 3, 0)
	spawn:AddTag("PlayerSpawn")
	world.workspace:SetAttribute("TestRange", true)
	world.boot({ Range = { build = function() end, hit = function() end } })
	world.load("Border").start()
	local player = world.join(1)
	world.pass(0.5)
	-- Flat ground, and bodies that stop bullets.
	world.wall = function(from: any, move: any): any
		if move.X == 0 and move.Z == 0 and move.Y < 0 then
			return { Position = Vector3.new(from.X, 0, from.Z), Distance = from.Y, Normal = Vector3.yAxis }
		end
		for _, part in if player.Character then player.Character:GetChildren() else {} do
			if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and part.Position then
				local along = math.clamp((part.Position - from):Dot(move) / move:Dot(move), 0, 1)
				local point = from + move * along
				if (part.Position - point).Magnitude < 1 then
					return {
						Instance = part,
						Position = point,
						Distance = (point - from).Magnitude,
						Normal = -move.Unit,
						Material = roblox.Enum.Material.Plastic,
					}
				end
			end
		end
		return nil
	end
	return world, player
end

local function stand(world: any, player: any, x: number, z: number)
	local at = Vector3.new(x, 3, z)
	player.Character:PivotTo(CFrame.new(at))
	world.load("Characters").moved(player, at)
end

local function alive(world: any, player: any): boolean
	return world.load("Health").alive(player.Character)
end

return {
	["nothing on the map itself is dangerous"] = function()
		assert(Edge.at(0, 0) == nil and Edge.at(HALF, -HALF) == nil)
		assert(Edge.at(0, -HALF - 5) == Plan.border.north and Edge.at(HALF + 5, 0) == Plan.border.east)
		local edges = Map.edges()
		for _, mark in edges.marks do
			assert(math.abs(mark.at[1]) + mark.size[1] / 2 <= HALF, "a way out in the danger strip")
			assert(math.abs(mark.at[3]) + mark.size[3] / 2 <= HALF, "a way out in the danger strip")
		end
	end,
	["nobody gets through the minefield by luck, and each raid is different"] = function()
		local through, same, all = 0, 0, 0
		for start = 0, 300 do
			local hit = false
			for z = -HALF, -Plan.OUTER, -1 do
				local id = Edge.mine(start, z, 5)
				hit = hit or id ~= nil
				if id then
					all += 1
					same += if Edge.mine(start, z, 6) == id then 1 else 0
				end
				assert(id == nil or z < -HALF - Edge.CALM + Edge.STEP)
			end
			through += if hit then 0 else 1
		end
		assert(through < 15, through)
		assert(same < all * 0.5)
	end,
	["stepping on a mine"] = function()
		local world, player = raid()
		local x = 0
		world.pass(1)
		assert(alive(world, player) and world.last(player, "MineClick") == nil)
		for i = 0, 40 do
			if world.last(player, "MineClick") or not alive(world, player) then
				break
			end
			x += 1.5
			stand(world, player, x, -HALF - 40)
			world.pass(0.2)
		end
		assert(world.last(player, "ProgressNews"), "no warning")
		assert(world.last(player, "MineClick"))
		world.pass(1)
		assert(world.last(player, "GrenadeBang")[1] == 0 and not alive(world, player))
	end,
	["the sniper warns once, then hits"] = function()
		local world, player = raid()
		local body = player.Character
		stand(world, player, HALF + 30, 0)
		world.pass(3)
		assert(world.last(player, "GunFire") and alive(world, player), "the first one should miss")
		local shots = #world.sent
		world.pass(40)
		-- The test range has given them a new body by now.
		assert(not world.load("Health").alive(body), "still alive")
		assert(#world.sent > shots)
		-- Back on the map nobody shoots.
		local other = world.join(2)
		world.pass(20)
		assert(alive(world, other))
	end,
}
