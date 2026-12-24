--!nocheck
-- Only in places made by tools/studio/play.py: says how the server is doing and
-- ends the test.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local StudioTestService = game:GetService("StudioTestService")

local began = os.clock()
local slowest, frames = 0, 0
RunService.Heartbeat:Connect(function(took)
	slowest = math.max(slowest, took)
	frames += 1
end)

local function report()
	local parts = 0
	for _, thing in workspace:GetDescendants() do
		parts += if thing:IsA("BasePart") then 1 else 0
	end
	print(
		`GLWATCH server {math.floor(os.clock() - began)} s: {parts} parts, {math.floor(
			Stats:GetTotalMemoryUsageMb()
		)} MB, `
			.. `{frames} beats, the slowest {math.floor(slowest * 1000)} ms, {#workspace:GetChildren()} things in Workspace`
	)
	slowest, frames = 0, 0
	for _, player in Players:GetPlayers() do
		local body = player.Character
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		print(
			`GLWATCH {player.Name}: {if body then `at {body:GetPivot().Position}` else "no body"}, health {humanoid and humanoid.Health}`
		)
	end
end

print("GLWATCH server is on")
local seconds = workspace:GetAttribute("WatchSeconds")
while os.clock() - began < seconds do
	task.wait(15)
	report()
end
StudioTestService:EndTest("finished")
