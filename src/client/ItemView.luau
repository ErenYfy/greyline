--!strict
-- An item other than a gun in the first-person hands, or lying about in the
-- world. Models are on the shelf Items, laid out in the item's own
-- space. It shows as soon as its model is here (client/Models).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local Models = require("./Models")
local Sleeves = require("./Sleeves")
local UsePose = require(ReplicatedStorage.Shared.View.UsePose)

export type ItemView = {
	place: (self: ItemView, at: CFrame) -> (),
	hide: (self: ItemView, part: string) -> (),
	show: (self: ItemView, pose: HandPose.Pose) -> (),
	use: (self: ItemView, pose: UsePose.Pose) -> (),
	size: (self: ItemView) -> Vector3,
	shape: (self: ItemView) -> UsePose.Shape,
	destroy: (self: ItemView) -> (),
}

type Hidden = {
	root: Model,
	parts: { BasePart },
	rest: { CFrame },
	arms: Sleeves.Sleeves?, -- only in the hands
	at: CFrame?, -- where it was put last
	off: { [string]: boolean }, -- pieces out of sight
	gone: boolean,
}

local ItemView = {}
ItemView.__index = ItemView

local AWAY = CFrame.new(0, -5000, 0)

local function make(id: string, size: number?): Hidden
	local self: Hidden = {
		root = Instance.new("Model"),
		parts = {},
		rest = {},
		arms = nil,
		at = nil,
		off = {},
		gone = false,
	}
	self.root.Name = id
	local times = size or 1
	local shelf = Models.shelf(id)
	Models.with({ `{shelf}/{id}` }, function()
		local source = Models.find(shelf, id)
		if source == nil or self.gone then
			return
		end
		local copy = source:Clone()
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.Size *= times
				part.CFrame = CFrame.new(part.Position * times) * part.CFrame.Rotation
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				table.insert(self.parts, part)
				table.insert(self.rest, part.CFrame)
				part.CFrame = if self.at then self.at * part.CFrame else AWAY
				if self.off[part.Name] then
					part.Transparency = 1
				end
			end
		end
		copy.Parent = self.root
	end)
	return self
end

-- For the world: no arms.
function ItemView.world(id: string): ItemView
	local self = make(id)
	self.root.Parent = workspace
	return (setmetatable(self, ItemView) :: any) :: ItemView
end

-- For the hands, with the arms that hold it. `size` is how many times as large as
-- it lies about, like the guns (Guns/Size).
function ItemView.held(id: string, size: number?): ItemView
	local self = make(id, size)
	self.arms = Sleeves.new(self.root)
	self.root.Parent = workspace.CurrentCamera
	return (setmetatable(self, ItemView) :: any) :: ItemView
end

function ItemView.place(self: any, at: CFrame)
	self.at = at
	for i, part in (self :: Hidden).parts do
		part.CFrame = at * self.rest[i]
	end
end

function ItemView.hide(self: any, name: string)
	self.off[name] = true
	for _, part in (self :: Hidden).parts do
		if part.Name == name then
			part.Transparency = 1
		end
	end
end

local function arm(arms: Sleeves.Sleeves, name: "Left" | "Right", side: any, hand: Vector3?, world: CFrame)
	arms:show(name, if hand then ArmPose.solve(side.shoulder, hand, side.pole) else nil, world)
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
		local off = if pose.loose then pose.loose[part.Name] else nil
		if off ~= nil then
			-- It came off, and turns around its own middle.
			part.CFrame = if off then world * off * me.rest[i].Rotation else AWAY
		else
			part.CFrame = world * pose.item * me.rest[i]
		end
	end
	if me.arms then
		arm(me.arms, "Left", HandPose.LEFT, pose.left, world)
		arm(me.arms, "Right", HandPose.RIGHT, pose.right, world)
	end
end

-- The same while it's being used up, eaten or set down.
function ItemView.use(self: any, pose: UsePose.Pose)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	local world = camera.CFrame
	local me = self :: Hidden
	for i, part in me.parts do
		local own = pose.pieces[part.Name]
		if own == false then
			part.CFrame = AWAY
		else
			part.CFrame = world * (own or pose.item) * me.rest[i]
		end
	end
	if me.arms then
		arm(me.arms, "Left", pose.from or HandPose.LEFT, pose.left, world)
		arm(me.arms, "Right", HandPose.RIGHT, pose.right, world)
	end
end

-- How big the item is, or a hand's width when there is no model yet.
function ItemView.size(self: any): Vector3
	return (self :: ItemView):shape().size
end

-- The same with the size and the middle of every mesh.
function ItemView.shape(self: any): UsePose.Shape
	local me = self :: Hidden
	local low, high = Vector3.one * 100, Vector3.one * -100
	local pieces = {}
	for i, part in me.parts do
		local at, half = me.rest[i].Position, part.Size / 2
		pieces[part.Name] = { middle = at, size = part.Size }
		low = low:Min(at - half) :: Vector3
		high = high:Max(at + half) :: Vector3
	end
	return { size = if #me.parts > 0 then high - low else Vector3.one * 0.3, pieces = pieces }
end

function ItemView.destroy(self: any)
	self.gone = true
	self.root:Destroy()
end

return ItemView
