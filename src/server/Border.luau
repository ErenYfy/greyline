--!strict
-- Keeps people on the map: mines and a sniper behind its edge, and a wall
-- nobody sees at the very end. Raid/Edge knows where.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Edge = require(ReplicatedStorage.Shared.Raid.Edge)
local Grenades = require("./Grenades")
local GunServer = require("./GunServer")
local Guns = require(ReplicatedStorage.Shared.Guns)
local Health = require("./Health")
local Kinds = require(ReplicatedStorage.Shared.Grenades)
local Near = require("./Near")
local Net = require(ReplicatedStorage.Shared.Net)
local Plan = require(ReplicatedStorage.Shared.Map.Plan)
local Progress = require("./Progress")
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)
local Projectile = require(ReplicatedStorage.Shared.Guns.Projectile)

local Border = {}

local TICK = 0.1
local FEET = 3 -- studs under the root part
local AIR = 5 -- studs above the ground where feet are safe from mines
local FUSE = 0.3 -- seconds between the step and the bang
local MINE: Kinds.Frag = {
	pieces = 700,
	damage = 26,
	penetration = 18,
	armorDamage = 0.5,
	reach = 45,
	pressure = 130,
	pressureReach = 11,
}

local CLICK = Senses.carries(Senses.LOUDNESS.key) -- studs, see client/DoorSounds

local PATIENCE = 2.5 -- seconds until the first shot, which only warns
local BETWEEN = { 1.8, 3.2 }
local FAR, HIGH = 260, 40 -- studs from its target to the sniper
local WARNING = 5 -- studs the first shot passes by
local CARTRIDGE = "ammo_556_fmj"

type Watched = { shotAt: number, shots: number }

local random = Random.new()
local seed = random:NextNumber() * 1000
local spent: { [string]: boolean } = {}
local watched: { [Player]: Watched } = {}
local told: { [Player]: boolean } = {}
local sniper: Model
local rifle: Guns.Gun

local function step(root: BasePart)
	local at = root.Position
	local id, x, z = Edge.mine(at.X, at.Z, seed)
	if id == nil or spent[id] then
		return
	end
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	local ground = workspace:Raycast(at, Vector3.new(0, -FEET - AIR, 0), params)
	if ground == nil then
		return
	end
	spent[id] = true
	for _, player in Near.players(at, CLICK) do
		Net.event("MineClick"):FireClient(player, at)
	end
	local place = Vector3.new(x, ground.Position.Y + 0.1, z)
	task.delay(FUSE, function()
		Grenades.burst(place, MINE, "Mine")
	end)
end

local function shoot(character: Model, warn: boolean)
	-- From the side an arm would be in front of the chest.
	local head = character:FindFirstChild("Head") :: BasePart?
	if head == nil then
		return
	end
	local at = Near.eye(character) :: Vector3
	-- From outside the map, on the side they went over.
	local out = Vector3.new(at.X, 0, at.Z).Unit
	local from = at + out * FAR + Vector3.new(0, HIGH, 0)
	local time = (at - from).Magnitude / rifle.muzzleSpeed
	local aim = at + head.AssemblyLinearVelocity * time - Projectile.GRAVITY * (time * time / 2)
	if warn then
		aim += out:Cross(Vector3.yAxis) * WARNING
	end
	GunServer.shoot(sniper, rifle, CARTRIDGE, from, (aim - from).Unit)
end

local function watch(player: Player, character: Model, now: number)
	local w = watched[player]
	if w == nil then
		watched[player] = { shotAt = now + PATIENCE, shots = 0 }
	elseif now >= w.shotAt then
		shoot(character, w.shots == 0)
		w.shots += 1
		w.shotAt = now + random:NextNumber(BETWEEN[1], BETWEEN[2])
	end
end

local function look(player: Player, now: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local danger: Edge.Danger?, deep: number = nil, 0
	if character and root and Health.alive(character) then
		danger, deep = Edge.at(root.Position.X, root.Position.Z)
	end
	if danger == nil or character == nil or root == nil then
		watched[player], told[player] = nil, nil
		return
	end
	if not told[player] then
		told[player] = true
		Progress.say(
			player,
			if danger == "mines"
				then "This field is mined. Turn back"
				else "You're in a sniper's sight. Turn back"
		)
	end
	if deep > Edge.CALM then
		if danger == "mines" then
			step(root)
		else
			watch(player, character, now)
		end
	end
end

local function walls()
	local folder = Instance.new("Folder")
	folder.Name = "Border"
	-- Each side in two halves: Roblox makes no part longer than 2048 studs.
	for i = 0, 3 do
		for _, half in { -0.5, 0.5 } do
			local wall = Instance.new("Part")
			wall.Anchored = true
			wall.Transparency = 1
			wall.CanQuery = false -- bullets fly on
			wall.CanTouch = false
			wall.CastShadow = false
			wall.Size = Vector3.new(Plan.OUTER, 400, 4)
			wall.CFrame = CFrame.Angles(0, i * math.pi / 2, 0)
				* CFrame.new(half * Plan.OUTER, 100, Plan.OUTER)
			wall.Parent = folder
		end
	end
	folder.Parent = workspace
end

function Border.start()
	walls()
	sniper = Instance.new("Model")
	sniper.Name = "Sniper"
	rifle = table.clone(assert(Guns.get("ar556_sentry")))
	rifle.name = "Border sniper"
	task.spawn(function()
		while true do
			task.wait(TICK)
			for _, player in Players:GetPlayers() do
				look(player, os.clock())
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		watched[player], told[player] = nil, nil
	end)
end

return Border
