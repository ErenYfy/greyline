--!strict
-- First-person weapon: the gun (GunModel: art asset or procedural stand-in,
-- with mods) plus blocky arms in the operator's colours that reach for the
-- grips with two-bone IK (both hands on the grip for pistols).
-- WeaponController decides where the gun sits (camera space) every frame; this
-- module poses every part in one BulkMoveTo call.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunFeel = require(ReplicatedStorage.Shared.GunFeel)
local GunModel = require(ReplicatedStorage.Client.GunModel)
local HoldTune = require(ReplicatedStorage.Shared.HoldTune)
local Wear = require(ReplicatedStorage.Shared.Wear)
local WeaponHold = require(ReplicatedStorage.Shared.WeaponHold)
local ViewmodelBench = require(script.Parent.ViewmodelBench)
local WearMesh = require(ReplicatedStorage.Shared.WearMesh)

export type MoveKind = "Slide" | "Bolt" | "Pump"

-- Per-frame animation layer (WeaponAnims), all in handle space.
export type Overlay = {
	parts: { [number]: CFrame }?, -- part index -> CFrame replacing its rest offset
	hidden: { [number]: boolean }?, -- part indices not drawn this frame
	leftHand: CFrame?, -- where the support hand goes instead of the left grip
	rightHand: CFrame?, -- where the firing hand goes instead of the grip
}

export type Viewmodel = {
	gun: GunModel.Gun,
	-- The weapon's hold (WeaponHold): low carry while moving, etc.
	hold: WeaponHold.Hold,
	-- Camera-space pose of the handle when firing from the hip.
	hip: CFrame,
	-- Camera-space pose of the handle when aiming (sight on the screen centre).
	ads: CFrame,
	-- `zoom` (>= 1): the gun slides out along the line to its sight by this
	-- factor, so the sight keeps its on-screen size while the FOV narrows.
	render: (
		self: Viewmodel,
		camera: CFrame,
		handle: CFrame,
		visible: boolean,
		zoom: number?,
		overlay: Overlay?
	) -> (),
	-- Handle-space rest points of the firing and support hands (animations
	-- blend away from and back to these).
	rightRest: CFrame,
	leftRest: CFrame,
	muzzle: (self: Viewmodel) -> CFrame,
	cycle: (self: Viewmodel, kind: MoveKind, seconds: number) -> (),
	setLight: (self: Viewmodel, on: boolean) -> (),
	setLaser: (self: Viewmodel, on: boolean) -> (),
	destroy: (self: Viewmodel) -> (),
}

-- Bare arms with no gun, posed by hand targets (item use, UseAnims).
export type Arms = {
	model: Model,
	-- Hands at camera-space positions, each turned by its twist about the
	-- forearm. Returns the world frames of the right and left hand (fingers
	-- along -Z, back of the hand +Y) for props to ride on.
	render: (
		self: Arms,
		camera: CFrame,
		right: Vector3,
		left: Vector3,
		rightTwist: CFrame,
		leftTwist: CFrame,
		visible: boolean
	) -> (CFrame, CFrame),
	destroy: (self: Arms) -> (),
}

local Viewmodel = {}

-- 0-1: how far the gun is lowered out of view while the hands are busy with
-- an item (UseAnims sets it; WeaponController holds fire and aim while > 0).
local lowered = 0

function Viewmodel.setLowered(amount: number)
	lowered = math.clamp(amount, 0, 1)
end

function Viewmodel.isLowered(): boolean
	return lowered > 0
end

-- Holds (hip pose, eye relief, two-handed grip, low carry) live in
-- WeaponHold: six guns tuned in Studio, the rest derived from them.
local function poseCFrame(p: WeaponHold.Pose): CFrame
	return CFrame.new(p.x, p.y, p.z) * CFrame.Angles(math.rad(p.pitch), math.rad(p.yaw), math.rad(p.roll))
end
Viewmodel.poseCFrame = poseCFrame

local function offsetCFrame(o: WeaponHold.Offset): CFrame
	return CFrame.new(o.x, o.y, o.z)
end

local function twoHandGrip(itemId: string): CFrame?
	local o = WeaponHold.resolve(itemId).twoHand
	if o == nil then
		return nil
	end
	return CFrame.new(HoldTune.vector("twoHand", Vector3.new(o.x, o.y, o.z)))
end

local MOVE_DISTANCE: { [MoveKind]: number } = { Slide = 0.12, Bolt = 0.32, Pump = 0.3 }

