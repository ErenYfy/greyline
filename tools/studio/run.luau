--!nocheck
-- A temporary local plugin: presses Play in a place that tools/studio/play.py
-- made, and in no other. play.py puts it into the plugins folder and removes it.
local RunService = game:GetService("RunService")

local players = workspace:GetAttribute("WatchPlayers")
if players == nil or not RunService:IsEdit() then
	return
end

task.wait(4)
print(`GLWATCH play with {players}`)
local ok, answer = pcall(function()
	local StudioTestService = game:GetService("StudioTestService")
	return if players > 1
		then StudioTestService:ExecuteMultiplayerTestAsync(players, {})
		else StudioTestService:ExecutePlayModeAsync({})
end)
print(`GLWATCH over: {ok}, {answer}`)
