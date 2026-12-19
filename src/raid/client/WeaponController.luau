--!strict
-- Local weapon feel: viewmodel, sway, aim-down-sights, recoil, tracers.
-- Firing only sends a request; hits and damage are decided on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Weapons = require(ReplicatedStorage.Shared.Weapons)

local player = Players.LocalPlayer

-- Server payload. magCount is exact but only used for fire prediction; the
-- player only ever sees approximate text (CheckWeapon).
export type WeaponState = {
	equipped: string?,
	itemId: string?,
	magDefId: string?,
	chambered: boolean,
	magCount: number?,
	magCapacity: number,
	reloading: boolean,
}

local WeaponController = {}

local HIP_FOV = 74
local ADS_FOV = { ar556_sentry = 52, p9_warden = 62 } :: { [string]: number }

local state: WeaponState = {
	equipped = nil,
	itemId = nil,
	magDefId = nil,
	chambered = false,
	magCount = nil,
	magCapacity = 0,
	reloading = false,
}
local enabled = true
local aiming = false
local triggerHeld = false
local lastShot = 0
local recoilPitch = 0 -- degrees of kick that settles back
local appliedRecoil = 0 -- how much of that kick the view currently shows
local pendingClimb = 0 -- degrees of muzzle climb that stays (the player pulls down)
local swayOffset = Vector2.zero
local aimBlend = 0
local swayMultiplier = 1 -- from injuries (arms, pain); set from HealthState
local lastShake = Vector2.zero -- degrees of injury shake applied so far

local viewmodel: Model? = nil
local function buildViewmodel(itemId: string?)
	if viewmodel then
		viewmodel:Destroy()
		viewmodel = nil
	end
	if itemId == nil then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Viewmodel"
	local isRifle = itemId == "ar556_sentry"
	local function block(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = Enum.Material.Metal
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p:SetAttribute("Offset", offset)
		p.Parent = model
		return p
	end
	local dark = Color3.fromRGB(34, 36, 34)
	if isRifle then
		block("Receiver", Vector3.new(0.22, 0.32, 1.6), CFrame.new(0, 0, 0), dark)
		block("Barrel", Vector3.new(0.09, 0.09, 1.3), CFrame.new(0, 0.05, -1.4), dark)
		block(
			"Mag",
			Vector3.new(0.14, 0.5, 0.25),
			CFrame.new(0, -0.35, -0.25) * CFrame.Angles(math.rad(-12), 0, 0),
			Color3.fromRGB(50, 46, 38)
		)
		block("Stock", Vector3.new(0.18, 0.3, 0.7), CFrame.new(0, -0.05, 1.05), dark)
		block("Sight", Vector3.new(0.12, 0.12, 0.3), CFrame.new(0, 0.22, -0.1), Color3.fromRGB(20, 20, 20))
	else
		block("Slide", Vector3.new(0.16, 0.2, 0.75), CFrame.new(0, 0, 0), dark)
		block(
			"Grip",
			Vector3.new(0.14, 0.4, 0.2),
			CFrame.new(0, -0.27, 0.2) * CFrame.Angles(math.rad(-14), 0, 0),
			Color3.fromRGB(44, 42, 38)
		)
	end
	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.05, if isRifle then -2.05 else -0.4)
	model.Parent = Workspace.CurrentCamera
	model:SetAttribute("Rifle", isRifle)
	viewmodel = model
	local root = model:FindFirstChild(if isRifle then "Receiver" else "Slide") :: BasePart
	muzzle.Parent = root
end

local function stats(): Weapons.WeaponStats?
	return if state.itemId then Weapons.get(state.itemId) else nil
end

local function tracer(from: Vector3, to: Vector3, color: Color3)
	local length = (to - from).Magnitude
	if length < 1 then
		return
	end
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Color = color
	p.Transparency = 0.3
	p.Size = Vector3.new(0.06, 0.06, math.min(length, 60))
	p.CFrame = CFrame.lookAt(from, to) * CFrame.new(0, 0, -math.min(length, 60) / 2)
	p.Parent = Workspace.CurrentCamera
	task.delay(0.05, function()
		p:Destroy()
	end)
