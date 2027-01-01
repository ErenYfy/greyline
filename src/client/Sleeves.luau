--!strict
-- The player's own arms in front of the camera: the plain R15 arm blocks with
-- the meshes of the uniform they wear on them, gloves too. Where each mesh goes
-- is worked out in Shared/View/Sleeve. The arm is slimmer than the soldier's, so
-- his meshes pull the cloth long; the shelf Sleeves has the same pieces drawn for
-- this arm. A uniform that has none there wears the soldier's own.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Models = require("./Models")
local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local Far = require(ReplicatedStorage.Shared.Wear.Far) :: { [string]: { [string]: string } }
local Pictures = require(ReplicatedStorage.Shared.Effects.Pictures)
local Shared = require(ReplicatedStorage.Shared.Models)
local Shapes = require(ReplicatedStorage.Shared.Wear.Shapes)
local Sleeve = require(ReplicatedStorage.Shared.View.Sleeve)
local Worn = require(ReplicatedStorage.Shared.Wear.Worn)

type Side = "Left" | "Right"
type Cloth = { part: MeshPart, turn: CFrame }
type Hidden = {
	parent: Instance,
	near: number, -- drawn this many times as big and as far from the eye
	blocks: { [string]: { [string]: Part } }, -- by side, then "upper" or "fore"
	cloth: { [string]: Cloth },
	worn: string?, -- what the character had on when the cloth was made
	uniform: string,
	leg: Part?, -- only once it was needed
	trousers: { [string]: Cloth },
	cut: string?, -- the uniform they are from
}

export type Sleeves = {
	show: (self: Sleeves, side: Side, arm: ArmPose.Arm?, world: CFrame) -> (),
	shin: (self: Sleeves, block: ArmPose.Block?, world: CFrame) -> (), -- the leg that's treated
	warm: (self: Sleeves, at: CFrame) -> boolean,
	destroy: (self: Sleeves) -> (),
}

local Sleeves = {}
Sleeves.__index = Sleeves

local AWAY = CFrame.new(0, -5000, 0)
local SPECK = 0.004 -- studs
local BARE = Color3.fromRGB(86, 90, 66)

local function still(part: BasePart, parent: Instance)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = AWAY
	part.Parent = parent
end