-- Arms: shoulders in camera space, bone lengths in studs.
-- The support arm comes in from the bottom-left corner along the handguard.
-- The support shoulder sits low and well forward (BRM5 hip frame): the arm
-- rises almost straight up from the bottom edge to the handguard and stays
-- small, instead of a big block lying across the lower left of the screen.
local SHOULDER_R = Vector3.new(0.8, -1.3, 0.2)
local SHOULDER_L = Vector3.new(-0.05, -2.0, -0.5)
local ADS_SHOULDER_L = Vector3.new(-0.8, -1.7, -0.9)
local ADS_SHOULDER_R = Vector3.new(0.25, -1.7, 0.3)
-- Iron sights: the eye sits lower on the gun and nearer the support hand, so
-- the arm comes up from below instead of lying across the left of the view.
local ADS_SHOULDER_L_IRON = Vector3.new(-0.5, -2.5, -0.6)
-- Aiming: the support hand clamps the side of the handguard, up beside the optic.
local ADS_HAND_ON_HANDGUARD = Vector3.new(-0.24, -0.02, -0.05)
-- Handguns are held out at arm's length: both arms rise from low and forward
-- and converge on the grip, so only the forearm ends show below the slide
-- instead of the arms filling the bottom of the screen.
local PISTOL_SHOULDER_R = Vector3.new(1.1, -1.2, 0.3)
local PISTOL_SHOULDER_L = Vector3.new(-0.35, -0.9, 0.6)
local UPPER = 0.95
local LOWER = 0.9
-- The hand is just the end of the arm, as on the character (R15 hand =
-- forearm cross-section, 0.3 of the forearm's length), carrying straight on
-- from the forearm. These points (relative to the grip points: -Z towards the
-- muzzle, +Y up) are where the middle of that end block sits.
local HAND = 0.26
-- First-person arms are a little slimmer than the character's (Eren
-- 2026-12-20: smaller hands in our view only, the body stays as it is).
local ARM_W = 0.36
local HAND_ON_GRIP = Vector3.new(0, -0.1, 0.04)
-- At the hip the support hand sits beside the front of the receiver, close
-- to the eye, so the forearm reads as one big block rising from the bottom
-- edge (BRM5 overlay).
local HAND_ON_HANDGUARD = Vector3.new(-0.12, 0, 0.25)
-- Handguns: both hands low on the short grip so the slide stays in view;
-- the support hand sits just left of the firing hand.
local PISTOL_REST = Vector3.new(15, 10, 0) -- pitch, yaw, roll in degrees
local PISTOL_HAND_ON_GRIP = Vector3.new(0.1, -0.05, -0.05)
local HAND_ON_FIRING_HAND = Vector3.new(-0.2, -0.03, -0.1)
-- Elbows bend down and out (handguns: out to the sides, never back towards
-- the camera). Camera-space directions the elbows lean to.
local POLE_R = Vector3.new(0.5, -1, 0.3)
local POLE_L = Vector3.new(-0.7, -1, 0.1)
local PISTOL_POLE_R = Vector3.new(1, -0.5, 0)
local PISTOL_POLE_L = Vector3.new(-0.3, -1, 0)
-- Which way each forearm's top face turns (camera space); zero = it follows
-- the upper arm's twist.
local ARM_UP_R = Vector3.zero
local ARM_UP_L = Vector3.zero
local ADS_ARM_UP_L = Vector3.zero
local PISTOL_ARM_UP_R = Vector3.new(0, 0.4, 1)
local PISTOL_ARM_UP_L = Vector3.new(0, 0.4, 1)

-- Aiming: gun parts whose middle is nearer the eye than this are hidden (the
-- stock end would otherwise lie across the bottom of the view); 0 = off.
local ADS_CLIP = 0
-- Aiming with the eye right behind a 1x sight: these parts lie across the
-- bottom of the view at the eye and are hidden.
local ADS_HIDE: { [string]: boolean } = { ChargingHandle = true }
local ADS_HIDE_EYE = 0.55

-- Studio hold tuning (HoldTune): the numbers above can be replaced while a
-- play test runs; they are read again whenever a viewmodel is built.
local DEFAULT = {
	SHOULDER_R = SHOULDER_R,
	SHOULDER_L = SHOULDER_L,
	ADS_SHOULDER_L = ADS_SHOULDER_L,
	ADS_SHOULDER_R = ADS_SHOULDER_R,
	ADS_SHOULDER_L_IRON = ADS_SHOULDER_L_IRON,
	ADS_HAND_ON_HANDGUARD = ADS_HAND_ON_HANDGUARD,
	PISTOL_SHOULDER_R = PISTOL_SHOULDER_R,
	PISTOL_SHOULDER_L = PISTOL_SHOULDER_L,
	UPPER = UPPER,
	LOWER = LOWER,
	HAND = HAND,
	ARM_W = ARM_W,
	HAND_ON_GRIP = HAND_ON_GRIP,
	HAND_ON_HANDGUARD = HAND_ON_HANDGUARD,
	PISTOL_REST = PISTOL_REST,
	PISTOL_HAND_ON_GRIP = PISTOL_HAND_ON_GRIP,
	HAND_ON_FIRING_HAND = HAND_ON_FIRING_HAND,
	POLE_R = POLE_R,
	POLE_L = POLE_L,
	PISTOL_POLE_R = PISTOL_POLE_R,
	PISTOL_POLE_L = PISTOL_POLE_L,
	ARM_UP_R = ARM_UP_R,
	ARM_UP_L = ARM_UP_L,
	ADS_ARM_UP_L = ADS_ARM_UP_L,
	PISTOL_ARM_UP_R = PISTOL_ARM_UP_R,
	PISTOL_ARM_UP_L = PISTOL_ARM_UP_L,
	ADS_CLIP = ADS_CLIP,
}
local tunedVersion = 0
local function retune()
	if not HoldTune.enabled or HoldTune.version == tunedVersion then
		return
	end
	tunedVersion = HoldTune.version
	ADS_HIDE = { ChargingHandle = true }
	for name in string.gmatch(HoldTune.word("hide") or "", "[^,]+") do
		ADS_HIDE[name] = true
	end
	SHOULDER_R = HoldTune.vector("SHOULDER_R", DEFAULT.SHOULDER_R)
	SHOULDER_L = HoldTune.vector("SHOULDER_L", DEFAULT.SHOULDER_L)
	ADS_SHOULDER_L = HoldTune.vector("ADS_SHOULDER_L", DEFAULT.ADS_SHOULDER_L)
	ADS_SHOULDER_R = HoldTune.vector("ADS_SHOULDER_R", DEFAULT.ADS_SHOULDER_R)
	ADS_SHOULDER_L_IRON = HoldTune.vector("ADS_SHOULDER_L_IRON", DEFAULT.ADS_SHOULDER_L_IRON)
	ADS_HAND_ON_HANDGUARD = HoldTune.vector("ADS_HAND_ON_HANDGUARD", DEFAULT.ADS_HAND_ON_HANDGUARD)
	PISTOL_SHOULDER_R = HoldTune.vector("PISTOL_SHOULDER_R", DEFAULT.PISTOL_SHOULDER_R)
	PISTOL_SHOULDER_L = HoldTune.vector("PISTOL_SHOULDER_L", DEFAULT.PISTOL_SHOULDER_L)
	UPPER = HoldTune.number("UPPER", DEFAULT.UPPER)
	LOWER = HoldTune.number("LOWER", DEFAULT.LOWER)
	HAND = HoldTune.number("HAND", DEFAULT.HAND)
	ARM_W = HoldTune.number("ARM_W", DEFAULT.ARM_W)
	HAND_ON_GRIP = HoldTune.vector("HAND_ON_GRIP", DEFAULT.HAND_ON_GRIP)
	HAND_ON_HANDGUARD = HoldTune.vector("HAND_ON_HANDGUARD", DEFAULT.HAND_ON_HANDGUARD)
	PISTOL_REST = HoldTune.vector("PISTOL_REST", DEFAULT.PISTOL_REST)
	PISTOL_HAND_ON_GRIP = HoldTune.vector("PISTOL_HAND_ON_GRIP", DEFAULT.PISTOL_HAND_ON_GRIP)
	HAND_ON_FIRING_HAND = HoldTune.vector("HAND_ON_FIRING_HAND", DEFAULT.HAND_ON_FIRING_HAND)
	POLE_R = HoldTune.vector("POLE_R", DEFAULT.POLE_R)
	POLE_L = HoldTune.vector("POLE_L", DEFAULT.POLE_L)
	PISTOL_POLE_R = HoldTune.vector("PISTOL_POLE_R", DEFAULT.PISTOL_POLE_R)
	PISTOL_POLE_L = HoldTune.vector("PISTOL_POLE_L", DEFAULT.PISTOL_POLE_L)
	ARM_UP_R = HoldTune.vector("ARM_UP_R", DEFAULT.ARM_UP_R)
	ARM_UP_L = HoldTune.vector("ARM_UP_L", DEFAULT.ARM_UP_L)
	ADS_CLIP = HoldTune.number("ADS_CLIP", DEFAULT.ADS_CLIP)
	ADS_ARM_UP_L = HoldTune.vector("ADS_ARM_UP_L", DEFAULT.ADS_ARM_UP_L)
	PISTOL_ARM_UP_R = HoldTune.vector("PISTOL_ARM_UP_R", DEFAULT.PISTOL_ARM_UP_R)
	PISTOL_ARM_UP_L = HoldTune.vector("PISTOL_ARM_UP_L", DEFAULT.PISTOL_ARM_UP_L)
