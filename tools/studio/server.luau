--!nocheck
-- Only in places made by tools/studio/play.py: says how the server is doing and
-- ends the test.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local StudioTestService = game:GetService("StudioTestService")

local Common = game:GetService("ServerScriptService").Common
local raid = workspace:GetAttribute("WatchRaid")
local Characters = if raid then require(Common.Characters) else nil
local Health = if raid then require(Common.Health) else nil

local began = os.clock()
local slowest, frames = 0, 0
RunService.Heartbeat:Connect(function(took)
	slowest = math.max(slowest, took)
	frames += 1
end)

-- What the game itself says happened, counted for each report.
local counts = {}
local function count(what)
	counts[what] = (counts[what] or 0) + 1
end
local deaths = {}

if raid then
	local function who(model)
		local player = model and Players:GetPlayerFromCharacter(model)
		return player and player.Name or (model and "an enemy" or "nobody")
	end
	Health.onHurt(function(character, by, zone)
		if by == nil and character.PrimaryPart then
			print(
				`GLWATCH hurt by nobody (a fall or a mine): {who(character)}, {zone}, at {character.PrimaryPart.Position}`
			)
		end
		count(`{who(by)} hurt {who(character)}`)
	end)
	Health.onDeath(function(character, death)
		local player = Players:GetPlayerFromCharacter(character)
		if player then
			deaths[player] = true
		end
		print(`GLWATCH death: {who(character)} by {who(death.by)}, {death.cause} {death.weapon} {death.zone}`)
	end)
	require(Common.GunServer).onShot(function(by)
		count(`shots of {who(by)}`)
	end)
	require(Common.InventoryServer).onFound(function(player)
		count(`things {player.Name} found searching`)
	end)
	require(Common.RaidFlow).onOut(function(player, result)
		print(
			`GLWATCH out: {player.Name} {result.outcome} {result.exit} after {math.floor(result.time)} s, {result.enemies} enemies`
		)
	end)
	local function watch(player)
		player.CharacterAdded:Connect(function()
			print(`GLWATCH {player.Name} has a body`)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

-- Enemies that have somewhere to go and stay where they are.
local STILL, FAR_OFF = 10, 6 -- seconds, studs to the goal
local still = {}
local stood = 0
if raid then
	task.spawn(function()
		while task.wait(1) do
			for w in _G.WatchWalkers or {} do
				local at = w.root.Position
				local was = still[w]
				local done = w.root.Parent == nil or w.humanoid.Health <= 0
				if done or w.goal == nil or (w.goal - at).Magnitude < FAR_OFF then
					still[w] = nil
				elseif was == nil or (was.at - at).Magnitude > 2 or (was.goal - w.goal).Magnitude > 2.5 then
					still[w] = { at = at, goal = w.goal, since = os.clock(), told = false }
				elseif not was.told and os.clock() - was.since > STILL then
					was.told = true
					stood += 1
					local why = if w.stuck
						then (if #w.points == 0 then "no way there" else "gave up")
						elseif w.waiting then "waits for a path"
						else `on the way, try {w.tries}, point {w.index} of {#w.points}`
					print(`GLWATCH stands still: {w.root.Parent.Name} at {at}, wants {w.goal}, {why}`)
				end
			end
		end
	end)
end

local function living()
	local list = {}
	for _, soldier in CollectionService:GetTagged("Soldier") do
		local humanoid = soldier:FindFirstChildOfClass("Humanoid")
		if
			humanoid
			and humanoid.Health > 0
			and soldier.PrimaryPart
			and not Players:GetPlayerFromCharacter(soldier)
		then
			table.insert(list, soldier)
		end
	end
	return list
end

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
	if raid then
		local said = {}
		for what, times in counts do
			table.insert(said, `{what}: {times}`)
		end
		table.sort(said)
		table.clear(counts)
		print(`GLWATCH {#living()} enemies live. {table.concat(said, ", ")}`)
		local going, now = 0, 0
		for w in _G.WatchWalkers or {} do
			going += if w.goal and w.humanoid.Health > 0 then 1 else 0
			now += if still[w] and still[w].told then 1 else 0
		end
		print(
			`GLWATCH ways: {going} enemies have a goal, {now} of them stand still, {stood} did so far, {(
				_G.WatchPaths or {}
			).falls} paths over an edge refused`
		)
	end
	for _, player in Players:GetPlayers() do
		local body = player.Character
		local state = if raid and body then Health.condition(body) else nil
		local gun = if raid then require(Common.GunServer).held(player) else nil
		local where = if body then `at {body:GetPivot().Position}` else "no body"
		local how = if state
			then `health {math.floor(state.health * 100)}%, bleeding {state.bleeding}, holds {gun and gun.id}`
			else ""
		print(`GLWATCH {player.Name}: {where}, {how}`)
	end
end

print("GLWATCH server is on")
local seconds = workspace:GetAttribute("WatchSeconds")

-- These ways out ask for nothing and are open in every raid.
local FREE = { rail_tunnel = true, logging_road = true }

local function spot(kind)
	local list = {}
	if kind == "duel" then
		local first = Players:GetPlayers()[1]
		return first and first.Character and first.Character.PrimaryPart
	elseif kind == "fight" then
		for _, soldier in living() do
			table.insert(list, soldier.PrimaryPart)
		end
	elseif kind == "loot" then
		for _, part in CollectionService:GetTagged("Loot") do
			if part:GetAttribute("Item") == "@crate" then
				table.insert(list, part)
			end
		end
	else
		for _, part in CollectionService:GetTagged("Extract") do
			if FREE[part:GetAttribute("Id")] then
				table.insert(list, part)
			end
		end
	end
	return #list > 0 and list[math.random(#list)] or nil
end

-- A free place to stand near there, with nothing in between.
local function beside(part, far)
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris"
	local from = part.Position + Vector3.new(0, 1.5, 0)
	for i = 0, 15 do
		local way = CFrame.Angles(0, i * math.pi / 8, 0).LookVector
		if not workspace:Raycast(from, way * (far + 1.5), params) then
			local floor = workspace:Raycast(from + way * far, Vector3.new(0, -12, 0), params)
			if floor then
				return floor.Position + Vector3.new(0, 3.2, 0)
			end
		end
	end
	return part.Position + Vector3.new(far, 4, 0)
end

-- Puts everybody where something happens. The client reads what to do there.
local function send(kind)
	for i, player in Players:GetPlayers() do
		local body = player.Character
		local place = spot(kind)
		if kind == "duel" and i == 1 then
			-- Stays, and the others come.
			player:SetAttribute("WatchDo", kind)
			player:SetAttribute("WatchAt", place and place.Position + Vector3.new(0, 0.1, 0))
			continue
		end
		if kind == "die" then
			if body and not deaths[player] then
				print(`GLWATCH the test kills {player.Name}, nobody else did`)
				body:FindFirstChildOfClass("Humanoid").Health = 0
			end
		elseif body and place then
			local at = if kind == "exit"
				then place.Position
				else beside(place, if kind == "loot" then 3 else 20)
			player:SetAttribute("WatchDo", kind)
			player:SetAttribute("WatchAt", place.Position)
			pcall(function()
				player:RequestStreamAroundAsync(at, 5)
			end)
			body = player.Character
			if body and body.PrimaryPart then
				-- Without this the anti-cheat puts them back, as it should.
				Characters.moved(player, at)
				body:PivotTo(CFrame.new(at))
			end
			task.wait(1)
			local now = player.Character and player.Character:GetPivot().Position
			print(
				`GLWATCH {player.Name} goes to {kind} {place:GetAttribute("Id") or place.Name} at {at}, is {now and math.floor(
					(now - at).Magnitude
				)} studs off a second later`
			)
		else
			print(`GLWATCH {player.Name} can't go to {kind}: body {body ~= nil}, place {place ~= nil}`)
		end
	end
end

-- What to do at which report, one every 15 seconds.
local PLAN = {
	[2] = "fight",
	[4] = "loot",
	[5] = "loot",
	[6] = "exit",
	[9] = "fight",
	[10] = "fight",
	[12] = "die",
	[14] = "loot",
	[15] = "exit",
}
if workspace:GetAttribute("WatchPlayers") > 1 then
	PLAN = {
		[2] = "duel",
		[4] = "duel",
		[6] = "fight",
		[8] = "loot",
		[9] = "exit",
		[12] = "duel",
		[14] = "fight",
		[16] = "exit",
	}
end
local round = 0
while os.clock() - began < seconds do
	task.wait(15)
	report()
	round += 1
	if raid and PLAN[round] then
		send(PLAN[round])
	end
end
StudioTestService:EndTest("finished")
