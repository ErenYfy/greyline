--!strict
-- Raid client entry point. Phase 0 placeholder: movement, weapons and HUD arrive in Phase 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)

local view = Net.request("GetProfile")
print(`[Greyline] Raid client connected, profile loaded: {view ~= nil}`)
