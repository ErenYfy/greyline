--!strict
-- New bodies the way Roblox makes them now, and Roblox not making any.
local harness = require("./harness")
local instances = require("./instances")
local Server = require("./server")
local Vector3 = harness.Vector3

local HERE = Vector3.new(0, 3, 0)

local function raid(): any
	local world = Server.new()
	world.boot({ Range = { build = function() end, hit = function() end } })
	return world
end

local function kinds(character: any): { [string]: number }
	local count = {}
	for _, thing in character:GetDescendants() do
		count[thing.ClassName] = (count[thing.ClassName] or 0) + 1
	end
	return count
end

return {
	["a new body gets joints that can be bent, in the same places"] = function()
		local world = Server.new()
		local like, body = instances.character(nil, HERE), instances.fresh(nil, HERE)
		local wanted = kinds(like).Motor6D
		assert(kinds(body).Motor6D == nil and kinds(body).AnimationConstraint == wanted)
		world.load("Rig").prepare(body)
		local count = kinds(body)
		assert(count.Motor6D == wanted, "a joint is missing")
		assert(
			count.AnimationConstraint == nil and count.BallSocketConstraint == nil,
			"two joints in one place"
		)
		for _, old in like:GetDescendants() do
			if old:IsA("Motor6D") then
				local new = body:FindFirstChild(old.Part1.Name):FindFirstChild(old.Name)
				assert(new.C0 == old.C0 and new.C1 == old.C1, old.Name)
				assert(new.Part0.Name == old.Part0.Name and new.Part1.Name == old.Part1.Name, old.Name)
			end
		end
	end,
	["a body with the old joints stays as it is"] = function()
		local world = Server.new()
		local body = instances.character(nil, HERE)
		local neck = body:FindFirstChild("Head"):FindFirstChild("Neck")
		world.load("Rig").prepare(body)
		assert(body:FindFirstChild("Head"):FindFirstChild("Neck") == neck)
		assert(kinds(body).Motor6D == kinds(instances.character(nil, HERE)).Motor6D)
	end,
	["a player waits and comes in later when Roblox makes no body"] = function()
		local world = raid()
		world.noBodies = true
		local player = world.join(1, HERE)
		world.pass(5)
		local inventory = world.load("InventoryServer")
		assert(player.Character == nil and inventory.person(player) == nil)
		world.noBodies = false
		world.pass(5)
		assert(player.Character and inventory.person(player), "never got in")
	end,
	["the mannequin in the lobby comes later when Roblox makes no body"] = function()
		local world = Server.new()
		world.boot({}, "hideout")
		world.noBodies = true
		world.join(1, HERE)
		world.pass(2)
		assert(world.lastBody == nil)
		world.noBodies = false
		world.pass(5)
		local model = world.lastBody
		assert(model and model.Parent.Name == "Mannequins", "nobody there")
		assert(model.Name == "1" and model:GetAttribute("Worn"), "not dressed")
		assert(kinds(model).Motor6D == kinds(instances.character(nil, HERE)).Motor6D)
		for _, thing in model:GetDescendants() do
			assert(not thing:IsA("BasePart") or thing.Anchored, thing.Name)
		end
	end,
}
