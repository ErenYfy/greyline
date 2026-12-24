--!nocheck
-- Only in places made by tools/studio/play.py: plays by itself, so that errors
-- show up in Studio's log. In the raid it uses every key once, in the lobby it
-- opens every page and clicks around.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Stats = game:GetService("Stats")

-- Somebody may be using the computer: everything plays, but at volume 0.
local mute = Instance.new("SoundGroup")
mute.Name = "WatchMute"
mute.Volume = 0
mute.Parent = SoundService
local function silence(thing)
	if thing:IsA("Sound") and thing.SoundGroup == nil then
		thing.SoundGroup = mute
	elseif thing:IsA("SoundGroup") and thing ~= mute and not thing:IsDescendantOf(mute) then
		thing.Parent = mute
	end
end
game.DescendantAdded:Connect(function(thing)
	-- Studio's own things may not be looked at.
	local ok, group = pcall(thing.IsA, thing, "SoundGroup")
	if ok and group then
		task.defer(pcall, silence, thing)
	elseif ok then
		pcall(silence, thing)
	end
end)
for _, thing in game:GetDescendants() do
	pcall(silence, thing)
end

local PAGES = {
	"traders",
	"guns",
	"quests",
	"hideout",
	"insurance",
	"market",
	"player",
	"uniform",
	"settings",
	"intro",
}

local me = Players.LocalPlayer
local slowest, frames, since = 0, 0, os.clock()
RunService.RenderStepped:Connect(function(took)
	slowest = math.max(slowest, took)
	frames += 1
end)

local function say(what)
	local gui = me:FindFirstChildOfClass("PlayerGui")
	local screens = {}
	for _, screen in gui and gui:GetChildren() or {} do
		if screen:IsA("ScreenGui") and screen.Enabled then
			table.insert(screens, `{screen.Name} {#screen:GetDescendants()}`)
		end
	end
	print(
		`GLWATCH {me.Name} {what}: {math.floor(frames / (os.clock() - since))} frames a second, the slowest {math.floor(
			slowest * 1000
		)} ms, `
			.. `gets {math.floor(Stats.DataReceiveKbps)} KB/s, camera {workspace.CurrentCamera.CameraType.Name} at {workspace.CurrentCamera.CFrame.Position}, `
			.. table.concat(screens, ", ")
	)
	slowest, frames, since = 0, 0, os.clock()
end

local function wait(seconds)
	task.wait(seconds)
end

say("is on")
if not game:IsLoaded() then
	game.Loaded:Wait()
end
wait(15)
say("loaded")

local lobby = _G.WatchLobby
if lobby then
	local random = Random.new(me.UserId)
	local function click()
		local actions = {}
		for _, element in lobby.sheet() do
			-- "start" and the like leave the lobby; everything else is fair.
			if element.action and element.action.name ~= "back" then
				table.insert(actions, element.action)
			end
		end
		if #actions > 0 then
			local action = actions[random:NextInteger(1, #actions)]
			local ok, problem = pcall(lobby.click, action)
			if not ok then
				warn(`GLWATCH click {action.name} {action.arg}: {problem}`)
			end
		end
		return #actions
	end
	for _, page in PAGES do
		local ok, problem = pcall(lobby.go, page)
		if not ok then
			warn(`GLWATCH page {page}: {problem}`)
		end
		wait(1.5)
		local most = 0
		for _ = 1, 25 do
			most = math.max(most, click())
			wait(0.2)
		end
		say(`page {page} with {most} buttons`)
	end
	pcall(lobby.go, "stash")
	wait(3)
	say("stash")
	return
end

local press, hold = _G.WatchKeys.press, _G.WatchKeys.hold
-- What a player does in a first minute. Holding a key: { key, seconds }.
local KEYS = {
	"primary",
	{ "fire", 1 },
	"reload",
	{ "aim", 1.5 },
	"mode",
	"check",
	{ "leanLeft", 1 },
	{ "leanRight", 1 },
	"crouch",
	"crouch",
	"prone",
	"prone",
	"lamps",
	"secondary",
	"reload",
	"melee",
	{ "grenade", 1 },
	"nextGrenade",
	"aside",
	"point",
	"callHelp",
	"callCome",
	"callout",
	"callout",
	"raid",
	"raid",
	"interact",
	"heal",
	"quick4",
	"nightVision",
	"visor",
	"holster",
	"nextGun",
	"inventory",
	"inventory",
	"settings",
	"settings",
	{ "sprint", 1 },
}
local target: BasePart? = nil
local way = Vector3.zero -- where to walk

-- The one Roblox gives everybody would stand still without a keyboard.
pcall(function()
	require(me.PlayerScripts:WaitForChild("PlayerModule", 10)):GetControls():Disable()
end)

local function nearest()
	local root = me.Character and me.Character.PrimaryPart
	local best, far = nil, 250
	for _, soldier in root and CollectionService:GetTagged("Soldier") or {} do
		local humanoid = soldier:FindFirstChildOfClass("Humanoid")
		local head = soldier:FindFirstChild("UpperTorso")
		if soldier ~= me.Character and humanoid and humanoid.Health > 0 and head then
			local away = (head.Position - root.Position).Magnitude
			if away < far then
				best, far = head, away
			end
		end
	end
	return best, far
end

RunService:BindToRenderStep("WatchLook", Enum.RenderPriority.Camera.Value - 1, function()
	local camera = workspace.CurrentCamera
	local body = me.Character
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	local from = camera.CFrame.Position
	if target and target.Parent then
		camera.CFrame = CFrame.lookAt(from, target.Position)
	elseif way.Magnitude > 0 then
		camera.CFrame = CFrame.lookAt(from, from + way)
	end
	if humanoid and humanoid.Health > 0 then
		humanoid:Move(way)
	end
end)

local shots = 0
task.spawn(function()
	while true do
		local away
		target, away = nearest()
		local root = me.Character and me.Character.PrimaryPart
		if target and root then
			local to = (target.Position - root.Position) * Vector3.new(1, 0, 1)
			way = if away > 25 then to.Unit else Vector3.zero
		elseif math.random() < 0.3 then
			way = CFrame.Angles(0, math.random() * 6.28, 0).LookVector
		end
		if target and away < 150 then
			press("fire")
			task.wait(0.4)
			hold("fire", false)
			shots += 1
			if shots % 12 == 0 then
				press("reload")
			end
		end
		task.wait(0.4)
	end
end)

local humanoid = nil
for round = 1, 20 do
	local body = me.Character
	humanoid = body and body:FindFirstChildOfClass("Humanoid")
	for _, key in KEYS do
		local name = if type(key) == "table" then key[1] else key
		local ok, problem = pcall(press, name)
		if not ok then
			warn(`GLWATCH key {name}: {problem}`)
		end
		wait(if type(key) == "table" then key[2] else 0.4)
		hold(name, false)
		wait(0.4)
	end
	say(`round {round}, {shots} bursts, health {humanoid and humanoid.Health}`)
end
