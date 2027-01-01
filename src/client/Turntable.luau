--!strict
-- One item that can be turned and looked at from close by, with everything that
-- is fitted to it. It is there as soon as its models are (client/Models).
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Shown = require(ReplicatedStorage.Shared.Inventory.Shown)

export type Turntable = {
	show: (self: Turntable, item: Items.Item?) -> (),
	ready: (self: Turntable) -> boolean,
	place: (self: Turntable, x: number, y: number, w: number, h: number) -> (),
	face: (self: Turntable) -> (),
	turn: (self: Turntable, by: Vector2) -> (),
	near: (self: Turntable, pixels: number) -> (),
	follow: (self: Turntable, dt: number) -> (),
}

local Turntable = {}
Turntable.__index = Turntable

local FIELD = 24
local EDGE = 0.86 -- share of the window it may fill
local TURN = 0.45 -- degrees for one pixel
local LIMIT = 85
local FOLLOW = 14 -- how fast it comes after the hand
local NEAR, FAR = 0.45, 1.25
-- Its surfaces come once it is drawn. Until then it is as good as clear, and its picture
-- stands there instead.
local CLEAR = 0.99
local SETTLE, LATE = 0.3, 3 -- seconds after all was fetched; and at most

function Turntable.new(parent: Instance): Turntable
	local frame = Instance.new("ViewportFrame")
	frame.BackgroundTransparency = 1
	frame.Ambient = Color3.fromRGB(128, 132, 136)
	frame.LightColor = Color3.fromRGB(255, 244, 226)
	frame.Visible = false
	local camera = Instance.new("Camera")
	camera.FieldOfView = FIELD
	camera.Parent = frame
	frame.CurrentCamera = camera
	frame.Parent = parent
	local self: any = {
		frame = frame,
		camera = camera,
		key = "",
		model = nil,
		middle = Vector3.zero,
		size = Vector3.one,
		yaw = 0,
		pitch = 0,
		toYaw = 0,
		toPitch = 0,
		close = 1,
		builtAt = 0,
		cameAt = nil,
	}
	return (setmetatable(self, Turntable) :: any) :: Turntable
end

-- What has to be here for it, and what tells it from another.
local function names(item: Items.Item): { string }
	if Gunsmith.moddable(item.id) then
		return Pieces.needs(item.id, item)
	end
	return { `{Models.shelf(item.id)}/{item.id}` }
end

local function build(self: any, item: Items.Item)
	local model = Instance.new("Model")
	if Gunsmith.moddable(item.id) then
		local empty = Shown.empty(item)
		for _, piece in Pieces.of(Models.find, item.id, item) do
			if empty and piece.name == "Magazine" then
				continue
			end
			local part = piece.part:Clone()
			part.Anchored = true
			part.CFrame = piece.rest
			part.Parent = model
		end
	else
		local source = Models.find(Models.shelf(item.id), item.id)
		if source then
			source:Clone().Parent = model
		end
	end
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	local any = false
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			any = true
			local half = part.Size / 2
			for _, corner in
				{
					Vector3.new(1, 1, 1),
					Vector3.new(1, 1, -1),
					Vector3.new(1, -1, 1),
					Vector3.new(1, -1, -1),
					Vector3.new(-1, 1, 1),
					Vector3.new(-1, 1, -1),
					Vector3.new(-1, -1, 1),
					Vector3.new(-1, -1, -1),
				}
			do
				local at = part.CFrame * (corner * half)
				low, high = low:Min(at), high:Max(at)
			end
		end
	end
	if not any then
		model:Destroy()
		return
	end
	self.middle, self.size = (low + high) / 2, high - low
	model.Parent = self.frame
	self.model, self.builtAt, self.cameAt = model, os.clock(), nil
	task.spawn(function()
		ContentProvider:PreloadAsync(model:GetDescendants())
		if self.model == model then
			self.cameAt = os.clock()
		end
	end)
end

-- Nil puts it away. May be called every frame.
function Turntable.show(self: any, item: Items.Item?)
	local need = if item then names(item) else {}
	local key = if item then `{item.uid} {table.concat(need, " ")} {Shown.of(item) or ""}` else ""
	if key == self.key then
		return
	end
	self.key = key
	if self.model then
		self.model:Destroy()
		self.model = nil
	end
	self.frame.Visible = false
	if item then
		self.id = item.id
		Models.with(need, function()
			if self.key == key and self.model == nil then
				build(self, item)
				self:face()
				self.frame.Visible = self.model ~= nil
			end
		end)
	end
end

-- Whether all of it can be seen.
function Turntable.ready(self: any): boolean
	local now = os.clock()
	return self.model ~= nil and (now - (self.cameAt or now) > SETTLE or now - self.builtAt > LATE)
end

function Turntable.place(self: any, x: number, y: number, w: number, h: number)
	self.frame.Position = UDim2.fromOffset(x, y)
	self.frame.Size = UDim2.fromOffset(w, h)
end

-- Back to the side it is known by: guns from the left with the muzzle to the
-- right, what is worn from the front, the rest a little from above.
function Turntable.face(self: any)
	local id: string? = self.id
	local shelf = if id then Models.shelf(id) else "Items"
	if shelf == "Guns" or shelf == "GunParts" then
		self.toYaw, self.toPitch = 90, 4
	elseif shelf == "Wear" then
		self.toYaw, self.toPitch = 160, 6
	else
		self.toYaw, self.toPitch = 155, 26
	end
	self.yaw, self.pitch, self.close = self.toYaw, self.toPitch, 1
end

function Turntable.turn(self: any, by: Vector2)
	self.toYaw -= by.X * TURN
	self.toPitch = math.clamp(self.toPitch + by.Y * TURN, -LIMIT, LIMIT)
end

-- One step of the wheel, away from you is closer.
function Turntable.near(self: any, pixels: number)
	self.close = math.clamp(self.close * (if pixels > 0 then 1.1 else 1 / 1.1), NEAR, FAR)
end

function Turntable.follow(self: any, dt: number)
	if self.model == nil then
		return
	end
	self.frame.ImageTransparency = if self:ready() then 0 else CLEAR
	local share = 1 - math.exp(-FOLLOW * dt)
	self.yaw += (self.toYaw - self.yaw) * share
	self.pitch += (self.toPitch - self.pitch) * share
	local box: Vector2 = self.frame.AbsoluteSize
	local size: Vector3 = self.size
	local slope = math.tan(math.rad(FIELD / 2)) * EDGE
	local across = slope * box.X / math.max(1, box.Y)
	local turned = CFrame.Angles(0, math.rad(self.yaw), 0) * CFrame.Angles(math.rad(-self.pitch), 0, 0)
	-- As near as it can be seen from the side with nothing cut off, and further
	-- away where a corner that points at you would be.
	local far = math.max(size.Y / slope, math.sqrt(size.X ^ 2 + size.Z ^ 2) / across) / 2
	for i = 0, 7 do
		local corner = turned:PointToObjectSpace(
			Vector3.new((i % 2 - 0.5) * size.X, (i // 2 % 2 - 0.5) * size.Y, (i // 4 - 0.5) * size.Z)
		)
		far = math.max(far, corner.Z + math.max(math.abs(corner.Y) / slope, math.abs(corner.X) / across))
	end
	local camera: Camera = self.camera
	camera.CFrame = CFrame.new(self.middle) * turned * CFrame.new(0, 0, far * self.close)
	-- The light stays with you: from above, over the left shoulder.
	self.frame.LightDirection = turned:VectorToWorldSpace(Vector3.new(0.5, -0.8, -0.7))
end

return Turntable
