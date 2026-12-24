--!strict
-- Runs the real start-up script with the real map on pretend services: the
-- ground gets written, every part is made and the other systems find their tags.
local roblox = require("@lune/roblox")
local task = require("@lune/task")
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")

-- A workspace whose terrain counts what gets written to it.
local function start(attribute: string?): (any, any)
	local world = Server.new()
	local terrain = instances.new("Terrain")
	local written = { calls = 0, ground = 0, water = 0 }
	local AIR, WATER = roblox.Enum.Material.Air, roblox.Enum.Material.Water
	terrain.WriteVoxels = function(_, _, _, materials: any, fill: any)
		written.calls += 1
		assert(#materials == #fill)
		for _, slab in materials do
			for _, row in slab do
				for _, kind in row do
					if kind == WATER then
						written.water += 1
					elseif kind ~= AIR then
						written.ground += 1
					end
				end
			end
		end
	end
	world.workspace.Terrain = terrain
	world.workspace:SetAttribute("TestRange", nil)
	if attribute then
		world.workspace:SetAttribute(attribute, true)
	end
	-- Writing the ground takes a few frames, so the start-up runs on its own
	-- thread. Reading the files is real waiting, the frames are the pretend clock's.
	local done = false
	task.spawn(function()
		world.boot({ Range = { build = function() end, hit = function() end } })
		done = true
	end)
	while #world.tasks == 0 and not done do
		task.wait()
	end
	-- A slow computer needs more pauses for the same map.
	local passes = 0
	while not done and passes < 200 do
		world.pass(1)
		passes += 1
	end
	assert(done, "still starting")
	return world, written
end

local function tagged(world: any, tag: string): { any }
	local found = {}
	for _, thing in world.workspace:GetDescendants() do
		if thing:HasTag(tag) then
			table.insert(found, thing)
		end
	end
	return found
end

return {
	["the first look is the raid's place with one switch on"] = function()
		local fs = require("@lune/fs")
		local serde = require("@lune/serde")
		local raid = serde.decode("json", fs.readFile("raid.project.json"))
		local look = serde.decode("json", fs.readFile("look.project.json"))
		assert(look.tree.Workspace["$attributes"].FirstLook == true)
		look.tree.Workspace["$attributes"] = raid.tree.Workspace["$attributes"]
		local function same(a: any, b: any): boolean
			if type(a) ~= "table" or type(b) ~= "table" then
				return a == b
			end
			for key, value in a do
				if not same(value, b[key]) then
					return false
				end
			end
			for key in b do
				if a[key] == nil then
					return false
				end
			end
			return true
		end
		assert(same(raid.tree, look.tree), "copy the changes of raid.project.json into look.project.json")
	end,
	["the raid server builds the map and everyone finds their places in it"] = function()
		local world, written = start()
		assert(written.calls > 0 and written.ground > 0 and written.water > 0, "no ground")
		assert(#tagged(world, "PlayerSpawn") == 8)
		assert(#tagged(world, "Extract") == #harness.shared("Map/Plan").extracts)
		local quests = 0
		for _, area in harness.shared("Map").areas do
			for _, mark in area.build().marks do
				quests += if mark.tag == "QuestSpot" then 1 else 0
			end
		end
		assert(#tagged(world, "QuestSpot") == quests)
		assert(#tagged(world, "LootPoint") > 0 and #tagged(world, "EnemyPatrol") > 0)
		-- The models aren't uploaded yet, and it says so instead of failing.
		assert(world.warned and string.find(world.warned, "[Map]", 1, true), "no warning")
		world.join(1)
		world.pass(1)
		assert(world.players[1].Character, "the player never spawned")
	end,

	["the first look is the petrol station with a dressed soldier and no enemies"] = function()
		local world = start("FirstLook")
		assert(#tagged(world, "PlayerSpawn") == 1)
		assert(#tagged(world, "EnemySpawn") == 0 and #tagged(world, "LootPoint") == 0)
		assert(#tagged(world, "QuestSpot") == 2, "another area was built")
		world.join(1)
		world.pass(1)
		assert(world.players[1].Character, "the player never spawned")
		local soldier = world.workspace:FindFirstChild("Soldier")
		assert(soldier and soldier:GetAttribute("Holding") == "ar556_sentry", "no soldier with a gun")
		local worn = soldier:GetAttribute("Worn")
		for _, id in { "helmet_", "rig_", "vest_", "daypack", "uniform_" } do
			assert(string.find(worn, id, 1, true), `no {id} on the soldier: {worn}`)
		end
	end,
}
