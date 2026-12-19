--!strict
-- Hideout client entry point. Phase 0: fetches the profile to prove the
-- round trip works. The stash UI arrives in Phase 1.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Grid = require(ReplicatedStorage.Shared.Grid)
local Net = require(ReplicatedStorage.Shared.Net)

local view = Net.request("GetProfile")
if view == nil then
	warn("[Greyline] profile not available")
	return
end

print(`[Greyline] Marks: {view.marks}  Level: {view.level}  Stash items: {Grid.count(view.stash)}`)
