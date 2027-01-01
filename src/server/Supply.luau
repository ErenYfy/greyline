--!strict
-- Drops the supply crate: picks open ground, tells everyone, and once it has
-- landed there is a solid box to search, with red smoke next to it. What it
-- looks like on the way down is up to client/Supply.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ai = require("./Ai")
local Beats = require("./Beats")
local Characters = require("./Characters")
local Grenades = require("./Grenades")
local Ground = require(ReplicatedStorage.Shared.Map.Ground)
local Health = require("./Health")
local InventoryServer = require("./InventoryServer")
local Loot = require("./Loot")
local LootRoll = require(ReplicatedStorage.Shared.Inventory.LootRoll)
local Map = require(ReplicatedStorage.Shared.Map)
local Players = game:GetService("Players")
local Progress = require("./Progress")
local RaidFlow = require("./RaidFlow")
local Rules = require(ReplicatedStorage.Shared.Raid.Supply)
local Saves = require("./Saves")
local Senses = require(ReplicatedStorage.Shared.Ai.Senses)

local Supply = {}

local SMOKE = "grenade_smoke_red"
local ABOVE = 260 -- studs over the ground from where to look down

local random = Random.new()

local function roll(): number
	return random:NextNumber()
end

local function top(x: number, z: number): (number, boolean)
	local ground = Ground.height(x, z)
	local params = RaycastParams.new()
	params.CollisionGroup = "Debris" -- passes through people
	local hit = workspace:Raycast(Vector3.new(x, ground + ABOVE, z), Vector3.new(0, -ABOVE - 20, 0), params)
	if hit == nil or ground < Ground.WATER + 2 then
		return ground, false
	end
	return hit.Position.Y, math.abs(hit.Position.Y - ground) < 1.5
end

-- The box everybody bumps into, and which clients see as the crate.
local function crate(land: Vector3, turn: number): Part
	local model = Instance.new("Model")
	model.Name = "Supply"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- the chute is seen from far away
	local box = Instance.new("Part")
	box.Name = "Crate"
	box.Size = Rules.SIZE
	box.CFrame = CFrame.new(land + Vector3.new(0, Rules.SIZE.Y / 2, 0)) * CFrame.Angles(0, turn, 0)
	box.Anchored = true
	box.CanCollide, box.CanQuery, box.CanTouch = false, false, false
	box.Transparency = 1
	box.Material = Enum.Material.WoodPlanks
	box:SetAttribute("Land", land)
	box:SetAttribute("Turn", turn)
	box:SetAttribute("Began", workspace:GetServerTimeNow())
	box:AddTag("SupplyCrate")
	box.Parent = model
	model.Parent = workspace
	return box
end

-- Whoever stands right under it is pushed aside, or they'd be stuck in it.
local function clear(box: Part)
	local reach = math.max(Rules.SIZE.X, Rules.SIZE.Z) / 2 + 1.5
	for _, character in Health.living() do
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local way = if root then root.Position - box.Position else Vector3.zero
		local flat = way * Vector3.new(1, 0, 1)
		if root and flat.Magnitude < reach and math.abs(way.Y) < Rules.SIZE.Y / 2 + 3 then
			local side = if flat.Magnitude > 0.1 then flat.Unit else box.CFrame.LookVector
			local to = root.Position + side * (reach + 0.5 - flat.Magnitude)
			character:PivotTo(CFrame.new(to) * root.CFrame.Rotation)
			local player = Players:GetPlayerFromCharacter(character)
			if player then
				Characters.moved(player, to)
			end
		end
	end
end

-- One crate, now. Returns where it will land.
function Supply.drop(): Vector3?
	local land = Rules.spot(roll, top)
	if land == nil then
		return nil
	end
	local box = crate(land, roll() * math.pi * 2)
	local sides = {}
	for _, area in Map.areas do
		table.insert(sides, { x = area.middle[1], z = area.middle[2], name = area.zone })
	end
	local words = Rules.words(land, sides)
	for _, player in Players:GetPlayers() do
		Progress.say(player, words)
	end
	task.delay(Rules.FALL, function()
		clear(box)
		box.CanCollide, box.CanQuery = true, true
		local found = LootRoll.at("supply", Saves.newUid, roll)
		if found then
			Loot.put(found, box.CFrame)
			InventoryServer.onLook(found.uid, function()
				box:SetAttribute("Open", true)
			end)
		end
		Grenades.flare(
			SMOKE,
			land + (box.CFrame.RightVector * (Rules.SIZE.X / 2 + 2)) + Vector3.new(0, 0.3, 0)
		)
		Ai.hear(land, Senses.LOUDNESS.supply, nil)
	end)
	return land
end

function Supply.start()
	RaidFlow.onStart(function()
		for _, seconds in Rules.times(roll) do
			Beats.add(seconds)
			task.delay(seconds, function()
				Supply.drop()
			end)
		end
	end)
end

return Supply
