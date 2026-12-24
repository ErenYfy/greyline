--!strict
-- Doors: opening, closing, keys. What stops people and bullets is the part
-- Leaf, which jumps to its new place; clients swing the model Look by themselves.
--
-- Every door is a model tagged "Door" with the attributes Material, Open,
-- Locked, Key, Turn (degrees from shut) and Hinge.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Layout = require(ReplicatedStorage.Shared.Map.Doors)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)

type Door = { model: Model, leaf: BasePart, hinge: CFrame, middle: CFrame, swing: number?, usableAt: number }

local Doors = {}

local ASIDE = 60 -- degrees: opened less than this, a door is still in the way
local CELL = 16 -- studs: the squares doors are looked up by
local PUSH = 5 -- studs at which an enemy opens a door it walks towards

local doors: { [Instance]: Door } = {}
-- By square of the map: the doors within reach of anyone in it.
local near: { [number]: { Door } } = {}
local limit = RateLimiter.new(4, 6)

local function square(x: number, z: number): number
	return math.floor(x / CELL) * 4096 + math.floor(z / CELL)
end

local listeners: { (position: Vector3, by: Model) -> () } = {}

local function turnTo(door: Door, turn: number)
	door.leaf.CFrame = Layout.at(door.hinge, turn) * door.middle
	door.model:SetAttribute("Turn", turn)
	door.model:SetAttribute("Open", turn ~= 0)
	door.usableAt = os.clock() + Layout.TIME
end

-- Enemies plan their way through the leaf and open it (see Doors.push). It
-- never stops them, or one standing open in a small room would keep them there.
local function letEnemies(leaf: BasePart)
	leaf.CollisionGroup = "Doors"
	local pass = Instance.new("PathfindingModifier")
	pass.PassThrough = true
	pass.Parent = leaf
end

local function build(point: BasePart, folder: Instance)
	local prop = point:GetAttribute("Prop")
	local shape = if type(prop) == "string" then Layout.leaf(prop) else nil
	if shape == nil then
		warn(`[Doors] no prop {prop}`)
		return
	end
	local key, ajar, swing =
		point:GetAttribute("Key"), point:GetAttribute("Ajar"), point:GetAttribute("Swing")
	local model = Instance.new("Model")
	model.Name = "Door"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local leaf = Instance.new("Part")
	leaf.Name = "Leaf"
	leaf.Anchored = true
	leaf.CanTouch = false
	leaf.Transparency = 1
	leaf.CastShadow = false
	leaf.Size = Vector3.new(shape.size[1], shape.size[2], shape.size[3])
	leaf.Material = Enum.Material.Metal
	leaf.Parent = model
	local material = Layout.material(prop :: string)
	if material == "wood" then
		leaf.Material = Enum.Material.Wood
	elseif material == "glass" then
		leaf.Material = Enum.Material.Glass
	end
	if key == nil then
		letEnemies(leaf)
	end
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local props = assets and assets:FindFirstChild("Props")
	local source = props and props:FindFirstChild(prop :: string)
	if source then
		local look = source:Clone() :: Model
		look.Name = "Look"
		for _, part in look:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			end
		end
		look:PivotTo(point.CFrame)
		look.Parent = model
	end
	model:SetAttribute("Material", material)
	model:SetAttribute("Locked", key ~= nil)
	model:SetAttribute("Key", key)
	model:SetAttribute("Hinge", point.CFrame)
	local door: Door = {
		model = model,
		leaf = leaf,
		hinge = point.CFrame,
		middle = CFrame.new(shape.middle[1], shape.middle[2], shape.middle[3]),
		swing = if type(swing) == "number" then math.sign(swing) else nil,
		usableAt = 0,
	}
	turnTo(door, if type(ajar) == "number" then ajar else 0)
	model:AddTag("Door")
	model.Parent = folder
	doors[model] = door
	-- The leaf swings around its hinge, so it is never further off than this.
	local at, reach = door.hinge.Position, PUSH + door.middle.Position.Magnitude
	for x = math.floor((at.X - reach) / CELL), math.floor((at.X + reach) / CELL) do
		for z = math.floor((at.Z - reach) / CELL), math.floor((at.Z + reach) / CELL) do
			local key = square(x * CELL, z * CELL)
			near[key] = near[key] or {}
			table.insert(near[key], door)
		end
	end
end

local function open(door: Door, from: Vector3)
	turnTo(door, Layout.WIDE * (door.swing or Layout.away(door.hinge, from)))
end

-- Unlocks it with a key they carry. False when they have none.
local function unlock(player: Player, door: Door): boolean
	local person = InventoryServer.person(player)
	local key = person and Inventory.first(person, door.model:GetAttribute("Key") :: string)
	if person == nil or key == nil then
		return false
	end
	Inventory.useUp(person, key)
	InventoryServer.touched(player)
	door.model:SetAttribute("Locked", false)
	letEnemies(door.leaf)
	return true
end

local function onUse(player: Player, model: unknown)
	local door = if model ~= nil then doors[model :: any] else nil
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
	if door == nil or not root or not limit:allow(player, os.clock()) then
		return
	elseif
		(root.Position - door.leaf.CFrame.Position).Magnitude > Layout.REACH or os.clock() < door.usableAt
	then
		return
	end
	if door.model:GetAttribute("Locked") and not unlock(player, door) then
		Net.event("DoorNo"):FireClient(player, door.model)
	elseif door.model:GetAttribute("Open") then
		turnTo(door, 0)
	else
		open(door, root.Position)
	end
	if not door.model:GetAttribute("Locked") and character then
		for _, listener in listeners do
			task.spawn(listener, door.hinge.Position, character)
		end
	end
end

-- An enemy walks this way: opens what isn't locked.
function Doors.push(position: Vector3, way: Vector3)
	for _, door in near[square(position.X, position.Z)] or {} do
		local offset = door.leaf.CFrame.Position - position
		if
			offset.Magnitude < PUSH
			and offset:Dot(way) > 0
			and math.abs(door.model:GetAttribute("Turn") :: number) < ASIDE
			and not door.model:GetAttribute("Locked")
			and os.clock() >= door.usableAt
		then
			open(door, position)
		end
	end
end

-- A player opened or closed one.
function Doors.onUse(listener: (position: Vector3, by: Model) -> ())
	table.insert(listeners, listener)
end

function Doors.start()
	local folder = Instance.new("Folder")
	folder.Name = "Doors"
	folder.Parent = workspace
	for _, point in CollectionService:GetTagged("DoorPoint") do
		if point:IsA("BasePart") then
			build(point, folder)
		end
	end
	Net.event("DoorUse").OnServerEvent:Connect(onUse)
	Players.PlayerRemoving:Connect(function(player)
		limit:forget(player)
	end)
end

return Doors
