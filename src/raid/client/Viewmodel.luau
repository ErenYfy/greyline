--!strict
-- First-person weapon: the gun (GunModel: art asset or procedural stand-in,
-- with mods) plus simple sleeve-and-glove arms that reach for the grips.
-- WeaponController decides where the gun sits (camera space) every frame; this
-- module poses every part in one BulkMoveTo call.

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

local HIP: { [string]: CFrame } = {
	p9_warden = CFrame.new(0.36, -0.42, -1.2),
	k45_bramble = CFrame.new(0.42, -0.5, -1.05),
	ar556_sentry = CFrame.new(0.46, -0.55, -1.1),
	m12_harrow = CFrame.new(0.46, -0.56, -1.05),
	sr308_longrun = CFrame.new(0.48, -0.56, -1.05),
	b338_ridge = CFrame.new(0.48, -0.6, -1.0),
}
local DEFAULT_HIP = CFrame.new(0.46, -0.55, -1.1)

-- How far in front of the eye the sight sits when aiming, in studs.
local EYE: { [string]: number } = {
	p9_warden = 1.25,
	k45_bramble = 0.42,
}
local DEFAULT_EYE = 0.4

local MOVE_DISTANCE: { [MoveKind]: number } = { Slide = 0.12, Bolt = 0.32, Pump = 0.3 }

-- Arms: shoulders in camera space, bone lengths in studs.
local SHOULDER_R = Vector3.new(0.62, -0.85, 0.35)
local SHOULDER_L = Vector3.new(-0.62, -0.85, 0.35)
local UPPER = 1.0
local LOWER = 1.0
local SLEEVE = Color3.fromRGB(56, 60, 48)
local GLOVE = Color3.fromRGB(30, 30, 28)

local function armPart(name: string, size: Vector3, color: Color3, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Fabric
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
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

function Viewmodel.new(itemId: string, mods: { [string]: string }?): Viewmodel
	local gun = GunModel.build(itemId, mods)
	local model = gun.model
	model.Name = "Viewmodel"

	local arms = Instance.new("Model")
	arms.Name = "Arms"
	arms.Parent = model
	local rUpper = armPart("RightUpperSleeve", Vector3.new(0.34, 0.34, UPPER), SLEEVE, arms)
	local rLower = armPart("RightLowerSleeve", Vector3.new(0.3, 0.3, LOWER), SLEEVE, arms)
	local rHand = armPart("RightGlove", Vector3.new(0.2, 0.14, 0.3), GLOVE, arms)
	local lUpper = armPart("LeftUpperSleeve", Vector3.new(0.34, 0.34, UPPER), SLEEVE, arms)
	local lLower = armPart("LeftLowerSleeve", Vector3.new(0.3, 0.3, LOWER), SLEEVE, arms)
	local lHand = armPart("LeftGlove", Vector3.new(0.2, 0.14, 0.3), GLOVE, arms)
	local armParts = { rUpper, rLower, rHand, lUpper, lLower, lHand }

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
	local ads = CFrame.new(0, 0, -eyeDistance(gun)) * CFrame.new(-aimOffset.Position)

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
		local left = GunModel.pointCFrame(frames, gun.leftGrip)
		local poleR = camera:VectorToWorldSpace(Vector3.new(0.5, -1, 0.3))
		local poleL = camera:VectorToWorldSpace(Vector3.new(-0.7, -1, 0.1))
		local ru, rl, re = solveArm(camera * SHOULDER_R, right.Position, poleR)
		local lu, ll, le = solveArm(camera * SHOULDER_L, left.Position, poleL)
		frames[count + 1] = ru
		frames[count + 2] = rl
		frames[count + 3] = CFrame.lookAt(right.Position, right.Position + (right.Position - re).Unit)
			* CFrame.new(0, 0, -0.06)
		frames[count + 4] = lu
		frames[count + 5] = ll
		frames[count + 6] = CFrame.lookAt(left.Position, left.Position + (left.Position - le).Unit)
			* CFrame.new(0, 0, -0.06)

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
