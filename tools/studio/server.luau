--!nocheck
-- Only in places made by tools/studio/play.py: says how the server is doing and
-- ends the test.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local StudioTestService = game:GetService("StudioTestService")

local Common = game:GetService("ServerScriptService").Common
local Characters = if workspace:GetAttribute("WatchRaid") then require(Common.Characters) else nil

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

-- Puts everybody where something happens: at enemies, at loot, and in the end at
-- a way out.
local function send(tag)
	local places = CollectionService:GetTagged(tag)
	for _, player in Players:GetPlayers() do
		local body = player.Character
		local place = #places > 0 and places[math.random(#places)]
		if body and place and place:IsA("BasePart") then
			local aside = Vector3.new(if tag == "EnemySpawn" then 15 else 2, 4, 0)
			local at = place.Position + aside
			pcall(function()
				player:RequestStreamAroundAsync(at, 5)
			end)
			body:PivotTo(CFrame.new(at))
			-- Without this the anti-cheat puts them back, as it should.
			Characters.moved(player, at)
			print(`GLWATCH {player.Name} goes to {tag} {place.Name} at {place.Position}`)
		end
	end
end

local round = 0
while os.clock() - began < seconds do
	task.wait(15)
	report()
	round += 1
	local late = os.clock() - began > seconds * 0.8
	if Characters and (late or round % 2 == 0) then
		send(if late then "Extract" elseif round % 4 == 0 then "Loot" else "EnemySpawn")
	end
end
StudioTestService:EndTest("finished")
