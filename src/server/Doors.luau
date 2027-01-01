--!strict
-- Doors: opening, closing, keys. What stops people and bullets is the part
-- Leaf, which jumps to its new place; clients swing the model Look by themselves.
--
-- Every door is a model tagged "Door" with the attributes Material, Open,
-- Locked, Key, Turn (degrees from shut), Hinge, and Slow while somebody eases it
-- open or shut. That way it can stand open a crack, or at any other angle.
-- `Mains` is on doors with an electric lock: shut until the town has power.
-- Kicks counts the ones it held, Bursts how often it flew open from one, and
-- Broken says that its lock is gone.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Hands = require("./Hands")
local Health = require("./Health")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryServer = require("./InventoryServer")
local KickPose = require(ReplicatedStorage.Shared.View.KickPose)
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
	draw: number, -- how much its lock takes, 0 to 1
	took: number, -- kicks so far
	lock: number, -- how well it holds, random from 0 to 1
}

-- How it was moved: by hand, slowly, kicked but still shut, or kicked open.
export type How = "hand" | "eased" | "kick" | "burst" | "key"

local Doors = {}

local ASIDE = Layout.ASIDE
local TICK = 0.1 -- seconds between two steps of a door that is eased
local AGAIN = 2.5 -- seconds in which taking hold of it again goes on the same way
local CELL = 16 -- studs: the squares doors are looked up by
local WIRED = 5 -- studs from the hinge of an electric door to its mark
local PUSH = 5 -- studs at which an enemy opens a door it walks towards

local PAIR = 0.8 -- studs more than the width of both leaves between the hinges of a pair

local doors: { [Instance]: Door } = {}
local random = Random.new()
-- By square of the map: the doors within reach of anyone in it.
local near: { [number]: { Door } } = {}
local limit = RateLimiter.new(4, 6)

local function square(x: number, z: number): number
	return math.floor(x / CELL) * 4096 + math.floor(z / CELL)
end

local listeners: { (position: Vector3, by: Model, how: How) -> () } = {}
local bursts: { (hits: (at: Vector3) -> number, middle: Vector3, by: Model) -> () } = {}

local function turnTo(door: Door, turn: number)
	if turn == 0 and door.model:GetAttribute("Broken") then
		turn = Layout.LOOSE * (door.swing or 1) -- nothing holds it any more
	end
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

-- The other leaf of the same doorway, once that one is built.
local function twin(at: CFrame, wide: number): Door?
	for _, other in doors do
		local offset = at:PointToObjectSpace(other.hinge.Position)
		local gap = math.abs(offset.X - wide - other.leaf.Size.X)
		if gap < PAIR and math.abs(offset.Z) < 0.5 and math.abs(offset.Y) < 0.5 then
			return other
		end
	end
	return nil
end

local function build(point: BasePart, folder: Instance)
	local prop = point:GetAttribute("Prop")
	local shape = if type(prop) == "string" then Layout.leaf(prop) else nil
	if shape == nil then
		warn(`[Doors] no prop {prop}`)
		return
	end
	local key, ajar, swing =
		point:GetAttribute("Key") or Layout.GATES[prop :: string],
		point:GetAttribute("Ajar"),
		point:GetAttribute("Swing")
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
	model:SetAttribute("Weak", point:GetAttribute("Weak"))
	model:SetAttribute("Hinge", point.CFrame)
	model:SetAttribute("Gate", Layout.GATES[prop :: string])
	local door: Door = {
		model = model,
		leaf = leaf,
		hinge = point.CFrame,
		middle = CFrame.new(shape.middle[1], shape.middle[2], shape.middle[3]),
		swing = if type(swing) == "number" then math.sign(swing) else nil,
		usableAt = 0,
		easing = nil,
		eased = nil,
		draw = random:NextNumber(),
		took = 0,
		lock = random:NextNumber(),
	}
	local stands = if type(ajar) == "number" and math.abs(ajar) >= 1 then ajar else 0
	if key == nil and not (point:GetAttribute("Stays") or Layout.STAY[prop :: string]) then
		local other = twin(point.CFrame, shape.size[1])
		door.draw = if other then other.draw else door.draw
		local built = stands
		stands = Layout.found(stands, door.draw)
		if other then
			other.model:SetAttribute("Locked", false) -- a pair is too wide to bar
		elseif built ~= 0 and Layout.barred(material, stands, door.draw) then
			model:SetAttribute("Locked", true)
		end
	end
	turnTo(door, stands)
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

local function heard(door: Door, by: Model, how: How)
	for _, listener in listeners do
		task.spawn(listener, door.hinge.Position, by, how)
	end
end

local function count(thing: Instance, name: string)
	thing:SetAttribute(name, ((thing:GetAttribute(name) :: number?) or 0) + 1)
end

