--!strict
-- Starts the raid server's systems, in the order they depend on each other.
local PhysicsService = game:GetService("PhysicsService")
local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common

local Characters = require(Common.Characters)
local GunServer = require(Common.GunServer)
local Range = require("@self/Range")

local START_GUN = "ar556_sentry"
local START_MAGS = 6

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
Characters.onSpawn(function(player, character)
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end
	GunServer.give(player, START_GUN, START_MAGS)
end)
Characters.start()
