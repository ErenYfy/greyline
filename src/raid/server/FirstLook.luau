--!strict
-- Builds the first look (Shared/Raid/FirstLook) instead of the whole raid, when
-- Workspace has the attribute FirstLook. look.project.json sets it.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Carry = require(ServerScriptService.Common.Carry)
local Characters = require(ServerScriptService.Common.Characters)
local Look = require(ReplicatedStorage.Shared.Raid.FirstLook)
local Loot = require(ServerScriptService.Common.Loot)
local Map = require(ServerScriptService.Common.Map)
local Rig = require(ServerScriptService.Common.Rig)
local Saves = require(ServerScriptService.Common.Saves)
local Wear = require(ServerScriptService.Common.Wear)

local FirstLook = {}

local function at(place: { number }): CFrame
	return CFrame.new(place[1], place[2], place[3])
end

function FirstLook.build()
	Map.start(Look.ZONE)
	-- Nobody to fight and nothing to find: most of it isn't uploaded yet.
	for _, tag in { "EnemySpawn", "LootPoint" } do
		for _, point in CollectionService:GetTagged(tag) do
			point:Destroy()
		end
	end
	local spawnPoint = Instance.new("Part")
	spawnPoint.Name = "PlayerSpawn"
	spawnPoint.Anchored = true
	spawnPoint.Transparency = 1
	spawnPoint.CanCollide, spawnPoint.CanQuery, spawnPoint.CanTouch = false, false, false
	spawnPoint.CFrame = at(Look.PLAYER)
	spawnPoint:AddTag("PlayerSpawn")
	spawnPoint.Parent = workspace
end

-- Once the rest of the server has started.
function FirstLook.people()
	local model = Rig.new(Characters.look())
	model.Name = "Soldier"
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local height = humanoid.HipHeight + root.Size.Y / 2
	model:PivotTo(at(Look.SOLDIER) * CFrame.new(0, height, 0) * CFrame.Angles(0, math.pi, 0))
	root.Anchored = true
	model.Parent = workspace
	local person = Look.soldier(Saves.newUid)
	local gun = (person.parts :: any).primary
	Carry.add(model)
	Wear.follow(model, person, Look.UNIFORM)
	Carry.arm(model, gun)
	model:SetAttribute("Holding", gun.id)
	Loot.drop(Look.helmet(Saves.newUid), at(Look.FLOOR))
end

return FirstLook