-- It flies open, away from whoever is at `from`, and into whoever is behind it.
local function burst(door: Door, from: Vector3, by: Model)
	local way = Layout.away(door.hinge, from)
	door.easing = nil -- out of anybody's hand
	count(door.model, "Bursts")
	turnTo(door, Layout.WIDE * way)
	local hinge, wide = door.hinge, door.leaf.Size.X
	for _, listener in bursts do
		task.spawn(listener, function(at: Vector3): number
			return Layout.hits(hinge, way, wide, at)
		end, hinge * CFrame.new(door.middle.Position).Position, by)
	end
end

-- The sole is on it now.
local function land(door: Door, character: Model, root: BasePart)
	local model, turn = door.model, door.model:GetAttribute("Turn") :: number
	if
		math.abs(turn) >= ASIDE
		or Layout.far(door.leaf.CFrame, door.leaf.Size, root.Position) > Layout.KICK.REACH
	then
		return -- open already, or they were moved away from it
	end
	local locked = model:GetAttribute("Locked") == true
	local toward = turn == 0 and door.swing ~= nil and door.swing ~= Layout.away(door.hinge, root.Position)
	local material = model:GetAttribute("Material") :: Layout.Material
	local takes = if locked and not Layout.gives(model)
		then nil
		else Layout.kicks(material, locked, toward, door.lock)
	door.took += 1
	if takes == nil or door.took < takes then
		count(model, "Kicks")
		heard(door, character, "kick")
		return
	end
	if locked or toward then
		model:SetAttribute("Broken", true)
	end
	if locked then
		model:SetAttribute("Locked", false)
		letEnemies(door.leaf)
	end
	burst(door, root.Position, character)
	heard(door, character, "burst")
end

local function kick(player: Player, door: Door, character: Model, root: BasePart)
	if
		character:GetAttribute("Prone")
		or character:GetAttribute("HurtNoSprint") -- not with a broken leg
		or math.abs(door.model:GetAttribute("Turn") :: number) >= ASIDE
		or Layout.far(door.leaf.CFrame, door.leaf.Size, root.Position) > Layout.KICK.REACH
		or not Hands.take(player, "kick", "kick")
	then
		return
	end
	count(character, "Kicks")
	task.delay(KickPose.LANDS, function()
		if player.Character == character and root.Parent and Health.alive(character) then
			land(door, character, root)
		end
	end)
	task.delay(KickPose.TIME - 0.1, function()
		Hands.free(player, "kick")
	end)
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
	local fits = door.model:GetAttribute("Key")
	local key = if person and type(fits) == "string" then Inventory.first(person, fits) else nil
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
	if door == nil or door.model:GetAttribute("Gate") or not root or not limit:allow(player, os.clock()) then
		return
	elseif not within(door, root) or (door.easing and how ~= "kick") or os.clock() < door.usableAt then
		return
	end
	if how == "kick" then
		kick(player, door, character :: Model, root)
		return
	elseif door.model:GetAttribute("Locked") and not unlock(player, door) then
		Net.event("DoorNo"):FireClient(player, door.model)
		heard(door, character :: Model, "key")
	elseif how == "ease" then
		heard(door, character :: Model, "eased")
		ease(door, player, root)
		return
	elseif math.abs(door.model:GetAttribute("Turn") :: number) >= ASIDE then
		turnTo(door, 0)
	else
		open(door, root.Position)
	end
	if not door.model:GetAttribute("Locked") and character then
		heard(door, character, "hand")
	end
end

-- An enemy walks this way: opens what isn't locked. With `kicks` it comes in
-- with the boot first. True when it did.
function Doors.push(position: Vector3, way: Vector3, kicks: Model?): boolean
	local kicked = false
	for _, door in near[square(position.X, position.Z)] or {} do
		local offset = door.leaf.CFrame.Position - position
		if
			offset.Magnitude < PUSH
			and offset:Dot(way) > 0
			and math.abs(door.model:GetAttribute("Turn") :: number) < ASIDE
			and not (door.model:GetAttribute("Locked") and (door.model:GetAttribute("Key") or door.model:GetAttribute(
				"Mains"
			)))
			and (door.easing or os.clock() >= door.usableAt)
		then
			door.easing = nil -- out of their hand
			door.model:SetAttribute("Locked", false) -- they know how it was barred
			if kicks then
				burst(door, position, kicks)
				count(kicks, "Kicks")
				kicked = true
			else
				open(door, position)
			end
		end
	end
	return kicked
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

-- Somebody opened this way out (Raid/Extracts): its leaves swing out, away from
-- `from`, and stay like that.
function Doors.gate(exit: string, from: Vector3)
	for _, door in doors do
		if door.model:GetAttribute("Gate") == exit and door.model:GetAttribute("Locked") then
			door.model:SetAttribute("Locked", false)
			turnTo(door, Layout.WIDE * Layout.away(door.hinge, from))
		end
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

-- A player opened, closed or kicked one.
function Doors.onUse(listener: (position: Vector3, by: Model, how: How) -> ())
	table.insert(listeners, listener)
end

-- One flew open. `hits` says how hard somebody at a place was hit by it, 0 to 1.
function Doors.onBurst(listener: (hits: (at: Vector3) -> number, middle: Vector3, by: Model) -> ())
	table.insert(bursts, listener)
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