end

local SLEEVE = Color3.fromRGB(78, 82, 62) -- operator jacket when the character has no colours
local SKIN = Color3.fromRGB(204, 160, 128)

-- Blocky arms in the Roblox character style: square upper arm, forearm and
-- hand. Each piece rides on one segment (1 upper arm, 2 forearm, 3 hand);
-- segment frames look along the bone (-Z).
type ArmPiece = {
	segment: number,
	offset: CFrame,
	size: Vector3,
	shape: Enum.PartType,
	color: Color3,
	material: Enum.Material,
	-- Set on sleeve pieces: they get the outfit's sleeve fabric tile.
	panel: { number }?,
}

-- What the arms wear: the outfit's sleeve fabric (a seamless tile), cuff and
-- glove colours, and whether the sleeves are rolled up (bare forearms).
type ArmLook = {
	sleeve: Color3,
	skin: Color3,
	glove: Color3,
	cuff: Color3,
	tile: string?,
	rolled: boolean,
	outfitId: string?,
}

local function armPieces(look: ArmLook): { ArmPiece }
	local block, plastic = Enum.PartType.Block, Enum.Material.SmoothPlastic
	-- Character-sized blocks. The hand sits under its grip point (palm against
	-- the grip, not wrapped over the gun), and the shoulders are low so the
	-- forearms come up from below instead of lying along the gun.
	return {
		{
			segment = 1,
			offset = CFrame.identity,
			size = Vector3.new(ARM_W + 0.04, ARM_W + 0.04, UPPER),
			shape = block,
			color = look.sleeve,
			material = plastic,
			panel = { 1 }, -- sleeve fabric
		},
		{
			segment = 2,
			offset = CFrame.identity,
			size = Vector3.new(ARM_W, ARM_W, LOWER),
			shape = block,
			color = if look.rolled then look.skin else look.sleeve,
			material = plastic,
			panel = if look.rolled then nil else { 1 },
		},
		{
			-- The hand: the plain end of the same arm, same fabric.
			segment = 3,
			offset = CFrame.identity,
			size = Vector3.new(ARM_W, ARM_W, HAND),
			shape = block,
			color = if look.rolled then look.skin else look.sleeve,
			material = plastic,
			panel = { 1 },
		},
	}
end

local function armPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

-- Jacket and skin colours from the operator character (Operator.luau), and
-- the outfit's sleeve tile and glove colours (Wear.luau, by the character's
-- "Outfit" attribute).
local function armLook(): ArmLook
	local character = Players.LocalPlayer.Character
	local colors = character and character:FindFirstChildOfClass("BodyColors")
	local sleeve = if colors then colors.RightArmColor3 else SLEEVE
	local skin = if colors then colors.HeadColor3 else SKIN
	local id = character and character:GetAttribute("Outfit")
	local outfit = if typeof(id) == "string" then Wear.OPERATOR[id] else nil
	return {
		sleeve = sleeve,
		skin = skin,
		glove = if outfit and outfit.glove then outfit.glove else Color3.fromRGB(40, 40, 38),
		cuff = if outfit and outfit.cuff then outfit.cuff else sleeve:Lerp(Color3.new(0, 0, 0), 0.35),
		tile = if outfit then outfit.sleeve else nil,
		rolled = outfit ~= nil and outfit.rolled == true,
		outfitId = if typeof(id) == "string" then id else nil,
	}
