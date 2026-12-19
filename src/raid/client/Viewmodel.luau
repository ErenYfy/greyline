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
	-- `zoom` (>= 1): the gun slides out along the line to its sight by this
	-- factor, so the sight keeps its on-screen size while the FOV narrows.
	render: (self: Viewmodel, camera: CFrame, handle: CFrame, visible: boolean, zoom: number?) -> (),
	muzzle: (self: Viewmodel) -> CFrame,
	cycle: (self: Viewmodel, kind: MoveKind, seconds: number) -> (),
	setLight: (self: Viewmodel, on: boolean) -> (),
	setLaser: (self: Viewmodel, on: boolean) -> (),
	destroy: (self: Viewmodel) -> (),
}

local Viewmodel = {}

-- Long guns sit low and just right of centre, turned in a little so the
-- muzzle points near the screen centre while the stock and eyepiece stay
-- below the view, with a slight inward cant (Eastern War study).
local TURN_IN = CFrame.Angles(math.rad(3), math.rad(5), math.rad(3))
local HIP: { [string]: CFrame } = {
	p9_warden = CFrame.new(0.12, -0.4, -1.3) * CFrame.Angles(math.rad(2), math.rad(4), math.rad(2)),
	k45_bramble = CFrame.new(0.16, -0.46, -0.8) * TURN_IN,
	ar556_sentry = CFrame.new(0.17, -0.47, -0.8) * TURN_IN,
	m12_harrow = CFrame.new(0.17, -0.47, -0.85) * TURN_IN,
	sr308_longrun = CFrame.new(0.18, -0.48, -0.85) * TURN_IN,
	-- The long bolt gun rides lower and further out so its scope doesn't sit in
	-- front of the eye at the hip.
	b338_ridge = CFrame.new(0.22, -0.56, -0.9) * CFrame.Angles(math.rad(4), math.rad(4), math.rad(3)),
}
-- Handguns: where the support hand sits, relative to the firing hand's grip.
local TWO_HAND_GRIP: { [string]: CFrame } = {
	p9_warden = CFrame.new(-0.2, -0.05, 0.05),
}

local DEFAULT_HIP = CFrame.new(0.17, -0.47, -0.8) * TURN_IN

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
	-- Which band of the shirt template's arm panel it shows (0 = shoulder,
	-- 1 = fingertips); nil = plain colour.
	panel: { number }?,
}

local function armPieces(sleeve: Color3, skin: Color3): { ArmPiece }
	local block, plastic = Enum.PartType.Block, Enum.Material.SmoothPlastic
	local fabric = plastic -- the uniform texture (sleeveTexture) gives the cloth look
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
			panel = { 0, 0.45 },
		},
		{
			segment = 2,
			offset = CFrame.identity,
			size = Vector3.new(0.5, 0.5, LOWER),
			shape = block,
			color = sleeve,
			material = fabric,
			panel = { 0.45, 0.82 },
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
			panel = { 0.84, 1 }, -- the shirt's glove band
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
-- The operator's shirt on the sleeve blocks: each long face shows a patch of
-- the classic shirt template's right-arm panel (585 x 559 px), so the sleeves
-- match the uniform.
local TEMPLATE_W, TEMPLATE_H = 585, 559
local ARM_PANEL = { x = 217, y = 355, w = 64, h = 128 } -- right arm, front
local function sleeveTexture(part: BasePart, template: string, band: { number })
	-- The part stands along the bone with +Y toward the shoulder (see
	-- buildArms), so on the four side faces V runs down the arm like the
	-- template's panel and U runs across it.
	local size = part.Size
	local panel = {
		x = ARM_PANEL.x,
		y = ARM_PANEL.y + band[1] * ARM_PANEL.h,
		w = ARM_PANEL.w,
		h = (band[2] - band[1]) * ARM_PANEL.h,
	}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		local t = Instance.new("Texture")
		t.Texture = template
		t.Face = face
		local u = if face == Enum.NormalId.Front or face == Enum.NormalId.Back then size.X else size.Z
		local v = size.Y
		t.StudsPerTileU = u * TEMPLATE_W / panel.w
		t.StudsPerTileV = v * TEMPLATE_H / panel.h
		t.OffsetStudsU = -panel.x / TEMPLATE_W * t.StudsPerTileU
		t.OffsetStudsV = -panel.y / TEMPLATE_H * t.StudsPerTileV
		t.Parent = part
	end
end

-- Arm blocks stand along their bone: the part's +Y points back up the bone
-- (segment +Z), so sleeve textures read shoulder-to-hand.
local ALONG_BONE = CFrame.Angles(math.rad(90), 0, 0)

local function buildArms(parent: Instance): ({ BasePart }, { ArmPiece })
	local arms = Instance.new("Model")
	arms.Name = "Arms"
	local sleeve, skin = bodyColors()
	local pieces = armPieces(sleeve, skin)
	local character = Players.LocalPlayer.Character
	local shirt = character and character:FindFirstChildOfClass("Shirt")
	local template = if shirt ~= nil and shirt.ShirtTemplate ~= "" then shirt.ShirtTemplate else nil
	local parts: { BasePart } = {}
	local layout: { ArmPiece } = {}
	for side = 0, 1 do
		for _, piece in pieces do
			local size = Vector3.new(piece.size.X, piece.size.Z, piece.size.Y)
			local part = armPart(if side == 0 then "Right" else "Left", size, piece.color, arms)
			part.Shape = piece.shape
			part.Material = piece.material
			local band = piece.panel
			if band ~= nil and template ~= nil then
				sleeveTexture(part, template, band)
			end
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
			mirrored.offset = mirrored.offset * ALONG_BONE
			table.insert(layout, mirrored)
		end
	end
	arms.Parent = parent
	return parts, layout
end

-- A magnified scope sits high: carry the gun a little lower so it doesn't
-- block the view from the hip.
local function hipFor(itemId: string, gun: GunModel.Gun): CFrame
	local hip = HIP[itemId] or DEFAULT_HIP
	local optic = gun.optic
	if optic ~= nil and (optic.magnification or 1) > 1 then
		-- Further out, lower and right: the eyepiece stays a small ring in the
		-- corner instead of a big disc in front of the eye.
		hip = (
			if itemId == "b338_ridge" then CFrame.new(0.04, -0.05, -0.14) else CFrame.new(0.07, -0.11, -0.14)
		) * hip
	end
	return hip
end

-- Eye relief: scopes sit close so the eyepiece fills a good part of the view
-- (about a third of the screen at 4x, most of it at 6x and up).
local function eyeDistance(gun: GunModel.Gun): number
	local optic = gun.optic
	if optic ~= nil then
		local mag = optic.magnification or 1
		if mag <= 1 then
			return 0.7
		elseif mag < 3 then
			return 0.22
		elseif mag < 6 then
			return 0.16
		end
		return 0.13
	end
	return EYE[gun.itemId] or DEFAULT_EYE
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

	local function render(
		_self: Viewmodel,
		camera: CFrame,
		handleLocal: CFrame,
		visible: boolean,
		zoom: number?
	)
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
		local ru, rl, re = solveArm(camera * (SHOULDER_R + push), right.Position, poleR)
		local lu, ll, le = solveArm(camera * (SHOULDER_L + push), left.Position, poleL)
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
		hip = hipFor(itemId, gun),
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
