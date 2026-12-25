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

-- What the server wants done, until it is done or a new life begins. Clearing the
-- attribute here would hide it when the server asks for the same thing again.
local idle = true
local function order()
	return if idle then nil else Players.LocalPlayer:GetAttribute("WatchDo")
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

say(`is on, user {me.UserId}`)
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

-- The other players as this one sees them.
local function others()
	local root = me.Character and me.Character.PrimaryPart
	local best, far = nil, math.huge
	local said = {}
	for _, player in Players:GetPlayers() do
		if player == me then
			continue
		end
		local body = player.Character
		local chest = body and body:FindFirstChild("UpperTorso")
		local humanoid = body and body:FindFirstChildOfClass("Humanoid")
		if root and chest and humanoid then
			local away = (chest.Position - root.Position).Magnitude
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { me.Character }
			local from = workspace.CurrentCamera.CFrame.Position
			local hit = workspace:Raycast(from, (chest.Position - from) * 1.05, params)
			local clear = hit ~= nil and hit.Instance:IsDescendantOf(body)
			table.insert(
				said,
				`{player.Name} {math.floor(away)} studs away, in view {clear}, {#body:GetDescendants()} things, health {humanoid.Health}`
			)
			if humanoid.Health > 0 and away < far then
				best, far = chest, away
			end
		else
			table.insert(said, `{player.Name} without a body here`)
		end
	end
	return best, far, table.concat(said, ", ")
end

local function nearest()
	if order() == "duel" then
		return others()
	end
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

-- The hideout has no body to walk with.
local Mover = if workspace:GetAttribute("WatchRaid")
	then require(game:GetService("ReplicatedStorage").Client.Mover)
	else nil

RunService:BindToRenderStep("WatchLook", Enum.RenderPriority.Camera.Value - 1, function()
	local camera = workspace.CurrentCamera
	local body = me.Character
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	local from = camera.CFrame.Position
	local job = order()
	if job == "loot" then
		camera.CFrame = CFrame.lookAt(from, me:GetAttribute("WatchAt"))
	elseif target and target.Parent then
		camera.CFrame = CFrame.lookAt(from, target.Position)
	elseif way.Magnitude > 0 then
		camera.CFrame = CFrame.lookAt(from, from + way)
	end
	if Mover then
		Mover.steer = way
	elseif humanoid and humanoid.Health > 0 then
		humanoid:Move(way)
	end
end)

-- Opens the crate in front of us, takes the first thing in it and closes it.
local Client = game:GetService("ReplicatedStorage").Client
local Input = require(Client.Input)
local InventoryClient = require(Client.InventoryClient)
InventoryClient.onRefused(function(name, why)
	print(`GLWATCH {me.Name} asked for {name}, refused: {why}`)
end)
local function closeMenus()
	for _, key in { "inventory", "settings" } do
		if Input.inMenu() then
			press(key)
			task.wait(0.3)
		end
	end
end
local function search()
	closeMenus()
	local text = require(Client.Interact).text()
	press("interact")
	task.wait(6)
	local found, taken = "nothing", nil
	for uid, root in InventoryClient.roots() do
		if root.id == "@crate" then
			local first = root.grids and root.grids[1] and root.grids[1][1]
			found = `a crate with {root.grids and root.grids[1] and #root.grids[1]} things`
			if first and first.item then
				taken = first.item.id
				InventoryClient.ask("pick", uid, first.item.uid)
			end
		end
	end
	task.wait(1)
	print(`GLWATCH {me.Name} searches: it said {text}, opened {found}, menu {Input.inMenu()}, takes {taken}`)
	if Input.inMenu() then
		press("inventory")
	end
end
me:GetAttributeChangedSignal("WatchAt"):Connect(function()
	idle = false
	if order() ~= "loot" then
		return
	end
	task.wait(3)
	local ok, problem = pcall(search)
	if not ok then
		warn(`GLWATCH search: {problem}`)
	end
	idle = true
end)
me.CharacterAdded:Connect(function()
	idle = true
end)
-- Gets the gun ready like a player would.
local GunController = require(Client.GunController)
local GunState = require(game:GetService("ReplicatedStorage").Shared.Guns.GunState)
local function ready()
	closeMenus()
	local gun, state = GunController.current()
	if gun == nil then
		press("primary")
	else
		local why = GunState.blocked(gun, state, os.clock())
		if why == "safe" then
			press("mode")
		elseif why == "empty" or why == "jam" then
			press("reload")
		end
	end
end
-- After being sent to a fight, nothing but fighting for a while.
local fightsTill = 0
me:GetAttributeChangedSignal("WatchAt"):Connect(function()
	idle = false
	local job = order()
	if job == "fight" or job == "duel" then
		fightsTill = os.clock() + 14
	end
	if job == "duel" then
		task.wait(3)
		local _, _, seen = others()
		print(`GLWATCH {me.Name} sees: {seen}`)
	end
end)
local function still()
	local job = order()
	return job == "loot" or job == "exit"
end

local shots = 0
task.spawn(function()
	while true do
		local away
		if still() then
			target, way = nil, Vector3.zero
			task.wait(0.4)
			continue
		end
		target, away = nearest()
		local root = me.Character and me.Character.PrimaryPart
		if target and root then
			local to = (target.Position - root.Position) * Vector3.new(1, 0, 1)
			way = if away > 25 then to.Unit else Vector3.zero
		elseif math.random() < 0.3 then
			way = CFrame.Angles(0, math.random() * 6.28, 0).LookVector
		end
		if target and away < 150 then
			if os.clock() < fightsTill then
				local ok, problem = pcall(ready)
				if not ok then
					warn(`GLWATCH gun: {problem}`)
				end
			end
			press("fire")
			task.wait(0.2)
			if shots % 4 == 0 then
				print(
					`GLWATCH {me.Name} trigger held {Input.held("fire")}, menu {Input.inMenu()}: {_G.WatchGun()}`
				)
			end
			task.wait(0.2)
			hold("fire", false)
			shots += 1
			if shots % 12 == 0 then
				press("reload")
			end
		end
		task.wait(0.4)
	end
end)

for round = 1, 20 do
	for _, key in KEYS do
		while still() or os.clock() < fightsTill do
			task.wait(0.5)
		end
		local name = if type(key) == "table" then key[1] else key
		local ok, problem = pcall(press, name)
		if not ok then
			warn(`GLWATCH key {name}: {problem}`)
		end
		wait(if type(key) == "table" then key[2] else 0.4)
		hold(name, false)
		wait(0.4)
	end
	say(`round {round}, {shots} bursts`)
end