end

-- Sleeve fabric: a seamless tile on the four long faces, about 0.7 studs per
-- repeat so the pattern stays sharp up close.
local SLEEVE_TILE_STUDS = 0.7
local function sleeveTexture(part: BasePart, tile: string)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local t = Instance.new("Texture")
		t.Texture = tile
		t.Face = face
		t.StudsPerTileU = SLEEVE_TILE_STUDS
		t.StudsPerTileV = SLEEVE_TILE_STUDS
		t.Parent = part
	end
end

-- R15 arm part for each arm segment (1 upper arm, 2 forearm, 3 hand).
local SEGMENT_PART: { [number]: string } = { "UpperArm", "LowerArm", "Hand" }

-- Arm blocks stand along their bone: the part's +Y points back up the bone
-- (segment +Z), so sleeve textures read shoulder-to-hand.
local ALONG_BONE = CFrame.Angles(math.rad(90), 0, 0)

local function buildArms(parent: Instance): ({ BasePart }, { ArmPiece })
	local arms = Instance.new("Model")
	arms.Name = "Arms"
	local look = armLook()
	local pieces = armPieces(look)
	local parts: { BasePart } = {}
	local layout: { ArmPiece } = {}
	for side = 0, 1 do
		for _, piece in pieces do
			local baseSize = piece.size
			local size = Vector3.new(baseSize.X, baseSize.Z, baseSize.Y)
			local part = armPart(if side == 0 then "Right" else "Left", size, piece.color, arms)
			part.Shape = piece.shape
			part.Material = piece.material
			local tile = look.tile
			if piece.panel ~= nil and tile ~= nil then
				sleeveTexture(part, tile)
			end
			table.insert(parts, part)
			-- Left pieces use segments 4-6.
			local mirrored = table.clone(piece)
			mirrored.segment = piece.segment + side * 3
			if side == 1 then
				-- Mirror sideways offsets.
				local base = piece.offset
				local p = base.Position
				local rx, ry, rz = base:ToOrientation()
				mirrored.offset = CFrame.new(-p.X, p.Y, p.Z) * CFrame.fromOrientation(rx, -ry, -rz)
			end
			mirrored.offset = mirrored.offset * ALONG_BONE
			table.insert(layout, mirrored)

			-- The uniform's 3D sleeve shell (WearMesh), scaled to this block:
			-- the block hides and the shell rides the same segment.
			local r15 = SEGMENT_PART[piece.segment]
			local outfit = look.outfitId
			local shell = if r15 ~= nil and outfit ~= nil
				then WearMesh.piece(outfit, (if side == 0 then "Right" else "Left") .. r15, size)
				else nil
			if shell ~= nil then
				part.Transparency = 1
				shell.Anchored = true
				shell.CastShadow = false
				shell.Parent = arms
				table.insert(parts, shell)
				local turned = table.clone(mirrored)
				turned.offset = mirrored.offset * WearMesh.turn(outfit :: string)
				table.insert(layout, turned)
			end
		end
	end
	arms.Parent = parent
	return parts, layout
end

-- Hip zero: shots leave the muzzle along the barrel, so at rest the barrel
-- must point at what the crosshair covers or hip fire lands beside it (Eren
-- 2026-12-20: hip and aimed shots hit the same place). The hold keeps its
-- place and roll; only its aim turns (about the grip) so the bore line
-- crosses the screen centre this far out.
local HIP_ZERO = 60
local function zeroHip(hip: CFrame, gun: GunModel.Gun): CFrame
	local muzzleLocal = gun.offsets[gun.muzzle.index] * gun.muzzle.offset
	local target = Vector3.new(0, 0, -HIP_ZERO)
	for _ = 1, 3 do
		local muzzle = (hip * muzzleLocal).Position
		local want = (target - muzzle).Unit
		local have = hip.LookVector
		local axis = have:Cross(want)
		local sin = axis.Magnitude
		if sin < 1e-6 then
			break
		end
		local turn = CFrame.fromAxisAngle(axis / sin, math.atan2(sin, have:Dot(want)))
		hip = CFrame.new(hip.Position) * turn * hip.Rotation
	end
	return hip
end

-- A magnified scope sits high: carry the gun a little lower so it doesn't
-- block the view from the hip.
local function hipFor(itemId: string, gun: GunModel.Gun): CFrame
	local hold = WeaponHold.resolve(itemId)
	local hip = poseCFrame(hold.hip)
	local tuned = HoldTune.list("hip")
	if tuned ~= nil and #tuned >= 6 then
		hip = CFrame.new(tuned[1], tuned[2], tuned[3])
			* CFrame.Angles(math.rad(tuned[4]), math.rad(tuned[5]), math.rad(tuned[6]))
	end
	local optic = gun.optic
	if optic ~= nil and (optic.magnification or 1) > 1 then
		-- Further out, lower and right: the eyepiece stays a small ring in the
		-- corner instead of a big disc in front of the eye.
		hip = offsetCFrame(hold.scopeShift) * hip
	end
	return zeroHip(hip, gun)
end

-- Eye relief: scopes sit close so the eyepiece fills a good part of the view
-- (about a third of the screen at 4x, most of it at 6x and up).
local function eyeDistance(gun: GunModel.Gun): number
	local optic = gun.optic
	if optic ~= nil then
		local mag = optic.magnification or 1
		if mag <= 1 then
			-- Eye right behind the sight (BRM5): the window is big and the
			-- stock stays behind the camera instead of filling the bottom.
			return HoldTune.number("eye1x", 0.5)
		elseif mag < 3 then
			return 0.22
		elseif mag < 6 then
			return 0.16
		end
		return 0.13
	end
	return HoldTune.number("eye", WeaponHold.resolve(gun.itemId).eye)
