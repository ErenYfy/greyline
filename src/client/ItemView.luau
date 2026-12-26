--!strict
-- An item other than a gun in the first-person hands, or lying about in the
-- world. Models are on the shelf Items, laid out in the item's own
-- space. It shows as soon as its model is here (client/Models).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local HandPose = require(ReplicatedStorage.Shared.View.HandPose)
local Models = require("./Models")
local Sleeves = require("./Sleeves")
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local UsePose = require(ReplicatedStorage.Shared.View.UsePose)
local Using = require(ReplicatedStorage.Shared.Health.Using)

export type ItemView = {
	place: (self: ItemView, at: CFrame) -> (),
	hide: (self: ItemView, part: string) -> (),
	show: (self: ItemView, pose: HandPose.Pose) -> (),
	use: (self: ItemView, pose: UsePose.Pose, world: CFrame) -> (),
	cover: (self: ItemView, bits: { UsePose.Bit }, world: CFrame) -> (),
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
	bits: { Part }, -- cloth, thread and pills
	gone: boolean,
}

local ItemView = {}
ItemView.__index = ItemView

local AWAY = CFrame.new(0, -5000, 0)
-- Things in the hands are lit from all sides, and white ones glowed.
local DULL = Color3.fromRGB(228, 227, 224)
local CLOTH: { [Using.Cloth]: Color3 } = {
	gauze = Color3.fromRGB(226, 222, 212),
	olive = Color3.fromRGB(116, 116, 84),
	elastic = Color3.fromRGB(196, 150, 126),
	foam = Color3.fromRGB(206, 108, 48),
	black = Color3.fromRGB(38, 38, 42),
	tan = Color3.fromRGB(158, 130, 88),
	red = Color3.fromRGB(196, 50, 40),
	thread = Color3.fromRGB(28, 28, 34),
	tablet = Color3.fromRGB(236, 236, 230),
	coated = Color3.fromRGB(196, 80, 104),
}

local WEAVE: { [Using.Cloth]: string } = {
	gauze = "cloth_weave",
	olive = "cloth_weave",
	elastic = "cloth_weave",
	foam = "cloth_foam",
	black = "cloth_web",
	tan = "cloth_web",
	red = "cloth_web",
}

-- Its weave on the side that lies outwards, and underneath for what hangs loose.
local function weave(part: Part, kind: Using.Cloth)
	local name = WEAVE[kind]
	local id = if name then Pictures.sheet(name) else nil
	for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local sheet = part:FindFirstChild(face.Name) :: Texture?
		if id == nil then
			if sheet then
				sheet:Destroy()
			end
			continue
		end
		if sheet == nil then
			local new = Instance.new("Texture")
			new.Name, new.Face = face.Name, face
			new.Parent = part
			sheet = new
		end
		local cloth = sheet :: Texture
		cloth.Texture = id
		cloth.StudsPerTileU = Pictures.sheets[name]
		cloth.StudsPerTileV = part.Size.Z
	end
end

local function make(id: string): Hidden
	local self: Hidden = {
		root = Instance.new("Model"),
		parts = {},
		rest = {},
		arms = nil,
		at = nil,
		off = {},
		bits = {},
		gone = false,
	}
	self.root.Name = id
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
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				table.insert(self.parts, part)
				table.insert(self.rest, part.CFrame)
				part.CFrame = if self.at then self.at * part.CFrame else AWAY
				if self.off[part.Name] then
					part.Transparency = 1
				end
			elseif part:IsA("SurfaceAppearance") then
				part.Color = DULL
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

-- For the hands, with the arms that hold it.
function ItemView.held(id: string): ItemView
	local self = make(id)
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
-- `world` is where the head is, with the sway of the arms.
function ItemView.use(self: any, pose: UsePose.Pose, world: CFrame)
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
		arm(me.arms, "Right", pose.fromRight or HandPose.RIGHT, pose.right, world)
	end
	(self :: ItemView):cover(pose.bits or {}, world)
end

-- Bits of cloth it has given up so far, in front of the camera.
function ItemView.cover(self: any, bits: { UsePose.Bit }, world: CFrame)
	local me = self :: Hidden
	for i, bit in bits do
		local part = me.bits[i]
		if part == nil then
			part = Instance.new("Part")
			part.Name = "Bit"
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.CastShadow = false
			part.Material = Enum.Material.SmoothPlastic -- Roblox's own cloth is dark blotches up close
			part.Parent = me.root
			me.bits[i] = part
		end
		part.Color = Color3.new():Lerp(CLOTH[bit.kind], 0.92 * (bit.shade or 1))
		local new = part:GetAttribute("Cloth") ~= bit.kind
		if new or not part.Size:FuzzyEq(bit.size, 1e-3) then
			part.Size = bit.size
			part:SetAttribute("Cloth", bit.kind)
			weave(part, bit.kind)
		end
		part.CFrame = world * bit.at
	end
	for i = #bits + 1, #me.bits do
		me.bits[i].CFrame = AWAY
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