end

local function muzzlePosition(camera: Camera): Vector3
	local vm = viewmodel
	if vm then
		local att = vm:FindFirstChild("Muzzle", true) :: Attachment?
		if att then
			return att.WorldPosition
		end
	end
	return camera.CFrame.Position
end

local function fire()
	local s = stats()
	local camera = Workspace.CurrentCamera
	if s == nil or camera == nil or state.reloading or not state.chambered or not enabled then
		return
	end
	local now = os.clock()
	if now - lastShot < Weapons.secondsPerShot(s) then
		return
	end
	lastShot = now
	-- Predicted: the next round comes up from the mag if there is one. The
	-- server's WeaponState corrects this either way.
	local count = state.magCount
	if count ~= nil and count > 0 then
		state.magCount = count - 1
	elseif count ~= nil then
		state.chambered = false
	end

	local spreadDeg = s.spread + (s.adsSpread - s.spread) * aimBlend
	local rng = Random.new()
	local spread = CFrame.Angles(
		math.rad(rng:NextNumber(-spreadDeg, spreadDeg)),
		math.rad(rng:NextNumber(-spreadDeg, spreadDeg)),
		0
	)
	local direction = (camera.CFrame.Rotation * spread).LookVector
	local origin = camera.CFrame.Position
	Net.send("Fire", origin, direction)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance, camera }
	local result = Workspace:Raycast(origin, direction * s.range, params)
	tracer(
		muzzlePosition(camera),
		if result then result.Position else origin + direction * 300,
		Color3.fromRGB(255, 214, 150)
	)
	local kick = s.recoil * (1 - 0.4 * aimBlend)
	recoilPitch = math.min(recoilPitch + kick * 0.75, 6)
	pendingClimb += kick * 0.25
end

function WeaponController.setState(newState: WeaponState)
	local changed = newState.itemId ~= state.itemId
	state = newState
	if changed then
		buildViewmodel(newState.itemId)
	end
end

function WeaponController.getState(): WeaponState
	return state
end

-- Injury sway factor (1 = healthy). Scales mouse sway and adds aim shake.
function WeaponController.setSwayMultiplier(m: number)
	swayMultiplier = math.clamp(m, 1, 4)
end

function WeaponController.setEnabled(on: boolean)
	enabled = on
	if not on then
		triggerHeld = false
		aiming = false
	end
	local vm = viewmodel
	if vm then
		for _, p in vm:GetChildren() do
			if p:IsA("BasePart") then
				p.LocalTransparencyModifier = if on then 0 else 1
			end
		end
	end
end

function WeaponController.onShotFired(
	shooterUserId: number,
	origin: Vector3,
	hitPos: Vector3,
	_hitCharacter: boolean
)
	if shooterUserId == player.UserId then
		return
	end
	tracer(origin, hitPos, Color3.fromRGB(255, 200, 120))
end

function WeaponController.destroy()
	buildViewmodel(nil)
	enabled = false
end