end

-- Reticle drawn on a magnified optic's glass (a SurfaceGui on the eyepiece
-- side of its "Lens" part), clipped to the round eyepiece.
local BLACK = Color3.new(0, 0, 0)
local RED = Color3.fromRGB(235, 52, 40)
local function bar(parent: Instance, position: UDim2, size: UDim2, color: Color3?)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = color or BLACK
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

-- Unit vector of a face (Vector3.fromNormalId, which selene's std lacks).
local NORMALS: { [Enum.NormalId]: Vector3 } = {
	[Enum.NormalId.Right] = Vector3.new(1, 0, 0),
	[Enum.NormalId.Left] = Vector3.new(-1, 0, 0),
	[Enum.NormalId.Top] = Vector3.new(0, 1, 0),
	[Enum.NormalId.Bottom] = Vector3.new(0, -1, 0),
	[Enum.NormalId.Back] = Vector3.new(0, 0, 1),
	[Enum.NormalId.Front] = Vector3.new(0, 0, -1),
}

local function glassReticle(gun: GunModel.Gun, handleSpace: { CFrame }): number?
	local optic = gun.optic
	if optic == nil or (optic.magnification or 1) <= 1 then
		return nil
	end
	-- The main optic's lens: the Lens part nearest the sight line's rear.
	local aim = (handleSpace[gun.aim.index] * gun.aim.offset).Position
	local best: BasePart? = nil
	local bestIndex = 0
	local bestDistance = math.huge
	for i, p in gun.parts do
		if p.Name == "Lens" then
			local d = (handleSpace[i].Position - aim).Magnitude
			if d < bestDistance then
				best, bestIndex, bestDistance = p, i, d
			end
		end
	end
	local lens = best
	if lens == nil then
		return nil
	end
	-- The face looking back at the eye (+Z in handle space).
	local back = handleSpace[bestIndex].Rotation:Inverse() * Vector3.new(0, 0, 1)
	local face, faceDot = Enum.NormalId.Back, -math.huge
	for _, normal in Enum.NormalId:GetEnumItems() do
		local d = NORMALS[normal]:Dot(back)
		if d > faceDot then
			face, faceDot = normal, d
		end
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Reticle"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 3000
	gui.LightInfluence = 0
	gui.ClipsDescendants = true
	gui.Parent = lens
	-- Round eyepiece: about four fifths of the lens's widest ring.
	local eyepiece = Instance.new("CanvasGroup")
	eyepiece.AnchorPoint = Vector2.new(0.5, 0.5)
	eyepiece.Position = UDim2.fromScale(0.5, 0.5)
	eyepiece.Size = UDim2.fromScale(0.8, 0.8)
	eyepiece.BackgroundTransparency = 1
	eyepiece.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = eyepiece
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 1
	ratio.Parent = eyepiece
	-- The eyepiece housing's dark rim around the picture (the scope's own body
	-- is hidden while looking through it, so the inside of the tube doesn't
	-- block the view).
	local faceSize = lens.Size
	local axis = NORMALS[face]
	local across = math.min(
		if axis.X == 0 then faceSize.X else math.huge,
		if axis.Y == 0 then faceSize.Y else math.huge,
		if axis.Z == 0 then faceSize.Z else math.huge
	)
	-- A round clip the size of the glass holds a ring from the eyepiece's
	-- edge out to the glass's edge.
	local housing = Instance.new("CanvasGroup")
	housing.AnchorPoint = Vector2.new(0.5, 0.5)
	housing.Position = UDim2.fromScale(0.5, 0.5)
	housing.Size = UDim2.fromScale(1, 1)
	housing.BackgroundTransparency = 1
	housing.Parent = gui
	ratio:Clone().Parent = housing
	corner:Clone().Parent = housing
	local rim = Instance.new("Frame")
	rim.AnchorPoint = Vector2.new(0.5, 0.5)
	rim.Position = UDim2.fromScale(0.5, 0.5)
	rim.Size = UDim2.fromScale(0.8, 0.8)
	rim.BackgroundTransparency = 1
	rim.Parent = housing
	corner:Clone().Parent = rim
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(14, 14, 15)
	stroke.Thickness = math.max(4, across * 3000 * 0.12)
	stroke.Parent = rim
	if optic.reticle == "chevron" then
		-- Red chevron over a short post.
		for _, side in { -1, 1 } do
			local arm =
				bar(eyepiece, UDim2.fromScale(0.5 + side * 0.022, 0.515), UDim2.fromScale(0.012, 0.06), RED)
			arm.Rotation = side * 35
		end
		bar(eyepiece, UDim2.fromScale(0.5, 0.78), UDim2.fromScale(0.012, 0.44))
		bar(eyepiece, UDim2.fromScale(0.5, 0.56), UDim2.fromScale(0.4, 0.008))
	else
		-- Mil-dot crosshair with thick outer posts and a small lit centre.
		bar(eyepiece, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(1, 0.004))
		bar(eyepiece, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.004, 1))
		for _, spec in
			{
				{ UDim2.fromScale(0.5, 0.12), UDim2.fromScale(0.018, 0.24) },
				{ UDim2.fromScale(0.5, 0.88), UDim2.fromScale(0.018, 0.24) },
				{ UDim2.fromScale(0.12, 0.5), UDim2.fromScale(0.24, 0.018) },
				{ UDim2.fromScale(0.88, 0.5), UDim2.fromScale(0.24, 0.018) },
			} :: { { UDim2 } }
		do
			bar(eyepiece, spec[1], spec[2])
		end
		for i = -4, 4 do
			if i ~= 0 then
				local dx = bar(eyepiece, UDim2.fromScale(0.5 + i * 0.035, 0.5), UDim2.fromScale(0.012, 0.012))
				local dy = bar(eyepiece, UDim2.fromScale(0.5, 0.5 + i * 0.035), UDim2.fromScale(0.012, 0.012))
				for _, d in { dx, dy } do
					local c = Instance.new("UICorner")
					c.CornerRadius = UDim.new(0.5, 0)
					c.Parent = d
				end
			end
		end
		local dot = bar(eyepiece, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.01, 0.01), RED)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = dot
	end
	return bestIndex
