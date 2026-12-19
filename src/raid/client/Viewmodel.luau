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

export type MoveKind = "Slide" | "Bolt" | "Pump"

export type Viewmodel = {
	gun: GunModel.Gun,
	-- Camera-space pose of the handle when firing from the hip.
	hip: CFrame,
	-- Camera-space pose of the handle when aiming (sight on the screen centre).
	ads: CFrame,
	render: (self: Viewmodel, camera: CFrame, handle: CFrame, visible: boolean) -> (),
	muzzle: (self: Viewmodel) -> CFrame,
	cycle: (self: Viewmodel, kind: MoveKind, seconds: number) -> (),
	setLight: (self: Viewmodel, on: boolean) -> (),
	setLaser: (self: Viewmodel, on: boolean) -> (),
	destroy: (self: Viewmodel) -> (),
}

local Viewmodel = {}

-- Long guns sit close and just right of centre, turned in about 9 degrees so
-- the muzzle points at the screen centre, with a slight inward cant (the
-- Eastern War study, docs: design/references/eastern-war).
local TURN_IN = CFrame.Angles(math.rad(1), math.rad(9), math.rad(3))
local HIP: { [string]: CFrame } = {
	p9_warden = CFrame.new(0.12, -0.34, -1.0) * CFrame.Angles(0, math.rad(6), math.rad(2)),
	k45_bramble = CFrame.new(0.14, -0.39, -0.8) * TURN_IN,
	ar556_sentry = CFrame.new(0.15, -0.4, -0.8) * TURN_IN,
	m12_harrow = CFrame.new(0.15, -0.4, -0.85) * TURN_IN,
	sr308_longrun = CFrame.new(0.16, -0.41, -0.85) * TURN_IN,
	b338_ridge = CFrame.new(0.16, -0.44, -0.9) * TURN_IN,
}
-- Handguns: where the support hand sits, relative to the firing hand's grip.
local TWO_HAND_GRIP: { [string]: CFrame } = {
	p9_warden = CFrame.new(-0.2, -0.05, 0.05),
}

local DEFAULT_HIP = CFrame.new(0.15, -0.4, -0.8) * TURN_IN

-- How far in front of the eye the sight sits when aiming, in studs.
local EYE: { [string]: number } = {
	p9_warden = 1.25,
	k45_bramble = 0.42,
	-- The shotgun's high comb fills the view from closer in.
	m12_harrow = 0.85,
}
local DEFAULT_EYE = 0.4

local MOVE_DISTANCE: { [MoveKind]: number } = { Slide = 0.12, Bolt = 0.32, Pump = 0.3 }

-- Arms: shoulders in camera space, bone lengths in studs.
-- The support arm comes in from the bottom-left corner along the handguard.
local SHOULDER_R = Vector3.new(0.75, -1.2, 0.4)
local SHOULDER_L = Vector3.new(-0.7, -1.25, 0.25)
local UPPER = 0.95
local LOWER = 0.9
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
}