function WeaponController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not enabled then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = true
			fire()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			aiming = true
		elseif input.KeyCode == Enum.KeyCode.R then
			Net.send("Reload")
		elseif input.KeyCode == Enum.KeyCode.One then
			Net.send("Equip", "primary")
		elseif input.KeyCode == Enum.KeyCode.Two then
			Net.send("Equip", "holster")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			aiming = false
		end
	end)

	-- Runs right after the default camera so recoil and FOV sit on top of it.
	RunService:BindToRenderStep("GreylineWeapon", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local s = stats()
		if triggerHeld and s ~= nil and s.fireMode == "auto" then
			fire()
		end

		aimBlend += ((if aiming and enabled then 1 else 0) - aimBlend) * math.min(1, dt * 12)
		local adsFov = if state.itemId then ADS_FOV[state.itemId] or 60 else 60
		camera.FieldOfView = HIP_FOV + (adsFov - HIP_FOV) * aimBlend
		UserInputService.MouseDeltaSensitivity = 1 - 0.35 * aimBlend

		-- Injured arms or pain make the aim drift. Low-frequency noise so it reads
		-- as unsteady hands, stronger when aiming down sights.
		-- The camera script builds on the current view, so only the change in
		-- shake since last frame is applied (the drift never accumulates).
		local injury = swayMultiplier - 1
		local shake = Vector2.zero
		if injury > 0.01 and enabled then
			local t = os.clock()
			local amount = injury * (0.35 + 0.65 * aimBlend) * 0.35
			shake = Vector2.new(math.noise(t * 0.7, 3.1) * amount, math.noise(t * 0.6, 7.7) * amount)
		end
		local shakeDelta = shake - lastShake
		lastShake = shake
		if shakeDelta.Magnitude > 1e-5 then
			camera.CFrame *= CFrame.Angles(math.rad(shakeDelta.X), math.rad(shakeDelta.Y), 0)
		end

		-- Recoil: most of the kick settles back to where you aimed, a small part
		-- stays as muzzle climb. The camera script builds on the current view, so
		-- only the change since last frame is applied (otherwise it accumulates).
		recoilPitch -= recoilPitch * math.min(1, dt * 10)
		if recoilPitch < 0.01 then
			recoilPitch = 0
		end
		local recoilDelta = recoilPitch - appliedRecoil + pendingClimb
		appliedRecoil = recoilPitch
		pendingClimb = 0
		if math.abs(recoilDelta) > 1e-4 then
			camera.CFrame *= CFrame.Angles(math.rad(recoilDelta), 0, 0)
		end

		-- Viewmodel follows the camera with sway from mouse movement and a walk bob.
		local character = player.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		-- The viewmodel is drawn only in first person (camera at the head).
		local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 2

		local vm = viewmodel
		if vm then
			local delta = UserInputService:GetMouseDelta()
			swayOffset = swayOffset:Lerp(
				Vector2.new(math.clamp(delta.X, -40, 40), math.clamp(delta.Y, -40, 40))
					* 0.0025
					* swayMultiplier,
				math.min(1, dt * 10)
			)
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local speed = if humanoid then humanoid.MoveDirection.Magnitude * humanoid.WalkSpeed else 0
			local t = os.clock()
			local bob = CFrame.new(
				math.sin(t * 7) * 0.025 * speed / 12,
				math.abs(math.cos(t * 7)) * 0.02 * speed / 12,
				0
			)
			local isRifle = vm:GetAttribute("Rifle") == true
			local hip = if isRifle then CFrame.new(0.55, -0.55, -1.3) else CFrame.new(0.45, -0.45, -1.1)
			local ads = if isRifle then CFrame.new(0, -0.24, -0.9) else CFrame.new(0, -0.17, -1.0)
			local base = hip:Lerp(ads, aimBlend)
			local sway = CFrame.Angles(-swayOffset.Y, -swayOffset.X, -swayOffset.X * 0.6)
			local kick = CFrame.new(0, 0, recoilPitch * 0.03)
				* CFrame.Angles(math.rad(recoilPitch * 0.8), 0, 0)
			local root = camera.CFrame * base * bob:Lerp(CFrame.identity, aimBlend * 0.8) * sway * kick
			for _, p in vm:GetChildren() do
				if p:IsA("BasePart") then
					local offset = p:GetAttribute("Offset") :: CFrame?
					p.CFrame = root * (offset or CFrame.identity)
					p.LocalTransparencyModifier = if firstPerson and enabled then 0 else 1
				end
			end
		end

		-- Our own body-held weapon block only shows in third person.
		local visual = character and character:FindFirstChild("WeaponVisual") :: BasePart?
		if visual then
			visual.LocalTransparencyModifier = if firstPerson then 1 else 0
		end
	end)
end

return WeaponController
