--!strict
-- Starts the raid server's systems, in the order they depend on each other.
local PhysicsService = game:GetService("PhysicsService")
local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common

local Ai = require(Common.Ai)
local Border = require(Common.Border)
local Carry = require(Common.Carry)
local Characters = require(Common.Characters)
local Doors = require(Common.Doors)
local Fitness = require(Common.Fitness)
local Grenades = require(Common.Grenades)
local GunServer = require(Common.GunServer)
local Habits = require(Common.Habits)
local Hands = require(Common.Hands)
local Health = require(Common.Health)
local InventoryServer = require(Common.InventoryServer)
local Loot = require(Common.Loot)
local Map = require(Common.Map)
local Melee = require(Common.Melee)
local Post = require(Common.Post)
local Progress = require(Common.Progress)
local RaidFlow = require(Common.RaidFlow)
local RaidInsurance = require(Common.RaidInsurance)
local RaidProgress = require(Common.RaidProgress)
local Saves = require(Common.Saves)
local Wear = require(Common.Wear)
local Weather = require(Common.Weather)
local Range = require("@self/Range")

-- Brass and other loose bits touch the ground but never a player.
PhysicsService:RegisterCollisionGroup("Debris")
PhysicsService:RegisterCollisionGroup("Players")
PhysicsService:CollisionGroupSetCollidable("Debris", "Players", false)
PhysicsService:CollisionGroupSetCollidable("Debris", "Debris", false)

Weather.start()
-- The map comes first: other systems read its tagged parts when they start.
-- Set the attribute TestRange on Workspace to get the shooting range instead.
if workspace:GetAttribute("TestRange") then
	Range.build()
else
	Map.start()
	Border.start()
end
GunServer.onHit(function(hit)
	Range.hit(hit.result)
end)
GunServer.start()
Health.start()
Hands.start()
Grenades.start()
Melee.start()
Carry.start()
Characters.onSpawn(function(_, character)
	Carry.add(character)
end)
Loot.start()
InventoryServer.start()
Doors.start()
Wear.start()
Saves.onLeaving(Health.leave) -- after the inventory, which puts their gear on the body
Saves.start()
Progress.start()
Habits.start()
RaidProgress.start()
Post.start()
RaidInsurance.start()
Fitness.start()
Ai.start()
Characters.start()
RaidFlow.start()
