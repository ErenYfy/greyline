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
	shine: (self: ItemView, part: string, colour: Color3) -> (),
	show: (self: ItemView, pose: HandPose.Pose, world: CFrame) -> (),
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
	near: number, -- drawn this many times as big and as far from the eye
	at: CFrame?, -- where it was put last
	off: { [string]: boolean }, -- pieces out of sight
	shines: { [string]: Color3 }, -- pieces that glow by themselves
	bits: { Part }, -- cloth, thread and pills
	gone: boolean,
}

local ItemView = {}
ItemView.__index = ItemView

local AWAY = CFrame.new(0, -5000, 0)
local ON_END = CFrame.Angles(0, 0, math.pi / 2)
-- Things in the hands are lit from all sides, and white ones glowed.
local DULL = Color3.fromRGB(228, 227, 224)
local CLOTH: { [Using.Cloth]: Color3 } = {
	gauze = Color3.fromRGB(226, 222, 212),
	olive = Color3.fromRGB(122, 120, 90),
	elastic = Color3.fromRGB(206, 174, 142),
	foam = Color3.fromRGB(206, 108, 48),
	black = Color3.fromRGB(38, 38, 42),
	tan = Color3.fromRGB(158, 130, 88),
	red = Color3.fromRGB(196, 50, 40),
	thread = Color3.fromRGB(28, 28, 34),
	steel = Color3.fromRGB(150, 153, 156),
	stew = Color3.fromRGB(84, 50, 32),
	fish = Color3.fromRGB(150, 112, 62),
	oat = Color3.fromRGB(128, 88, 48),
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

-- The long folds of the weave at full strength made bandages look like planks (Studio).
local FAINT: { [Using.Cloth]: number } = { elastic = 0.6, olive = 0.55, gauze = 0.35 }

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
		cloth.Transparency = FAINT[kind] or 0
	end
end

local function glow(part: BasePart, colour: Color3)
	local coat = part:FindFirstChildOfClass("SurfaceAppearance")
	if coat then
		coat:Destroy()
	end
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	part.Material, part.Color, part.CastShadow = Enum.Material.Neon, colour, false
end

local function make(id: string, near: number?, size: number?): Hidden
	local self: Hidden = {
		root = Instance.new("Model"),
		parts = {},
		rest = {},
		arms = nil,
		near = near or 1,
		at = nil,
		off = {},
		shines = {},
		bits = {},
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
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				table.insert(self.parts, part)
				local rest = CFrame.new(part.Position * times) * part.CFrame.Rotation
				table.insert(self.rest, Sleeves.closer(rest, self.near))
				if self.near * times ~= 1 then
					part.Size *= self.near * times
				end
				part.CFrame = if self.at then self.at * self.rest[#self.rest] else AWAY
				if self.off[part.Name] then
					part.Transparency = 1
				end
			elseif part:IsA("SurfaceAppearance") then
				part.Color = DULL
			end
		end
		for _, part in self.parts do
			if self.shines[part.Name] then
				glow(part, self.shines[part.Name])
			end
		end
		copy.Parent = self.root
	end)
	return self
end

-- For the world: no arms. `size` as below, for what comes out of a bag in the hands.
function ItemView.world(id: string, size: number?): ItemView
	local self = make(id, nil, size)
	self.root.Parent = workspace
	return (setmetatable(self, ItemView) :: any) :: ItemView
end

-- For the hands, with the arms that hold it. With `near` below 1 it is drawn closer
-- to the eye and smaller, which looks the same: what somebody right in front holds
-- can't cover it. Only for `show`. `size` is how many times as large as it lies
-- about, like the guns (Guns/Size).
function ItemView.held(id: string, near: number?, size: number?): ItemView
	local self = make(id, near, size)
	self.arms = Sleeves.new(self.root, near)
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

-- One piece glows from now on, like the tube of a light stick.
function ItemView.shine(self: any, name: string, colour: Color3)
	local me = self :: Hidden
	me.shines[name] = colour
	for _, part in me.parts do
		if part.Name == name then
			glow(part, colour)
		end
	end
end

local function arm(arms: Sleeves.Sleeves, name: "Left" | "Right", side: any, hand: Vector3?, world: CFrame)
	arms:show(name, if hand then ArmPose.solve(side.shoulder, hand, side.pole) else nil, world)
end

-- Draws one frame of a throw or a swing. `world` is where the head is, with the
-- sway of the arms.
function ItemView.show(self: any, pose: HandPose.Pose, world: CFrame)
	local me = self :: Hidden
	local item = Sleeves.closer(pose.item, me.near)
	if me.near ~= 1 then
		local eye = workspace.CurrentCamera.CFrame
		world = eye * Sleeves.closer(eye:ToObjectSpace(world), me.near)
	end
	for i, part in me.parts do
		local off = if pose.loose then pose.loose[part.Name] else nil
		if off ~= nil then
			-- It came off, and turns around its own middle.
			part.CFrame = if off then world * Sleeves.closer(off, me.near) * me.rest[i].Rotation else AWAY
		else
			part.CFrame = world * item * me.rest[i]
		end
	end
	if me.arms then
		arm(me.arms, "Left", HandPose.LEFT, pose.left, world)
		arm(me.arms, "Right", HandPose.RIGHT, pose.right, world)
	end
end

-- The same while it's being used up, eaten or set down.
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
		me.arms:shin(pose.leg, world)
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
		-- A cylinder stands along its X.
		local size = if bit.round then Vector3.new(bit.size.Y, bit.size.X, bit.size.Z) else bit.size
		local new = part:GetAttribute("Cloth") ~= bit.kind
		if new or not part.Size:FuzzyEq(size, 1e-3) then
			part.Shape = if bit.round then Enum.PartType.Cylinder else Enum.PartType.Block
			part.Size = size
			part:SetAttribute("Cloth", bit.kind)
			weave(part, bit.kind)
		end
		part.CFrame = world * bit.at * (if bit.round then ON_END else CFrame.identity)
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