local function block(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Material = Enum.Material.SmoothPlastic -- Roblox's own cloth is black blotches up close
	-- The sleeve is open at its ends, and there one sees the block.
	local weave = Pictures.sheet("cloth_weave")
	for _, face in if weave then { Enum.NormalId.Front, Enum.NormalId.Back } else {} do
		local sheet = Instance.new("Texture")
		sheet.Face, sheet.Texture = face, weave :: string
		sheet.StudsPerTileU, sheet.StudsPerTileV = ArmPose.WIDTH, ArmPose.WIDTH
		sheet.Parent = part
	end
	still(part, parent)
	return part
end

function Sleeves.new(parent: Instance, near: number?): Sleeves
	local self: Hidden = {
		parent = parent,
		near = near or 1,
		blocks = {
			Left = { upper = block("LeftUpper", parent), fore = block("LeftFore", parent) },
			Right = { upper = block("RightUpper", parent), fore = block("RightFore", parent) },
		},
		cloth = {},
		worn = nil,
		uniform = "",
		leg = nil,
		trousers = {},
		cut = nil,
	}
	return (setmetatable(self, Sleeves) :: any) :: Sleeves
end

local function uniformOf(worn: string): string
	for _, id in Worn.read(worn) do
		local shape = Shapes.get(id)
		if shape and shape.kind == "uniform" then
			return id
		end
	end
	return ""
end

-- The trousers are needed all at once, for a kick or a wound: they and their
-- pictures are fetched as soon as the uniform is on.
local fetched: { [string]: boolean } = {}
local function legs(uniform: string)
	if fetched[uniform] then
		return
	end
	fetched[uniform] = true
	Models.with({ `Wear/{uniform}` }, function()
		local source = Models.find("Wear", uniform)
		local meshes = {}
		for _, mesh in if source then source:GetDescendants() else {} do
			if
				mesh:IsA("MeshPart")
				and string.find(mesh.Name, "^Left")
				and not string.find(mesh.Name, "Arm")
			then
				table.insert(meshes, mesh)
			end
		end
		task.spawn(function()
			ContentProvider:PreloadAsync(meshes)
		end)
	end)
end

-- Puts on what the character wears now.
local function dress(me: Hidden, character: Model?, worn: string)
	me.worn, me.uniform = worn, uniformOf(worn)
	for _, cloth in me.cloth do
		cloth.part:Destroy()
	end
	me.cloth = {}
	for side, blocks in me.blocks do
		-- Under the cloth and between its pieces the arm has the cloth's colour.
		for which, part in blocks do
			local name = if which == "upper" then "UpperArm" else "LowerArm"
			local cloth = if Far[me.uniform] then Far[me.uniform][side .. name] else nil
			local real = character and character:FindFirstChild(side .. name)
			part.Color = if cloth
				then Color3.fromHex(cloth)
				elseif real and real:IsA("BasePart") then real.Color
				else BARE
		end
	end
	if me.uniform == "" then
		return
	end
	legs(me.uniform)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local own = assets ~= nil and assets:GetAttribute(Shared.SLEEVES) == true
	local names = {
		if own and not Models.missing(`Sleeves/{me.uniform}`)
			then `Sleeves/{me.uniform}`
			else `Wear/{me.uniform}`,
	}
	if not Models.here(names) then
		Models.with(names, function()
			me.worn = nil -- dress again
		end)
		return
	end
	local way = string.split(names[1], "/")
	local source = Models.find(way[1], way[2])
	-- Without the model the arms stay plain.
	for _, mesh in if source then source:GetDescendants() else {} do
		if mesh:IsA("MeshPart") then
			local part = mesh:Clone()
			part.CastShadow = false -- the block already does
			if part.TextureID ~= "" and part:FindFirstChildOfClass("SurfaceAppearance") == nil then
				part.Material = Enum.Material.Fabric -- smooth plastic shines like foil, see Wear/Cloth
			end
			me.cloth[mesh.Name] = { part = part, turn = mesh.CFrame.Rotation }
			still(part, me.parent)
		end
	end
end

-- An arm keeps its length but for rounding, and a new size is work for Roblox.
local function put(part: BasePart, size: Vector3, at: CFrame)
	if not part.Size:FuzzyEq(size, 1e-3) then
		part.Size = size
	end
	part.CFrame = at
end

-- The same place in the view, nearer to the eye: something half as big and half as
-- far away looks the same, but nothing gets in front of it.
function Sleeves.closer(at: CFrame, near: number): CFrame
	return if near == 1 then at else at.Rotation + at.Position * near
end

-- Draws one arm this frame. No arm puts it out of sight.
function Sleeves.show(self: any, side: Side, arm: ArmPose.Arm?, world: CFrame)
	local me = self :: Hidden
	local character = Players.LocalPlayer.Character
	local worn = character and character:GetAttribute("Worn")
	if me.worn == nil or type(worn) == "string" and worn ~= me.worn then
		dress(me, character, if type(worn) == "string" then worn else "")
	end
	for _, which: "upper" | "fore" in { "upper" :: "upper", "fore" :: "fore" } do
		local at: ArmPose.Block = { cframe = CFrame.identity, size = Vector3.one }
		if arm then
			at = if which == "upper" then arm.upper else arm.fore
		end
		local base = if arm then world else AWAY
		put(me.blocks[side][which], at.size * me.near, base * Sleeves.closer(at.cframe, me.near))
		for _, piece in Sleeve.solve(me.uniform, side, which, at) do
			local cloth = me.cloth[piece.name]
			if cloth then
				put(
					cloth.part,
					piece.size * me.near,
					base * Sleeves.closer(piece.cframe, me.near) * cloth.turn
				)
			end
		end
	end
end

-- The soldier's own trouser leg and boot. The slim meshes on the shelf Sleeves
-- are only arms.
local function trousers(me: Hidden)
	me.cut = me.uniform
	for _, cloth in me.trousers do
		cloth.part:Destroy()
	end
	me.trousers = {}
	local far = Far[me.uniform]
	if me.leg then
		me.leg.Color = if far then Color3.fromHex(far.LeftLowerLeg) else BARE
	end
	if me.uniform == "" then
		return
	end
	local name = `Wear/{me.uniform}`
	if not Models.here({ name }) then
		Models.with({ name }, function()
			me.cut = nil -- again
		end)
		return
	end
	local source = Models.find("Wear", me.uniform)
	for _, mesh in if source then source:GetDescendants() else {} do
		if mesh:IsA("MeshPart") and string.find(mesh.Name, "^Left") and not string.find(mesh.Name, "Arm") then
			local part = mesh:Clone()
			part.CastShadow = false
			me.trousers[mesh.Name] = { part = part, turn = mesh.CFrame.Rotation }
			still(part, me.parent)
		end
	end
end

-- Draws the shin this frame, or puts it out of sight. After `show`, which knows
-- what is worn.
function Sleeves.shin(self: any, at: ArmPose.Block?, world: CFrame)
	local me = self :: Hidden
	if at == nil then
		if me.leg then
			me.leg.CFrame = AWAY
		end
		for _, cloth in me.trousers do
			cloth.part.CFrame = AWAY
		end
		return
	end
	local leg = me.leg or block("LeftShin", me.parent)
	me.leg = leg
	if me.cut ~= me.uniform then
		trousers(me)
	end
	put(leg, at.size, world * at.cframe)
	for _, piece in Sleeve.solve(me.uniform, "Left", "shin", at) do
		local cloth = me.trousers[piece.name]
		if cloth then
			put(cloth.part, piece.size, world * piece.cframe * cloth.turn)
		end
	end
end

-- Roblox reads the pictures on trousers and boot only once they are drawn, and the
-- very first kick would be a plain block: so they are drawn once before, as a speck.
-- False while they aren't here yet.
function Sleeves.warm(self: any, at: CFrame): boolean
	local me = self :: Hidden
	if me.cut ~= me.uniform then
		trousers(me)
	end
	for _, cloth in me.trousers do
		put(cloth.part, Vector3.one * SPECK, at)
	end
	return next(me.trousers) ~= nil
end

function Sleeves.destroy(self: any)
	local me = self :: Hidden
	if me.leg then
		me.leg:Destroy()
	end
	for _, cloth in me.trousers do
		cloth.part:Destroy()
	end
	for _, blocks in me.blocks do
		for _, part in blocks do
			part:Destroy()
		end
	end
	for _, cloth in me.cloth do
		cloth.part:Destroy()
	end
end

return Sleeves