local function armPieces(sleeve: Color3, skin: Color3): { ArmPiece }
	local block, plastic, fabric = Enum.PartType.Block, Enum.Material.SmoothPlastic, Enum.Material.Fabric
	-- Character-sized blocks. The hand sits under its grip point (palm against
	-- the grip, not wrapped over the gun), and the shoulders are low so the
	-- forearms come up from below instead of lying along the gun.
	return {
		{
			segment = 1,
			offset = CFrame.identity,
			size = Vector3.new(0.55, 0.55, UPPER),
			shape = block,
			color = sleeve,
			material = fabric,
		},
		{
			segment = 2,
			offset = CFrame.identity,
			size = Vector3.new(0.5, 0.5, LOWER),
			shape = block,
			color = sleeve,
			material = fabric,
		},
		{
			-- Cuff band at the wrist.
			segment = 2,
			offset = CFrame.new(0, 0, -LOWER / 2 + 0.07),
			size = Vector3.new(0.54, 0.54, 0.14),
			shape = block,
			color = sleeve:Lerp(Color3.new(0, 0, 0), 0.35),
			material = fabric,
		},
		{
			segment = 3,
			offset = CFrame.new(0, -0.16, 0.05),
			size = Vector3.new(0.42, 0.42, 0.42),
			shape = block,
			color = skin,
			material = plastic,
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

-- Jacket and skin colours from the operator character (Operator.luau).
local function bodyColors(): (Color3, Color3)
	local character = Players.LocalPlayer.Character
	local colors = character and character:FindFirstChildOfClass("BodyColors")
	if colors ~= nil then
		return colors.RightArmColor3, colors.HeadColor3
	end
	return SLEEVE, SKIN
end

-- Both arms: right pieces then left pieces, each with its segment and offset.
local function buildArms(parent: Instance): ({ BasePart }, { ArmPiece })
	local arms = Instance.new("Model")
	arms.Name = "Arms"
	local pieces = armPieces(bodyColors())
	local parts: { BasePart } = {}
	local layout: { ArmPiece } = {}
	for side = 0, 1 do
		for _, piece in pieces do
			local part = armPart(if side == 0 then "Right" else "Left", piece.size, piece.color, arms)
			part.Shape = piece.shape
			part.Material = piece.material
			table.insert(parts, part)
			-- Left pieces use segments 4-6.
			local mirrored = table.clone(piece)
			mirrored.segment = piece.segment + side * 3
			if side == 1 then
				-- Mirror sideways offsets.
				local p = piece.offset.Position
				local rx, ry, rz = piece.offset:ToOrientation()
				mirrored.offset = CFrame.new(-p.X, p.Y, p.Z) * CFrame.fromOrientation(rx, -ry, -rz)
			end
			table.insert(layout, mirrored)
		end
	end
	arms.Parent = parent
	return parts, layout
end

local function eyeDistance(gun: GunModel.Gun): number
	local optic = gun.optic
	if optic ~= nil then
		local mag = optic.magnification or 1
		if mag <= 1 then
			return 0.7
		end
		return 0.45
	end
	return EYE[gun.itemId] or DEFAULT_EYE
end

-- Pose the elbow between shoulder and hand. Returns (upper, lower) CFrames.
local function solveArm(shoulder: Vector3, hand: Vector3, pole: Vector3): (CFrame, CFrame, Vector3)
	local toHand = hand - shoulder
	local distance = toHand.Magnitude
	if distance < 1e-3 then
		toHand = Vector3.new(0, 0, -1)
		distance = 1e-3
	end
	local dir = toHand / distance
	-- Out of reach: bring the shoulder forward instead of pulling the hand off the gun.
	if distance > UPPER + LOWER - 0.02 then
		shoulder = hand - dir * (UPPER + LOWER - 0.02)
		distance = UPPER + LOWER - 0.02
	end
	local along, out = GunFeel.twoBone(UPPER, LOWER, distance)
	local side = pole - dir * pole:Dot(dir)
	if side.Magnitude < 1e-3 then
		side = Vector3.new(0, -1, 0)
	end
	local elbow = shoulder + dir * along + side.Unit * out
	local upper = CFrame.lookAt((shoulder + elbow) / 2, elbow)
	local lower = CFrame.lookAt((elbow + hand) / 2, hand)
	return upper, lower, elbow
end

-- `mods` is the flattened part tree (slot path -> part id), as WeaponState sends it.
function Viewmodel.new(itemId: string, mods: { [string]: string }?): Viewmodel
	local gun = GunModel.build(itemId, mods)
	local model = gun.model
	model.Name = "Viewmodel"

	local armParts, armLayout = buildArms(model)

	local allParts: { BasePart } = table.clone(gun.parts)
	for _, p in armParts do
		table.insert(allParts, p)
	end
	local frames: { CFrame } = table.create(#allParts, CFrame.identity)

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

	local function render(_self: Viewmodel, camera: CFrame, handleLocal: CFrame, visible: boolean)
		local handle = camera * handleLocal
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
		for i = 1, count do
			local kind = moveOf[i]
			local amount = if kind then moveAmount[kind] else nil
			if amount ~= nil then
				frames[i] = handle * CFrame.new(0, 0, amount) * gun.offsets[i]
			else
				frames[i] = handle * gun.offsets[i]
			end
		end

		-- Arms reach for the grips.
		local right = GunModel.pointCFrame(frames, gun.rightGrip)
		-- Pistols: the support hand wraps the firing hand on the grip.
		local left = if TWO_HAND_GRIP[itemId]
			then right * TWO_HAND_GRIP[itemId]
			else GunModel.pointCFrame(frames, gun.leftGrip)
		local poleR = camera:VectorToWorldSpace(Vector3.new(0.5, -1, 0.3))
		local poleL = camera:VectorToWorldSpace(Vector3.new(-0.7, -1, 0.1))
		local ru, rl, re = solveArm(camera * SHOULDER_R, right.Position, poleR)
		local lu, ll, le = solveArm(camera * SHOULDER_L, left.Position, poleL)
		-- The hand continues the forearm, its back facing up and out.
		local up = camera.UpVector
		local segments = {
			ru,
			rl,
			CFrame.lookAt(right.Position, right.Position + (right.Position - re).Unit, up),
			lu,
			ll,
			CFrame.lookAt(left.Position, left.Position + (left.Position - le).Unit, up),
		}
		for i, piece in armLayout do
			frames[count + i] = segments[piece.segment] * piece.offset
		end

		Workspace:BulkMoveTo(allParts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		lastFrames = frames

		if visibleNow ~= visible then
			visibleNow = visible
			for _, p in allParts do
				p.LocalTransparencyModifier = if visible then 0 else 1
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
		model:Destroy()
	end

	model.Parent = Workspace.CurrentCamera
	local vm: Viewmodel = {
		gun = gun,
		hip = HIP[itemId] or DEFAULT_HIP,
		ads = ads,
		render = render,
		muzzle = muzzle,
		cycle = cycle,
		setLight = setLight,
		setLaser = setLaser,
		destroy = destroy,
	}
	return vm
end

return Viewmodel
