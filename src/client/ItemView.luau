--!strict
-- An item other than a gun in the first-person hands, or lying about in the
-- world. Models are at ReplicatedStorage.Assets.Items.<id>, laid out in the
-- item's own space. A missing model is a warning, never a stand-in.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)

export type ItemView = {
	place: (self: ItemView, at: CFrame) -> (),
	hide: (self: ItemView, part: string) -> (),
	show: (self: ItemView, pose: HandPose.Pose) -> (),
	size: (self: ItemView) -> Vector3,
	destroy: (self: ItemView) -> (),
}

type Hidden = {
	root: Model,
	parts: { BasePart },
	rest: { CFrame },
	arms: { Part }, -- left upper, left fore, right upper, right fore
}

local ItemView = {}
ItemView.__index = ItemView

local AWAY = CFrame.new(0, -5000, 0)
local RING = "Item_Ring"

local function make(id: string): Hidden
	local self: Hidden = { root = Instance.new("Model"), parts = {}, rest = {}, arms = {} }
	self.root.Name = id
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local items = assets and assets:FindFirstChild("Items")
	local source = items and items:FindFirstChild(id)
	if source == nil then
		warn(`[Items] no model for {id} in ReplicatedStorage.Assets.Items`)
		return self
	end
	local copy = source:Clone()
	for _, part in copy:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			table.insert(self.parts, part)
			table.insert(self.rest, part.CFrame)
		end
	end
	copy.Parent = self.root
	return self
end

-- For the world: no arms.
function ItemView.world(id: string): ItemView
	local self = make(id)
	self.root.Parent = workspace
	return (setmetatable(self, ItemView) :: any) :: ItemView
end

-- For the hands. The sleeves take the colour the character's arms have.
function ItemView.held(id: string): ItemView
	local self = make(id)
	local character = Players.LocalPlayer.Character
	for i, name in { "LeftUpper", "LeftFore", "RightUpper", "RightFore" } do
		local block = Instance.new("Part")
		block.Name = name
		block.Anchored = true
		block.CanCollide = false
		block.CanQuery = false
		block.CanTouch = false
		block.Material = Enum.Material.Fabric
		local real = character
			and character:FindFirstChild(if i <= 2 then "LeftUpperArm" else "RightUpperArm")
		block.Color = if real and real:IsA("BasePart") then real.Color else Color3.fromRGB(86, 90, 66)
		block.CFrame = AWAY
		block.Parent = self.root
		self.arms[i] = block
	end
	self.root.Parent = workspace.CurrentCamera
	return (setmetatable(self, ItemView) :: any) :: ItemView
end

function ItemView.place(self: any, at: CFrame)
	for i, part in (self :: Hidden).parts do
		part.CFrame = at * self.rest[i]
	end
end

function ItemView.hide(self: any, name: string)
	for _, part in (self :: Hidden).parts do
		if part.Name == name then
			part.Transparency = 1
		end
	end
end

local function arm(blocks: { Part }, first: number, side: any, hand: Vector3?, world: CFrame)
	if hand == nil then
		blocks[first].CFrame, blocks[first + 1].CFrame = AWAY, AWAY
		return
	end
	local pose = ArmPose.solve(side.shoulder, hand, side.pole)
	for i, block in { pose.upper, pose.fore } do
		blocks[first + i - 1].Size = block.size
		blocks[first + i - 1].CFrame = world * block.cframe
	end
end

-- Draws one frame of a hand move in front of the camera.
function ItemView.show(self: any, pose: HandPose.Pose)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local world = camera.CFrame
	local me = self :: Hidden
	for i, part in me.parts do
		if part.Name == RING and not pose.ring then
			-- It hangs from the other hand now, turned around its own middle.
			part.CFrame = if pose.leftRing then world * pose.leftRing * me.rest[i].Rotation else AWAY
		else
			part.CFrame = world * pose.item * me.rest[i]
		end
	end
	arm(me.arms, 1, HandPose.LEFT, pose.left, world)
	arm(me.arms, 3, HandPose.RIGHT, pose.right, world)
end

-- How big the item is, or a hand's width when there is no model yet.
function ItemView.size(self: any): Vector3
	local me = self :: Hidden
	local low, high = Vector3.one * 100, Vector3.one * -100
	for i, part in me.parts do
		local at, half = me.rest[i].Position, part.Size / 2
		low = low:Min(at - half) :: Vector3
		high = high:Max(at + half) :: Vector3
	end
	return if #me.parts > 0 then high - low else Vector3.one * 0.3
end

function ItemView.destroy(self: any)
	self.root:Destroy()
end

return ItemView
