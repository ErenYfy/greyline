--!strict
-- The army train on the second track (Raid/Train): stands solid while people can
-- get on, runs over whoever is in its way, and calls every enemy around with its
-- noise. RaidFlow lets those on board out.
--
-- How it looks comes with the map: a model tagged ArmyTrain, as it stands at its
-- stop. Its invisible blocks are in a folder called Solid. It waits in
-- ReplicatedStorage, and each client moves its own copy (client/Train); only the
-- blocks come from here. Without the model there is no train (RaidFlow).
-- The Extract part tells them when it stops (`Comes`) and when it goes (`Leaves`),
-- each only once everybody can hear it anyway, so a cheat doesn't know it earlier.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ai = require("./Ai")
local Extracts = require(ReplicatedStorage.Shared.Raid.Extracts)
local Health = require("./Health")
local Progress = require("./Progress")
local RaidFlow = require("./RaidFlow")
local Rules = require(ReplicatedStorage.Shared.Raid.Train)

local Train = {}

local WORDS = "A train stands at the station. Nobody knows for how long"
local IDLES = 40 -- seconds between two times that enemies hear the engine
local STEP = 0.1
local HIT: Health.Shot = { damage = 5000, penetration = 100, armorDamage = 0, cause = "train" }

local zone: BasePart? = nil
local solids: { BasePart } = {}
local standing: Folder? = nil -- the blocks, while people can get on

local function tell(name: string, value: number?)
	if zone and zone:GetAttribute(name) ~= value then
		zone:SetAttribute(name, value)
	end
end

local function solid(on: boolean)
	if on and standing == nil then
		local folder = Instance.new("Folder")
		folder.Name = "ArmyTrain"
		for _, block in solids do
			block:Clone().Parent = folder
		end
		folder.Parent = workspace
		standing = folder
	elseif not on and standing then
		standing:Destroy()
		standing = nil
	end
end

-- What a step has to do only once.
local said, idled = false, 0

local function stop(at: Vector3, now: number)
	if not said then
		said, idled = true, now
		Ai.hear(at, Rules.LOUD, nil)
		for _, player in Players:GetPlayers() do
			Progress.say(player, WORDS)
		end
	elseif now >= idled + IDLES then
		idled = now
		Ai.hear(at, Rules.IDLE, nil)
	end
end

local function step()
	local part, plan = zone, RaidFlow.train()
	local now = workspace:GetServerTimeNow()
	if part == nil then
		return
	elseif plan == nil or now < plan.stands - Rules.CALLS then
		solid(false)
		tell("Comes")
		tell("Leaves")
		said = false
		return
	end
	tell("Comes", plan.stands)
	if now >= plan.leaves - Rules.WHISTLE and part:GetAttribute("Leaves") == nil then
		tell("Leaves", plan.leaves)
		if now < plan.leaves then
			Ai.hear(part.Position, Rules.LOUD, nil)
		end
	end
	local stands = Rules.stands(plan, now)
	solid(stands)
	if stands then
		stop(part.Position, now)
		return
	end
	local away = Rules.away(plan, now)
	if away then
		if now >= plan.leaves then
			RaidFlow.depart()
		end
		for _, body in Health.within(Rules.body(part.CFrame, part.Size, away)) do
			Health.damage(body, "thorax", HIT)
		end
	end
end

-- After RaidFlow and the marks.
function Train.start()
	for _, part in CollectionService:GetTagged("Extract") do
		local def = Extracts.get(part:GetAttribute("Id") :: any)
		if def and def.train then
			zone = part :: BasePart
		end
	end
	for _, model in CollectionService:GetTagged("ArmyTrain") do
		local folder = model:FindFirstChild("Solid")
		for _, block in if folder then folder:GetDescendants() else {} do
			if block:IsA("BasePart") then
				table.insert(solids, block)
			end
		end
		model.Parent = ReplicatedStorage
	end
	local waited = 0
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited >= STEP then
			waited = 0
			step()
		end
	end)
end

return Train
