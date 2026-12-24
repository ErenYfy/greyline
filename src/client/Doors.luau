--!strict
-- Swings the doors you see, and offers to open the one you look at.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FreeHand = require("./FreeHand")
local Interact = require("./Interact")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Layout = require(ReplicatedStorage.Shared.Map.Doors)
local Net = require(ReplicatedStorage.Shared.Net)

local Doors = {}

local CONE = math.cos(math.rad(32))
local REACH = Layout.REACH - 1

local shown: { [Model]: number } = {} -- degrees each one stands at now
local NEW = math.huge -- one that just arrived, standing who knows how

local function step(dt: number)
	local most = Layout.WIDE / Layout.TIME * dt
	for model, turn in shown do
		local goal, hinge = model:GetAttribute("Turn"), model:GetAttribute("Hinge")
		local look = model:FindFirstChild("Look")
		if type(goal) == "number" and typeof(hinge) == "CFrame" and goal ~= turn and look then
			local now = if turn == NEW then goal else turn + math.clamp(goal - turn, -most, most)
			shown[model] = now;
			(look :: Model):PivotTo(Layout.at(hinge, now))
		end
	end
end

local function add(thing: Instance)
	if thing:IsA("Model") then
		shown[thing] = NEW
	end
end

-- The key they have for a locked door.
local function keyFor(model: Model): string?
	local key, person = model:GetAttribute("Key"), InventoryClient.person()
	local shut = model:GetAttribute("Locked") and not model:GetAttribute("Open")
	return if shut and type(key) == "string" and person and Inventory.first(person, key) then key else nil
end

local function words(model: Model): string
	if model:GetAttribute("Open") then
		return "[F]  Close"
	elseif not model:GetAttribute("Locked") then
		return "[F]  Open"
	end
	local key = keyFor(model)
	if key then
		local def = Items.get(key)
		return `[F]  Unlock with {if def then def.name else "the key"}`
	end
	return "Locked"
end

-- The left hand goes to the side away from the hinge. A key turns first.
local function open(door: Model)
	local function ask()
		Net.event("DoorUse"):FireServer(door)
	end
	local leaf = door:FindFirstChild("Leaf") :: BasePart?
	local hinge = door:GetAttribute("Hinge")
	if leaf == nil or typeof(hinge) ~= "CFrame" then
		ask()
		return
	end
	local middle = leaf.Position
	local out = Vector3.new(middle.X - hinge.X, 0, middle.Z - hinge.Z)
	local handle = middle + out * 0.75 - Vector3.new(0, 0.3, 0)
	local key = keyFor(door)
	if FreeHand.kind() == "unlock" then
		return -- the key is in it already
	elseif key then
		FreeHand.reach("unlock", handle, key, ask)
	else
		local locked = door:GetAttribute("Locked") and not door:GetAttribute("Open")
		FreeHand.reach(if locked then "try" else "push", handle)
		ask()
	end
end

local function offer(): Interact.Offer?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local view = workspace.CurrentCamera.CFrame
	if root == nil then
		return nil
	end
	local best: Model?, bestDot = nil, CONE
	for model in shown do
		local leaf = model:FindFirstChild("Leaf") :: BasePart?
		if leaf and (leaf.Position - root.Position).Magnitude <= REACH then
			local dot = (leaf.Position - view.Position).Unit:Dot(view.LookVector)
			if dot > bestDot then
				best, bestDot = model, dot
			end
		end
	end
	if best == nil then
		return nil
	end
	local door = best
	return {
		text = words(door),
		use = function()
			open(door)
		end,
	}
end

function Doors.start()
	for _, thing in CollectionService:GetTagged("Door") do
		add(thing)
	end
	CollectionService:GetInstanceAddedSignal("Door"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Door"):Connect(function(thing)
		shown[thing :: Model] = nil
	end)
	RunService.RenderStepped:Connect(step)
	Interact.onOffer(offer)
end

return Doors
