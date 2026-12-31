--!strict
-- Doors: opening, closing, keys. What stops people and bullets is the part
-- Leaf, which jumps to its new place; clients swing the model Look by themselves.
--
-- Every door is a model tagged "Door" with the attributes Material, Open,
-- Locked, Key, Turn (degrees from shut), Hinge, and Slow while somebody eases it
-- open or shut. That way it can stand open a crack, or at any other angle.
-- `Mains` is on doors with an electric lock: shut until the town has power.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local Layout = require(ReplicatedStorage.Shared.Map.Doors)
local Models = require(ReplicatedStorage.Shared.Models)
local Net = require(ReplicatedStorage.Shared.Net)
local RateLimiter = require(ReplicatedStorage.Shared.Core.RateLimiter)

type Door = {
	model: Model,
	leaf: BasePart,
	hinge: CFrame,
	middle: CFrame,
	swing: number?,
	usableAt: number,
	easing: Player?, -- who has their hand on it
	eased: { way: number, at: number }?, -- where to, and when they let go
}

local Doors = {}

local ASIDE = Layout.ASIDE
local TICK = 0.1 -- seconds between two steps of a door that is eased
local AGAIN = 2.5 -- seconds in which taking hold of it again goes on the same way
local CELL = 16 -- studs: the squares doors are looked up by
local WIRED = 5 -- studs from the hinge of an electric door to its mark
local PUSH = 5 -- studs at which an enemy opens a door it walks towards

local doors: { [Instance]: Door } = {}
-- By square of the map: the doors within reach of anyone in it.
local near: { [number]: { Door } } = {}
local limit = RateLimiter.new(4, 6)

local function square(x: number, z: number): number
	return math.floor(x / CELL) * 4096 + math.floor(z / CELL)
end

local listeners: { (position: Vector3, by: Model, eased: boolean) -> () } = {}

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
	local source = Models.find("Props", prop :: string)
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
		easing = nil,
		eased = nil,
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

-- Which way it opens for them: the way it already stands, or away.
local function side(door: Door, from: Vector3): number
	local turn = door.model:GetAttribute("Turn") :: number
	return if turn ~= 0 then math.sign(turn) else door.swing or Layout.away(door.hinge, from)
end

local function open(door: Door, from: Vector3)
	turnTo(door, Layout.WIDE * side(door, from))
end

local function within(door: Door, root: BasePart): boolean
	return (root.Position - door.leaf.CFrame.Position).Magnitude <= Layout.REACH
end

local function heard(door: Door, by: Model, eased: boolean)
	for _, listener in listeners do
		task.spawn(listener, door.hinge.Position, by, eased)
	end
end

-- Moves slowly for as long as they keep their hand on it.
local function ease(door: Door, player: Player, root: BasePart)
	local turn = door.model:GetAttribute("Turn") :: number
	local now, last = os.clock(), door.eased
	local opens = turn == 0 or (last ~= nil and last.way ~= 0 and now - last.at < AGAIN)
	local goal = if opens then Layout.WIDE * side(door, root.Position) else 0
	door.easing = player
	door.model:SetAttribute("Slow", true)
	while door.easing == player and turn ~= goal and root.Parent and within(door, root) do
		local step = Layout.SLOW * TICK
		turn += math.clamp(goal - turn, -step, step)
		turnTo(door, turn)
		task.wait(TICK)
	end
	if door.easing == player then
		door.easing = nil
	end
	door.usableAt = os.clock()
	door.eased = { way = goal, at = os.clock() }
	door.model:SetAttribute("Slow", nil)
end

-- Unlocks it with a key they carry. False when they have none.
local function unlock(player: Player, door: Door): boolean
	local person = InventoryServer.person(player)
	local kind = door.model:GetAttribute("Key")
	local key = if person and type(kind) == "string" then Inventory.first(person, kind) else nil
	if person == nil or key == nil then
		return false
	end
	Inventory.useUp(person, key)
	InventoryServer.touched(player)
	door.model:SetAttribute("Locked", false)
	letEnemies(door.leaf)
	return true
end

local function onUse(player: Player, model: unknown, how: unknown)
	local door = if model ~= nil then doors[model :: any] else nil
	if door and how == "stop" then
		if door.easing == player then
			door.easing = nil
		end
		return
	end
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.Health > 0 and humanoid.RootPart
	if door == nil or not root or not limit:allow(player, os.clock()) then
		return
	elseif not within(door, root) or door.easing or os.clock() < door.usableAt then
		return
	end
	if door.model:GetAttribute("Locked") and not unlock(player, door) then
		Net.event("DoorNo"):FireClient(player, door.model)
	elseif how == "ease" then
		heard(door, character :: Model, true)
		ease(door, player, root)
		return
	elseif math.abs(door.model:GetAttribute("Turn") :: number) >= ASIDE then
		turnTo(door, 0)
	else
		open(door, root.Position)
	end
	if not door.model:GetAttribute("Locked") and character then
		heard(door, character, false)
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
			and (door.easing or os.clock() >= door.usableAt)
		then
			door.easing = nil -- out of their hand
			open(door, position)
		end
	end
end

-- With power the electric lock of this door lets go, without it falls shut.
function Doors.power(model: Model, on: boolean)
	local door = doors[model]
	model:SetAttribute("Locked", not on)
	local pass = door.leaf:FindFirstChildWhichIsA("PathfindingModifier")
	if on and pass == nil then
		letEnemies(door.leaf)
	elseif not on then
		door.easing = nil
		if pass then
			pass:Destroy()
		end
		door.leaf.CollisionGroup = "Default"
		turnTo(door, 0)
	end
end

-- Puts an electric lock on the door at this place.
function Doors.wire(at: Vector3): Model?
	local best: Door?, nearest = nil, WIRED
	for _, door in doors do
		local far = (door.hinge.Position - at).Magnitude
		if far < nearest then
			best, nearest = door, far
		end
	end
	if best == nil then
		return nil
	end
	best.model:SetAttribute("Mains", true)
	best.model:SetAttribute("Key", nil)
	Doors.power(best.model, false)
	return best.model
end

-- A player opened or closed one, `eased` when they did it slowly.
function Doors.onUse(listener: (position: Vector3, by: Model, eased: boolean) -> ())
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
