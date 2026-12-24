--!strict
-- Starts the raid server's systems, in the order they depend on each other.
local PhysicsService = game:GetService("PhysicsService")
local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common

local Ai = require(Common.Ai)
local Carry = require(Common.Carry)
local Characters = require(Common.Characters)
local Grenades = require(Common.Grenades)
local GunServer = require(Common.GunServer)
local Health = require(Common.Health)
local InventoryServer = require(Common.InventoryServer)
local Loot = require(Common.Loot)
local Melee = require(Common.Melee)
local Saves = require(Common.Saves)
local Range = require("@self/Range")

-- Brass and other loose bits touch the ground but never a player.
PhysicsService:RegisterCollisionGroup("Debris")
PhysicsService:RegisterCollisionGroup("Players")
PhysicsService:CollisionGroupSetCollidable("Debris", "Players", false)
PhysicsService:CollisionGroupSetCollidable("Debris", "Debris", false)

Range.build()
GunServer.onHit(function(hit)
	Range.hit(hit.result)
end)
GunServer.start()
Health.start()
Grenades.start()
Melee.start()
Carry.start()
Characters.onSpawn(function(player, character)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end
	task.spawn(Carry.add, character)
	-- The body can be there before the saved gear is.
	while player.Parent and Saves.data(player) == nil do
		task.wait(0.1)
	end
	local person = Saves.enter(player)
	if person == nil or player.Character ~= character then
		return
	end
	InventoryServer.wear(player, person)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if humanoid and root then
		humanoid.Died:Once(function()
			local at = root.Position
			InventoryServer.die(player, function()
				if root.Parent then
					at = root.Position
				end
				return at
			end)
		end)
	end
end)
Loot.start()
InventoryServer.start()
Saves.onLeaving(Health.leave) -- after the inventory, which puts their gear on the body
Saves.start()
Ai.start()
Characters.start()
