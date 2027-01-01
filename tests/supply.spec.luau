--!strict
-- The supply crate: when it comes, where it can land, and that there is
-- something in it for whoever gets there first.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Ground = harness.shared("Map/Ground")
local Rules = harness.shared("Raid/Supply")
local Raid = harness.shared("Raid/Rules")
local Train = harness.shared("Raid/Train")
local Vector3 = harness.Vector3

local function dice(seed: number): () -> number
	return function()
		seed = (seed * 48271 + 11) % 2147483647
		return seed / 2147483647
	end
end

return {
	["it comes in the middle of the raid, sometimes twice"] = function()
		local two = 0
		for seed = 1, 300 do
			local times = Rules.times(dice(seed * 7919))
			two += #times - 1
			for _, at in times do
				assert(at + Rules.FALL >= 300 and at + Rules.FALL < Raid.LENGTH - 8 * 60, `after {at} s`)
			end
		end
		assert(two > 60 and two < 160, `{two} of 300 raids had two`)
	end,
	["it never comes together with the army train"] = function()
		for seed = 1, 300 do
			local random = dice(seed * 7919)
			local plan = Train.plan(0, random)
			if plan then
				local times = Rules.times(random, plan.stands, plan.leaves)
				assert(times[1] + Rules.FALL <= plan.stands - 120, times[1])
				local again = times[2]
				if again then
					assert(again > plan.leaves + 60 and again + Rules.FALL < Raid.LENGTH - 8 * 60, again)
				end
			end
		end
	end,
	["it lands on open, level ground only"] = function()
		local found = 0
		for seed = 1, 40 do
			-- A roof over the western half.
			local function top(x: number, z: number): (number, boolean)
				local y = Ground.height(x, z)
				return y, x > 0 and y > Ground.WATER + 2
			end
			local land = Rules.spot(dice(seed * 7919), top)
			if land then
				found += 1
				assert(land.X - Rules.SIZE.X / 2 > 0 and math.abs(land.Z) <= Rules.AWAY)
				assert(math.abs(land.Y - Ground.height(land.X, land.Z)) < 1.6)
			end
		end
		assert(found >= 36, `only {found} of 40`)
		assert(Rules.spot(dice(1), function()
			return 0, false
		end) == nil)
	end,
	["it falls steadily and ends flat on the ground"] = function()
		local land = Vector3.new(40, 7, -90)
		local before = math.huge
		for second = 0, Rules.FALL do
			local at = Rules.at(land, 1, second)
			assert(at.Position.Y <= before and at.Position.X == land.X)
			before = at.Position.Y
		end
		local at = Rules.at(land, 1, Rules.FALL + 100)
		harness.near(at.Position.Y, 7, 1e-6)
		harness.near(at.UpVector.Y, 1, 1e-9)
	end,
	["the line on the screen says where to look"] = function()
		local sides = { { x = 0, z = 0, name = "Town centre" }, { x = 600, z = 0, name = "Rail yard" } }
		assert(Rules.words(Vector3.new(20, 0, 30), sides) == "Supply crate landing at the town centre")
		assert(string.find(Rules.words(Vector3.new(580, 0, 400), sides), "south of the rail yard"))
		assert(string.find(Rules.words(Vector3.new(-300, 0, 20), sides), "west of the town centre"))
	end,
	["everybody is told which way it is from them"] = function()
		local land = Vector3.new(100, 0, 100)
		local function from(x: number, z: number): string
			return Rules.from("Supply crate landing", land, Vector3.new(x, 40, z))
		end
		for way, at in
			{
				north = { 110, 500 },
				south = { 90, -300 },
				east = { -300, 120 },
				west = { 500, 80 },
				["north-east"] = { -200, 400 },
				["south-west"] = { 400, -200 },
			}
		do
			assert(from(at[1], at[2]) == `Supply crate landing, {way} of you`, way)
		end
		assert(from(130, 60) == "Supply crate landing, close to you")
		assert(Rules.from("Supply crate landing", land, nil) == "Supply crate landing")
	end,
	["on the server it lands, can be searched and shows that it was opened"] = function()
		local world = Server.new()
		world.wall = function(from: any, move: any)
			local down = math.abs(move.X) + math.abs(move.Z) < 0.01 and move.Y < 0
			local y = Ground.height(from.X, from.Z)
			return if down and from.Y > y
				then { Instance = {}, Position = Vector3.new(from.X, y, from.Z) }
				else nil
		end
		world.boot({ Range = { build = function() end, hit = function() end } })
		local player = world.join(1, Vector3.new(0, 3, 0))
		world.pass(1)
		local land = world.load("Supply").drop()
		assert(land)
		assert(string.find(world.last(player, "ProgressNews")[1], "^Supply crate landing.* you$"))
		local box = world.tagged("SupplyCrate")[1]
		assert(box and not box.CanCollide and #world.tagged("Loot") == 0)
		player.Character.PivotTo = instances.move
		player.Character:PivotTo(harness.CFrame.new(land + Vector3.new(0.5, 3, 0)))
		world.load("Characters").moved(player, land + Vector3.new(0.5, 3, 0))
		world.pass(Rules.FALL + 0.5)
		local away = player.Character:FindFirstChild("HumanoidRootPart").Position - land
		assert(math.abs(away.X) > Rules.SIZE.X / 2 + 1, `still in the crate, {away}`)
		assert(box.CanCollide)
		local mark = world.tagged("Loot")[1]
		assert(mark and mark:GetAttribute("Item") == "@crate")
		world.wall = nil
		player.Character:FindFirstChild("HumanoidRootPart").Position = land + Vector3.new(5, 3, 0)
		world.ask(player, "InventoryAsk", "look", mark:GetAttribute("Root"))
		assert(box:GetAttribute("Open") == true)
		assert(world.last(player, "GrenadeBang")[2] == "grenade_smoke_red")
	end,
	["a crate of the last raid doesn't fall in the next one"] = function()
		local world = Server.new()
		world.boot({ Range = { build = function() end, hit = function() end } })
		local flow, supply = world.load("RaidFlow"), world.load("Supply")
		local begin: any, drops = nil, 0
		flow.onStart = function(listener)
			begin = listener
		end
		supply.drop = function()
			drops += 1
		end
		supply.start()
		for _ = 1, 20 do
			begin()
		end
		world.frame = 1
		world.pass(Raid.LENGTH)
		assert(drops >= 1 and drops <= 2, `{drops} crates in one raid`)
	end,
}