end

-- Pose the elbow between shoulder and hand. Returns (upper, lower) CFrames.
local function solveArm(
	shoulder: Vector3,
	hand: Vector3,
	pole: Vector3,
	lowerLength: number?
): (CFrame, CFrame, Vector3)
	local lowerLen = lowerLength or LOWER
	local toHand = hand - shoulder
	local distance = toHand.Magnitude
	if distance < 1e-3 then
		toHand = Vector3.new(0, 0, -1)
		distance = 1e-3
	end
	local dir = toHand / distance
	-- Out of reach: bring the shoulder forward instead of pulling the hand off the gun.
	if distance > UPPER + lowerLen - 0.02 then
		shoulder = hand - dir * (UPPER + lowerLen - 0.02)
		distance = UPPER + lowerLen - 0.02
	end
	local along, out = GunFeel.twoBone(UPPER, lowerLen, distance)
	local side = pole - dir * pole:Dot(dir)
	if side.Magnitude < 1e-3 then
		side = Vector3.new(0, -1, 0)
	end
	local elbow = shoulder + dir * along + side.Unit * out
	local upper = CFrame.lookAt((shoulder + elbow) / 2, elbow)
	local lower = CFrame.lookAt((elbow + hand) / 2, hand)
	return upper, lower, elbow
end

-- The whole arm from shoulder to the middle of the hand: the hand carries
-- straight on from the forearm, so it is just the arm's end.
-- `up` (world space) is the way the forearm's top face turns; without it the
-- forearm keeps the upper arm's twist.
local function solveChain(
	shoulder: Vector3,
	handCentre: Vector3,
	pole: Vector3,
	up: Vector3?
): (CFrame, CFrame, CFrame)
	local upper, lower, elbow = solveArm(shoulder, handCentre, pole, LOWER + HAND / 2)
	local dir = lower.LookVector
	local forearm = CFrame.lookAt(elbow + dir * (LOWER / 2), elbow + dir * LOWER, up or upper.UpVector)
	local hand = forearm * CFrame.new(0, 0, -(LOWER + HAND) / 2)
	return upper, forearm, hand
end

-- `mods` is the flattened part tree (slot path -> part id), as WeaponState sends it.
function Viewmodel.new(itemId: string, mods: { [string]: string }?): Viewmodel
	retune()
	local gun = GunModel.build(itemId, mods)
	local model = gun.model
	local twoHand = twoHandGrip(itemId)
	model.Name = "Viewmodel"

	local armParts, armLayout = buildArms(model)
	-- While looking through a magnified optic, its body (tube walls, far lens,
	-- retainers) is hidden and only the eyepiece glass with its rim stays.
	local eyeLens = glassReticle(gun, gun.offsets)
	local throughOptic: { BasePart } = {}
	if eyeLens ~= nil then
		for _, index in gun.opticParts do
			if index ~= eyeLens then
				table.insert(throughOptic, gun.parts[index])
			end
		end
	end
	local lookingThrough = false

	local allParts: { BasePart } = table.clone(gun.parts)
	for _, p in armParts do
		table.insert(allParts, p)
	end
	local frames: { CFrame } = table.create(#allParts, CFrame.identity)
	local bench = ViewmodelBench.attach(allParts)

	-- Per-part extra offset for moving parts (slide, bolt, pump), in handle space.
	local moveOf: { [number]: MoveKind } = {}
	for kind, list in gun.moving do
		for _, index in list do
			moveOf[index] = kind :: MoveKind
		end
	end
	local cycles: { [MoveKind]: { start: number, length: number } } = {}

	local aimOffset = gun.offsets[gun.aim.index] * gun.aim.offset
	-- The aim point's look vector is the sight line, so aiming lines the sights
	-- up on the screen centre even when the sight line isn't parallel to the bore.
	local ads = CFrame.new(0, 0, -eyeDistance(gun)) * aimOffset:Inverse()

	-- Flashlight and laser (local only).
	local light: SpotLight? = nil
	local lightPoint = gun.light
	if lightPoint ~= nil then
		local att = Instance.new("Attachment")
		att.CFrame = lightPoint.offset
		att.Parent = gun.parts[lightPoint.index]
		local spot = Instance.new("SpotLight")
		spot.Face = Enum.NormalId.Front
		spot.Range = 48
		spot.Angle = 45
		spot.Brightness = 3
		spot.Shadows = true
		spot.Enabled = false
		spot.Parent = att
		light = spot
	end
	local laserBeam: BasePart? = nil
	local laserOn = false
	if gun.laser ~= nil then
		local beam = armPart("LaserBeam", Vector3.new(0.02, 0.02, 1), Color3.fromRGB(255, 40, 30), model)
		beam.Material = Enum.Material.Neon
		beam.Transparency = 1
		laserBeam = beam
	end
	local laserParams = RaycastParams.new()
	laserParams.FilterType = Enum.RaycastFilterType.Exclude

	local visibleNow: boolean? = nil
	local lastFrames: { CFrame } = frames
	local hiddenNow: { [number]: boolean? } = {}
	local clipped: { [number]: boolean? } = {}
	local hideAtEye = eyeDistance(gun) <= ADS_HIDE_EYE

	local function render(
		_self: Viewmodel,
		camera: CFrame,
		handleLocal: CFrame,
		visible: boolean,
		zoom: number?,
		overlay: Overlay?
	)
		-- Busy with an item: the gun drops down and out of view, then hides.
		if lowered > 0 then
			handleLocal = CFrame.new(0.15 * lowered, -0.9 * lowered, 0.2 * lowered)
				* CFrame.Angles(-0.6 * lowered, 0, 0.35 * lowered)
				* handleLocal
			visible = visible and lowered < 0.98
		end
		-- How far the sight is from the eye line: 0 at the hip, 1 aimed.
		local sightAt = (handleLocal * aimOffset).Position
		local aimed = 1 - math.clamp(Vector2.new(sightAt.X, sightAt.Y).Magnitude / 0.3, 0, 1)
		if twoHand and aimed < 1 then
			-- Handguns rest with the muzzle tipped up and in (BRM5): the
			-- look only; shots still follow the zeroed line (WeaponController
			-- reads the hold before this turn).
			local rest =
				CFrame.Angles(math.rad(PISTOL_REST.X), math.rad(PISTOL_REST.Y), math.rad(PISTOL_REST.Z))
			handleLocal = handleLocal * CFrame.new():Lerp(rest, 1 - aimed)
		end
		-- Under a narrowed FOV, slide the whole gun out along the line to its
		-- sight by the zoom factor: the sight keeps its size on screen.
		local k = zoom or 1
		local push = (handleLocal * aimOffset).Position * (k - 1)
		local handle = camera * (CFrame.new(push) * handleLocal)
		local now = os.clock()
		local moveAmount: { [MoveKind]: number } = {}
		for kind, c in cycles do
			local t = (now - c.start) / c.length
			if t >= 1 then
				cycles[kind] = nil
			else
				moveAmount[kind] = math.sin(math.pi * t) * MOVE_DISTANCE[kind]
			end
		end
		local count = #gun.parts
		local animated = if overlay then overlay.parts else nil
		for i = 1, count do
			local kind = moveOf[i]
			local amount = if kind then moveAmount[kind] else nil
			local posed = if animated then animated[i] else nil
			if posed ~= nil then
				frames[i] = handle * posed
			elseif amount ~= nil then
				frames[i] = handle * CFrame.new(0, 0, amount) * gun.offsets[i]
			else
				frames[i] = handle * gun.offsets[i]
			end
		end

		-- Arms reach for the grips.
		local rightTarget = if overlay then overlay.rightHand else nil
		local leftTarget = if overlay then overlay.leftHand else nil
		local right = if rightTarget
			then handle * rightTarget
			else GunModel.pointCFrame(frames, gun.rightGrip)
		-- Pistols: the support hand wraps the firing hand on the grip.
		local left = if leftTarget
			then handle * leftTarget
			elseif twoHand then right * twoHand
			else GunModel.pointCFrame(frames, gun.leftGrip)
		-- Hands sit on the gun, turned with it: the firing hand wraps the
		-- pistol grip, the support hand wraps the handguard (or the firing
		-- hand on handguns). The forearm ends at the wrist behind each hand.
		local rightCentre = right * (if twoHand then PISTOL_HAND_ON_GRIP else HAND_ON_GRIP)
		local leftCentre = if twoHand
			then right * HAND_ON_FIRING_HAND
			else left * HAND_ON_HANDGUARD:Lerp(ADS_HAND_ON_HANDGUARD, aimed)
		local poleR = camera:VectorToWorldSpace(if twoHand then PISTOL_POLE_R else POLE_R)
		local poleL = camera:VectorToWorldSpace(if twoHand then PISTOL_POLE_L else POLE_L)
		local shoulderR = if twoHand then PISTOL_SHOULDER_R else SHOULDER_R
		local shoulderL = if twoHand then PISTOL_SHOULDER_L else SHOULDER_L
		if not twoHand then
			-- Aiming: the support arm swings out to the left so it shows
			-- beside the gun (BRM5) instead of hiding behind it.
			shoulderL =
				shoulderL:Lerp(if gun.optic ~= nil then ADS_SHOULDER_L else ADS_SHOULDER_L_IRON, aimed)
			shoulderR = shoulderR:Lerp(ADS_SHOULDER_R, aimed)
		end
		-- Handguns: the forearms rise steeply from below, so their flat tops
		-- are turned to face the eye instead of following the upper arm.
		local upR = if twoHand then PISTOL_ARM_UP_R else ARM_UP_R
		local upL = if twoHand then PISTOL_ARM_UP_L else ARM_UP_L:Lerp(ADS_ARM_UP_L, aimed)
		local ru, rl, rightHand = solveChain(
			camera * (shoulderR + push),
			rightCentre,
			poleR,
			if upR.Magnitude > 0 then camera:VectorToWorldSpace(upR) else nil
		)
		local lu, ll, leftHand = solveChain(
			camera * (shoulderL + push),
			leftCentre,
			poleL,
			if upL.Magnitude > 0 then camera:VectorToWorldSpace(upL) else nil
		)
		local segments = { ru, rl, rightHand, lu, ll, leftHand }
		for i, piece in armLayout do
			frames[count + i] = segments[piece.segment] * piece.offset
		end

		Workspace:BulkMoveTo(allParts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		lastFrames = frames
		if bench ~= nil then
			bench.update(camera, handleLocal.Position, frames, {
				GunModel.pointCFrame(frames, gun.rightGrip),
				GunModel.pointCFrame(frames, gun.leftGrip),
			})
		end

		-- The eye sits on the sight line: look through the optic.
		local sight = (handleLocal * aimOffset).Position
		local off = Vector2.new(sight.X, sight.Y).Magnitude
		local through = visible and #throughOptic > 0 and off < (if lookingThrough then 0.06 else 0.03)
		if visibleNow ~= visible or through ~= lookingThrough then
			visibleNow = visible
			lookingThrough = through
			for _, p in allParts do
				p.LocalTransparencyModifier = if visible then 0 else 1
			end
			if through then
				for _, p in throughOptic do
					p.LocalTransparencyModifier = 1
				end
			end
			hiddenNow = {}
			table.clear(clipped)
		end
		-- Parts the animation hides (a magazine out of the gun).
		local hide = if overlay and visible then overlay.hidden else nil
		for i in hiddenNow do
			if hide == nil or not hide[i] then
				hiddenNow[i] = nil
				gun.parts[i].LocalTransparencyModifier = if visible then 0 else 1
			end
		end
		if hide ~= nil then
			for i in hide do
				if not hiddenNow[i] and gun.parts[i] ~= nil then
					hiddenNow[i] = true
					gun.parts[i].LocalTransparencyModifier = 1
				end
			end
		end

		-- Aimed: hide what sits right at the eye.
		if aimed > 0.9 or next(clipped) ~= nil then
			local clipping = aimed > 0.9 and visible
			for i = 1, count do
				local near = clipping
					and (
						(hideAtEye and ADS_HIDE[gun.parts[i].Name] == true)
						or (ADS_CLIP > 0 and camera:PointToObjectSpace(frames[i].Position).Z > -ADS_CLIP)
					)
				if near ~= (clipped[i] == true) then
					clipped[i] = if near then true else nil
					gun.parts[i].LocalTransparencyModifier = if near or not visible then 1 else 0
				end
			end
		end

		local beam = laserBeam
		local laserPoint = gun.laser
		if beam ~= nil and laserPoint ~= nil then
			if laserOn and visible then
				local from = GunModel.pointCFrame(frames, laserPoint)
				laserParams.FilterDescendantsInstances = { model, Workspace.CurrentCamera :: Instance }
				local hit = Workspace:Raycast(from.Position, from.LookVector * 200, laserParams)
				local to = if hit then hit.Position else from.Position + from.LookVector * 200
				local length = (to - from.Position).Magnitude
				beam.Size = Vector3.new(0.015, 0.015, length)
				beam.CFrame = CFrame.lookAt(from.Position, to) * CFrame.new(0, 0, -length / 2)
				beam.Transparency = 0.55
			else
				beam.Transparency = 1
			end
		end
	end

	local function muzzle(_self: Viewmodel): CFrame
		return GunModel.pointCFrame(lastFrames, gun.muzzle)
	end

	local function cycle(_self: Viewmodel, kind: MoveKind, seconds: number)
		if gun.moving[kind] == nil then
			return
		end
		cycles[kind] = { start = os.clock(), length = math.max(0.05, seconds) }
	end

	local function setLight(_self: Viewmodel, on: boolean)
		local spot = light
		if spot ~= nil then
			spot.Enabled = on
		end
	end

	local function setLaser(_self: Viewmodel, on: boolean)
		laserOn = on
	end

	local function destroy(_self: Viewmodel)
		if bench ~= nil then
			bench.destroy()
		end
		model:Destroy()
	end

	model.Parent = Workspace.CurrentCamera
	local rightRest = gun.offsets[gun.rightGrip.index] * gun.rightGrip.offset
	local leftRest = if twoHand
		then rightRest * twoHand
		else gun.offsets[gun.leftGrip.index] * gun.leftGrip.offset
	local vm: Viewmodel = {
		gun = gun,
		hold = WeaponHold.resolve(itemId),
		hip = hipFor(itemId, gun),
		ads = ads,
		rightRest = rightRest,
		leftRest = leftRest,
		render = render,
		muzzle = muzzle,
		cycle = cycle,
		setLight = setLight,
		setLaser = setLaser,
		destroy = destroy,
	}
	return vm
end

-- Arms alone (same look as the gun's arms), for using meds, food and drink.
function Viewmodel.newArms(): Arms
	local model = Instance.new("Model")
	model.Name = "UseArms"
	retune()
	local parts, layout = buildArms(model)
	local frames: { CFrame } = table.create(#parts, CFrame.identity)
	local visibleNow: boolean? = nil

	local function render(
		_self: Arms,
		camera: CFrame,
		right: Vector3,
		left: Vector3,
		rightTwist: CFrame,
		leftTwist: CFrame,
		visible: boolean
	): (CFrame, CFrame)
		local rightPos = camera * right
		local leftPos = camera * left
		local poleR = camera:VectorToWorldSpace(POLE_R)
		local poleL = camera:VectorToWorldSpace(POLE_L)
		local ru, rl, rightEnd = solveChain(camera * SHOULDER_R, rightPos, poleR)
		local lu, ll, leftEnd = solveChain(camera * SHOULDER_L, leftPos, poleL)
		-- Held items follow the hand, turned by the use animation.
		local up = camera.UpVector
		local rightHand = CFrame.lookAt(rightPos, rightPos + rightEnd.LookVector, up) * rightTwist
		local leftHand = CFrame.lookAt(leftPos, leftPos + leftEnd.LookVector, up) * leftTwist
		local segments = { ru, rl, rightEnd, lu, ll, leftEnd }
		for i, piece in layout do
			frames[i] = segments[piece.segment] * piece.offset
		end
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		if visibleNow ~= visible then
			visibleNow = visible
			for _, p in parts do
				p.LocalTransparencyModifier = if visible then 0 else 1
			end
		end
		return rightHand, leftHand
	end

	local function destroy(_self: Arms)
		model:Destroy()
	end

	model.Parent = Workspace.CurrentCamera
	return {
		model = model,
		render = render,
		destroy = destroy,
	}
end

return Viewmodel
