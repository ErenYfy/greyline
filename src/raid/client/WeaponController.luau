--!strict
-- Local weapon feel: viewmodel, sway, aim-down-sights through optics, recoil,
-- fire modes, malfunctions, local tracers and weapon sounds. Firing only sends a
-- request; spread, hits and damage are decided on the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Ammo = require(ReplicatedStorage.Shared.Ammo)
local GunFeel = require(ReplicatedStorage.Shared.GunFeel)
local HoldTune = require(ReplicatedStorage.Shared.HoldTune)
local Net = require(ReplicatedStorage.Shared.Net)
local Recoil = require(ReplicatedStorage.Shared.Recoil)
local Types = require(ReplicatedStorage.Shared.Types)
local WeaponAnim = require(ReplicatedStorage.Shared.WeaponAnim)
local WeaponCondition = require(ReplicatedStorage.Shared.WeaponCondition)
local WeaponHold = require(ReplicatedStorage.Shared.WeaponHold)
local WeaponMods = require(ReplicatedStorage.Shared.WeaponMods)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Audio = require(script.Parent.Audio)
local Optics = require(script.Parent.Optics)
local StanceController = require(script.Parent.StanceController)
local Tracers = require(script.Parent.Tracers)
local Viewmodel = require(script.Parent.Viewmodel)
local WeaponAnims = require(script.Parent.WeaponAnims)

local player = Players.LocalPlayer

-- Server payload. magCount is exact but only used for fire prediction; the
-- player only ever sees approximate text (CheckWeapon).
export type WeaponState = {
	equipped: string?, -- a gun slot, or "melee" with the melee weapon in hand
	itemId: string?,
	meleeId: string?, -- the melee weapon in hand (no gun then)
	magDefId: string?,
	chambered: boolean,
	magCount: number?,
	magCapacity: number,
	reloading: boolean,
	loadingShells: boolean?,
	-- Phase 4
	weaponId: string?,
	fireMode: Types.FireMode?,
	fireModes: { Types.FireMode }?,
	malfunction: Types.Malfunction?,
	durability: number?,
	heat: number?,
	mods: { [string]: string }?, -- slot path -> part id (WeaponMods.flatten)
	incomplete: string?, -- first empty required slot path: the weapon can't fire
	handling: Types.Handling?,
	-- Animation only: "tactical" | "empty" | "rack" | "shell" and the server's
	-- length of it (seconds).
	reloadKind: string?,
	reloadSeconds: number?,
}

local WeaponController = {}

-- Draws the melee weapon (4-9 are quick slots).
WeaponController.MELEE_KEY = Enum.KeyCode.G

local HIP_FOV = GunFeel.HIP_FOV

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
local aimPressedAt = 0
local aimWasOn = false
local AIM_TAP_SECONDS = 0.22 -- right-click shorter than this toggles aiming
local triggerHeld = false
local triggerConsumed = false -- semi / bolt / pump: one shot per press
local clickedThisPress = false -- dry fire / malfunction click once per press
local sprinting = false
local armInjured = false
local lastShot = 0
local burstIndex = 0

local recoilPitch = 0 -- degrees of kick that settles back
local recoilYaw = 0
local appliedPitch = 0 -- how much of that kick the view currently shows
local appliedYaw = 0
local pendingPitch = 0 -- degrees of muzzle climb that stays (the player pulls down)
local pendingYaw = 0
local vmKick = 0 -- 0..1 visual kick of the viewmodel

local aimProgress = 0 -- 0 hip .. 1 aimed, linear in time
local swayOffset = Vector2.zero
local swayMultiplier = 1 -- from injuries (arms, pain); set from HealthState
local lastShake = Vector2.zero -- degrees of injury shake applied so far
local lastBreath = Vector2.zero -- degrees of breathing sway applied so far
local armStamina = 1
local bobPhase = 0
local sprintBlend = 0
-- Springs for the pose transitions (overshoot and settle; stiffness from the
-- gun's inertia): sprint in / out, landing dip, ADS settle.
local sprintSpring = WeaponAnim.spring(3.2, 0.55)
-- Heavy guns ride low while moving (WeaponHold low carry).
local carrySpring = WeaponAnim.spring(WeaponHold.CARRY_IN_FREQ, 0.7)
-- Last time the gun was aimed, reloading, switching or otherwise busy (low ready).
local lastActive = 0
local landSpring = WeaponAnim.spring(5, 0.45)
local adsSpring = WeaponAnim.spring(5, 0.4)
local wantAimBefore = false
local airborne = false
local airborneVy = 0
local appliedCamPitch = 0 -- degrees of handling / landing camera pitch shown so far
local wallBlend = 0 -- 0..1 low-ready pose when the muzzle would be inside a wall

-- True when a wall sits closer than the gun is long (plus a little) along the view.
local wallParams = RaycastParams.new()
wallParams.FilterType = Enum.RaycastFilterType.Exclude
local function muzzleBlocked(view: CFrame, gunLength: number, character: Model): boolean
	local camera = Workspace.CurrentCamera
	wallParams.FilterDescendantsInstances = { character, camera :: Instance }
	local hit = Workspace:Raycast(view.Position, view.LookVector * (gunLength * 0.75 + 0.5), wallParams)
	return hit ~= nil and hit.Instance.CanCollide
end
-- Where a shot leaves from and where it goes: out of the gun's muzzle along
-- the barrel (Eren 2026-12-20), so a laser shows exactly where it lands and
-- recoil, sway and hip carry move the shot with the gun. In ADS the sights sit
-- on the bore line, so aimed shots land on the sight. Falls back to the eye
-- when the muzzle is inside a wall (no shooting through it).
local gunLook: Vector3? = nil
local function shotFrom(view: CFrame, muzzle: CFrame?, character: Model?): (Vector3, Vector3)
	if muzzle == nil or character == nil then
		return view.Position, view.LookVector
	end
	local camera = Workspace.CurrentCamera
	wallParams.FilterDescendantsInstances = { character, camera :: Instance }
	if Workspace:Raycast(view.Position, muzzle.Position - view.Position, wallParams) ~= nil then
		return view.Position, view.LookVector
	end
	return muzzle.Position, gunLook or view.LookVector
end
local lightOn = false
local fixingUntil = 0

local viewmodel: Viewmodel.Viewmodel? = nil
local anims: WeaponAnims.Anims? = nil
local viewmodelKey = ""
local tuneVersion = 0
local tuneReloadAt = 0
local switching = false -- holstering before an Equip is sent
local rng = Random.new()

local function modsKey(itemId: string?, mods: { [string]: string }?): string
	if itemId == nil then
		return ""
	end
	local parts = { itemId }
	if mods ~= nil then
		local slots: { string } = {}
		for slot in mods do
			table.insert(slots, slot)
		end
		table.sort(slots, function(a: string, b: string): boolean
			return a < b
		end)
		for _, slot in slots do
			table.insert(parts, `{slot}={mods[slot]}`)
		end
	end
	return table.concat(parts, ",")
end

local destroyed = false

local function rebuildViewmodel()
	if destroyed then
		return
	end
	-- The slot is part of the key: switching between two identical primaries
	-- still rebuilds, so the draw plays after the holster.
	local key = if state.itemId then `{state.equipped}|{modsKey(state.itemId, state.mods)}` else ""
	if key == viewmodelKey then
		return
	end
	viewmodelKey = key
	local old = viewmodel
	if old then
		old:destroy()
		viewmodel = nil
	end
	local oldAnims = anims
	if oldAnims then
		oldAnims:destroy()
		anims = nil
	end
	local itemId = state.itemId
	if itemId == nil then
		return
	end
	local vm = Viewmodel.new(itemId, state.mods)
	vm:setLight(lightOn)
	vm:setLaser(lightOn)
	viewmodel = vm
	anims = WeaponAnims.new(vm, itemId, state.fireMode)
end

local function stats(): Weapons.WeaponStats?
	return if state.itemId then Weapons.get(state.itemId) else nil
end

local cachedHandlingKey = ""
local cachedHandling: Types.Handling? = nil
local function handling(): Types.Handling?
	local h = state.handling
	if h ~= nil then
		return h
	end
	local itemId = state.itemId
	if itemId == nil then
		return nil
	end
	local key = modsKey(itemId, state.mods)
	if key ~= cachedHandlingKey then
		cachedHandlingKey = key
		cachedHandling = WeaponMods.aggregate(WeaponMods.fromFlat(itemId, state.mods))
	end
	return cachedHandling
end

local function fireModes(): { Types.FireMode }
	local modes = state.fireModes
	if modes ~= nil and #modes > 0 then
		return modes
	end
	local s = stats()
	if s ~= nil then
		local own = s.fireModes
		if own ~= nil and #own > 0 then
			return own
		end
		return { s.fireMode :: Types.FireMode }
	end
	return { "semi" }
end

local function currentMode(): Types.FireMode
	return state.fireMode or fireModes()[1]
end

local function stanceNow(): Types.Stance
	return StanceController.current()
end

local function isMoving(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.MoveDirection.Magnitude > 0.1
end

-- Muzzle velocity and drag of the round we expect to fire (the client doesn't
-- know exactly what is chambered; the server's projectile is the real one).
local function roundFor(s: Weapons.WeaponStats): (number, number, number)
	local list = Ammo.forCaliber(s.caliber)
	local ammo = list[1]
	if ammo == nil then
		return 2000, 0.08, 1
	end
	local drag = (ammo :: any).drag
	return ammo.velocity, if type(drag) == "number" then drag else 0.08, Ammo.pelletCount(ammo)
end

local function fire()
	local s = stats()
	local camera = Workspace.CurrentCamera
	if s == nil or camera == nil or state.reloading or not enabled or os.clock() < fixingUntil then
		return
	end
	if Viewmodel.isLowered() then
		return -- hands busy with an item (UseAnims): the press cancels the use instead
	end
	if wallBlend > 0.5 then
		return -- muzzle against a wall: the gun is pulled back
	end
	local a = anims
	if switching or (a ~= nil and a:blocksFire()) then
		return -- drawing or holstering
	end
	local mode = currentMode()
	if mode ~= "auto" and triggerConsumed then
		return
	end
	if state.malfunction ~= nil then
		if not clickedThisPress then
			clickedThisPress = true
			Audio.foley("malfunction")
		end
		return
	end
	if not state.chambered or state.incomplete ~= nil then
		if not clickedThisPress then
			clickedThisPress = true
			Audio.foley("dry_fire")
			if a ~= nil then
				a:dryFire()
			end
		end
		return
	end
	local now = os.clock()
	local heat = state.heat or 0
	local interval = Weapons.secondsPerShot(s) / math.max(0.5, WeaponCondition.heatFireRateMultiplier(heat))
	if now - lastShot < interval then
		return
	end
	burstIndex = GunFeel.burstIndex(burstIndex, now - lastShot, Weapons.secondsPerShot(s))
	lastShot = now
	triggerConsumed = true
	-- Predicted: the next round comes up from the mag if there is one (bolt and
	-- pump actions chamber it when they cycle). The server's WeaponState corrects this.
	local count = state.magCount
	if count ~= nil and count > 0 then
		state.magCount = count - 1
	else
		state.chambered = false
	end

	local h = handling()
	local aimBlend = GunFeel.ease(aimProgress)
	-- The round leaves the muzzle along the barrel (not from the eye).
	local vm = viewmodel
	local muzzleAt = if vm then vm:muzzle() else nil
	local origin, direction = shotFrom(camera.CFrame, muzzleAt, Players.LocalPlayer.Character)
	-- Third argument: a hint that the shot was aimed (the server may ignore it).
	Net.send("Fire", origin, direction, aimBlend > 0.6)

	-- Local effects.
	local muzzle = if muzzleAt then muzzleAt.Position else origin + direction * 2
	local speed, drag, pellets = roundFor(s)
	speed *= if h then h.velocity else 1
	local suppressed = h ~= nil and h.suppressed
	local cone = s.pelletSpread or 0
	for _ = 1, math.max(1, pellets) do
		local dir = direction
		if pellets > 1 then
			dir = (CFrame.lookAt(Vector3.zero, direction) * CFrame.Angles(
				math.rad(rng:NextNumber(-cone, cone) / 2),
				math.rad(rng:NextNumber(-cone, cone) / 2),
				0
			)).LookVector
		end
		-- The local streak flies the same line the server does.
		local target = origin + dir * 200
		Tracers.fireLocal(muzzle, (target - muzzle).Unit * speed, drag, false)
	end
	Audio.gunshot(s.itemId, muzzle, suppressed, true)
	if not suppressed then
		Tracers.muzzleFlash(muzzle, false)
	end

	-- Recoil: most of the kick settles back to where you aimed, a quarter stays
	-- as muzzle climb (capped so held fire never runs away).
	if h ~= nil then
		local pitch, yaw = Recoil.kick(h, burstIndex, rng:NextNumber())
		local scale = 1 - 0.2 * aimBlend
		local climb, yawClimb
		recoilPitch, climb = GunFeel.addKick(recoilPitch, pitch * scale, GunFeel.MAX_SETTLING_PITCH)
		recoilYaw, yawClimb = GunFeel.addKick(recoilYaw, yaw * scale, GunFeel.MAX_SETTLING_YAW)
		pendingPitch += climb
		pendingYaw += yawClimb
	else
		local climb
		recoilPitch, climb = GunFeel.addKick(recoilPitch, s.recoil, GunFeel.MAX_SETTLING_PITCH)
		pendingPitch += climb
	end
	vmKick = 1

	-- Action cycling (bolt, pump, slide kick / lock), casing ejection.
	if a then
		a:fired(mode, not state.chambered)
	end
end

function WeaponController.setState(newState: WeaponState)
	local old = state
	local itemChanged = newState.itemId ~= old.itemId or newState.equipped ~= old.equipped
	state = newState
	if itemChanged then
		burstIndex = 0
		aimProgress = 0
	end
	rebuildViewmodel()
	local a = anims
	if a ~= nil then
		-- A new viewmodel (switch) starts with its draw; the old reload is gone.
		local fresh = itemChanged or (newState.reloading and not old.reloading)
		if newState.reloading and fresh then
			a:reloadStarted(newState.reloadKind, newState.reloadSeconds, newState.chambered)
		elseif not newState.reloading and old.reloading and not itemChanged then
			a:reloadEnded()
		end
		a:setLoadingShells(newState.loadingShells == true)
		a:setChambered(newState.chambered)
	end
	if not itemChanged and newState.loadingShells and (newState.magCount or 0) > (old.magCount or 0) then
		Audio.foley("shell_in")
		if a ~= nil then
			a:shellLoaded()
		end
	end
	if newState.malfunction ~= nil and old.malfunction == nil and not itemChanged then
		Audio.foley("malfunction")
	end
	if newState.malfunction == nil then
		fixingUntil = 0
	end
end

function WeaponController.getState(): WeaponState
	return state
end

-- Injury sway factor (1 = healthy). Scales mouse sway and adds aim shake.
function WeaponController.setSwayMultiplier(m: number)
	swayMultiplier = math.clamp(m, 1, 4)
end

-- An arm is fractured or destroyed: slower to aim.
function WeaponController.setArmInjured(injured: boolean)
	armInjured = injured
end

function WeaponController.setSprinting(on: boolean)
	sprinting = on
end

function WeaponController.setEnabled(on: boolean)
	enabled = on
	if not on then
		triggerHeld = false
		aiming = false
		Optics.hide()
	end
end

-- B: next fire mode. Returns the mode now selected (nil without a weapon).
function WeaponController.cycleFireMode(): Types.FireMode?
	if state.itemId == nil or not enabled then
		return nil
	end
	local modes = fireModes()
	local current = currentMode()
	local index = table.find(modes, current) or 0
	local nextMode = modes[index % #modes + 1]
	if nextMode ~= current then
		state.fireMode = nextMode
		Net.send("SetFireMode", nextMode)
	end
	Audio.foley("fire_mode")
	local a = anims
	if a ~= nil then
		a:fireModeSwitched(nextMode)
	end
	return nextMode
end

-- V: clear a misfeed or jam (timed on the server). Returns true if there was one.
function WeaponController.fixMalfunction(): boolean
	local kind = state.malfunction
	if kind == nil or not enabled then
		return false
	end
	local h = handling()
	fixingUntil = os.clock() + WeaponCondition.fixTime(kind, if h then h.ergonomics else 50)
	Net.send("FixMalfunction")
	Audio.foley("fix_malfunction")
	return true
end

-- Alt+T: tactical light / laser on or off (local only).
function WeaponController.toggleTactical(): boolean
	lightOn = not lightOn
	local vm = viewmodel
	if vm then
		vm:setLight(lightOn)
		vm:setLaser(lightOn)
	end
	return lightOn
end

-- L: look the gun over (client only).
function WeaponController.inspect()
	local a = anims
	if a ~= nil and enabled and not state.reloading and not aiming then
		a:inspect()
	end
end

-- T (with the server's CheckWeapon): pull the mag a little and look.
function WeaponController.magCheck()
	local a = anims
	if a ~= nil and enabled and not state.reloading then
		a:magCheck()
	end
end

-- T twice / hold T: pull the action back a little and look into the port.
function WeaponController.chamberCheck()
	local a = anims
	if a ~= nil and enabled and not state.reloading then
		a:chamberCheck()
	end
end

-- 1 / 2 / 3 (primary, slung primary, sidearm), G (melee): holster what is in
-- hand, then ask the server for the other weapon. Switching between the two primaries
-- plays the same holster -> draw. Only the local animation waits; the server
-- switches as soon as it's asked.
function WeaponController.equip(slot: Types.WeaponSlot | "melee")
	if switching then
		return
	end
	local a = anims
	if a == nil or state.equipped == slot or state.itemId == nil then
		Net.send("Equip", slot)
		return
	end
	switching = true
	aiming = false
	local seconds = a:holster()
	task.delay(seconds, function()
		switching = false
		Net.send("Equip", slot)
	end)
end

function WeaponController.destroy()
	local vm = viewmodel
	if vm then
		vm:destroy()
		viewmodel = nil
	end
	local a = anims
	if a then
		a:destroy()
		anims = nil
	end
	viewmodelKey = ""
	destroyed = true
	enabled = false
	Optics.hide()
end

function WeaponController.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not enabled then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = true
			triggerConsumed = false
			clickedThisPress = false
			fire()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			-- Tap toggles aiming; hold aims until released.
			aimPressedAt = os.clock()
			aimWasOn = aiming
			if not aiming then
				aiming = true
				Audio.foley("aim_in")
				local a = anims
				if a then
					a:cancelLooks()
				end
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			Net.send("Reload")
		elseif input.KeyCode == Enum.KeyCode.L then
			WeaponController.inspect()
		elseif input.KeyCode == Enum.KeyCode.One then
			WeaponController.equip("primary")
		elseif input.KeyCode == Enum.KeyCode.Two then
			WeaponController.equip("primary2")
		elseif input.KeyCode == Enum.KeyCode.Three then
			WeaponController.equip("holster")
		elseif input.KeyCode == WeaponController.MELEE_KEY then
			WeaponController.equip("melee")
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = false
			triggerConsumed = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			local tapped = os.clock() - aimPressedAt < AIM_TAP_SECONDS
			-- A tap that turned aiming on keeps it on; anything else ends it.
			if aiming and (aimWasOn or not tapped) then
				Audio.foley("aim_out")
				aiming = false
			end
		end
	end)

	-- Runs right after the default camera so recoil and FOV sit on top of it.
	RunService:BindToRenderStep("GreylineWeapon", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local camera = Workspace.CurrentCamera
		if camera == nil then
			return
		end
		local s = stats()
		local h = handling()
		if triggerHeld and s ~= nil and currentMode() == "auto" then
			fire()
		end
		local stance = stanceNow()
		local moving = isMoving()

		-- Aim down sights over Recoil.adsTime.
		local busyHands = anims ~= nil and (anims :: WeaponAnims.Anims):blocksAim()
		-- Studio hold tuning: `ads=1` holds the aim, and a change to the
		-- numbers builds the viewmodel again.
		if HoldTune.enabled and HoldTune.version ~= tuneVersion then
			tuneVersion = HoldTune.version
			viewmodelKey = "?"
			rebuildViewmodel()
		end
		local wantAim = (aiming or (HoldTune.enabled and HoldTune.number("ads", 0) > 0))
			and enabled
			and s ~= nil
			and not state.reloading
			and not sprinting
			and not busyHands
			and not Viewmodel.isLowered()
		-- ADS in / out: a small settle as the gun arrives (or leaves).
		if wantAim ~= wantAimBefore then
			wantAimBefore = wantAim
			WeaponAnim.springKick(adsSpring, if wantAim then 1 else -0.7)
		end
		local inertia = if anims ~= nil then (anims :: WeaponAnims.Anims).inertia else 1
		-- Landing: a dip sized by how fast we came down.
		local body = player.Character
		local humanoidNow = body and body:FindFirstChildOfClass("Humanoid")
		local rootNow = humanoidNow and humanoidNow.RootPart
		if humanoidNow ~= nil and rootNow ~= nil then
			if humanoidNow.FloorMaterial == Enum.Material.Air then
				airborne = true
				airborneVy = math.min(airborneVy, rootNow.AssemblyLinearVelocity.Y)
			elseif airborne then
				airborne = false
				local hit = math.clamp(-airborneVy / 60, 0, 1.2)
				if hit > 0.1 then
					WeaponAnim.springKick(landSpring, hit * math.sqrt(inertia))
				end
				airborneVy = 0
			end
		end
		local land = WeaponAnim.springStep(landSpring, 0, dt)
		local adsSettle = WeaponAnim.springStep(adsSpring, 0, dt)
		local adsTime = if h then math.max(0.05, Recoil.adsTime(h, armInjured)) else 0.25
		aimProgress = GunFeel.moveTowards(aimProgress, if wantAim then 1 else 0, dt / adsTime)
		local aimBlend = GunFeel.ease(aimProgress)
		armStamina = GunFeel.armStamina(armStamina, dt, aimProgress > 0.5, if h then h.weight else 3)

		local adsFov = if h then h.adsFov else 60
		local fov = HIP_FOV + (adsFov - HIP_FOV) * aimBlend
		camera.FieldOfView = fov
		UserInputService.MouseDeltaSensitivity = GunFeel.sensitivity(fov, HIP_FOV)

		-- Injured arms or pain make the aim drift. Low-frequency noise so it reads
		-- as unsteady hands, stronger when aiming down sights.
		-- The camera script builds on the current view, so only the change in
		-- shake since last frame is applied (the drift never accumulates).
		local t = os.clock()
		local injury = swayMultiplier - 1
		local shake = Vector2.zero
		if injury > 0.01 and enabled then
			local amount = injury * (0.35 + 0.65 * aimBlend) * 0.35
			shake = Vector2.new(math.noise(t * 0.7, 3.1) * amount, math.noise(t * 0.6, 7.7) * amount)
		end
		-- Breathing and hand sway from handling, arm stamina, injuries and stance.
		local breath = Vector2.zero
		if h ~= nil and enabled then
			local amplitude =
				Recoil.swayAmplitude(h, armStamina, math.clamp(injury / 1.2, 0, 1), aimProgress > 0.5, stance)
			local bp, by = GunFeel.breathing(t, amplitude)
			breath = Vector2.new(bp, by) * (0.3 + 0.7 * aimBlend)
		end
		local driftDelta = (shake - lastShake) + (breath - lastBreath)
		lastShake = shake
		lastBreath = breath

		-- Recoil settles back at the handling's recovery rate. The camera script
		-- builds on the current view, so only the change since last frame is
		-- applied (otherwise it accumulates).
		local rate = if h then Recoil.recoverRate(h) else 10
		recoilPitch = GunFeel.settle(recoilPitch, rate, dt)
		recoilYaw = GunFeel.settle(recoilYaw, rate, dt)
		-- Handling impacts (mag seat, bolt release...) and landing nod the view.
		local handlingPitch, handlingRoll = 0, 0
		if anims ~= nil then
			handlingPitch, handlingRoll = (anims :: WeaponAnims.Anims):cameraOffset()
		end
		local camExtra = handlingPitch - 1.2 * land
		local deltaPitch = recoilPitch
			- appliedPitch
			+ pendingPitch
			+ driftDelta.X
			+ (camExtra - appliedCamPitch)
		appliedCamPitch = camExtra
		local deltaYaw = recoilYaw - appliedYaw + pendingYaw + driftDelta.Y
		appliedPitch = recoilPitch
		appliedYaw = recoilYaw
		pendingPitch = 0
		pendingYaw = 0
		if math.abs(deltaPitch) > 1e-5 or math.abs(deltaYaw) > 1e-5 then
			camera.CFrame *= CFrame.Angles(math.rad(deltaPitch), math.rad(deltaYaw), 0)
		end

		-- Stance height and lean (sets CameraOffset, rolls the view).
		StanceController.applyCamera(camera, dt)
		-- Roll is rebuilt by the camera script every frame: apply it whole.
		local roll = handlingRoll + 0.6 * land
		if math.abs(roll) > 1e-4 then
			camera.CFrame *= CFrame.Angles(0, 0, math.rad(roll))
		end

		-- Viewmodel follows the camera with sway from mouse movement and a walk bob.
		local character = player.Character
		local head = character and character:FindFirstChild("Head") :: BasePart?
		-- The viewmodel is drawn only in first person (camera near the head).
		local firstPerson = head ~= nil and (camera.CFrame.Position - head.Position).Magnitude < 4

		local optic = if viewmodel then viewmodel.gun.optic else nil
		local scoped = Optics.update(optic, aimBlend, enabled and firstPerson and s ~= nil)

		local vm = viewmodel
		if vm then
			local delta = UserInputService:GetMouseDelta()
			local response = if h then GunFeel.swayResponse(h.weight, h.ergonomics) else 10
			swayOffset = swayOffset:Lerp(
				Vector2.new(math.clamp(delta.X, -40, 40), math.clamp(delta.Y, -40, 40))
					* 0.0025
					* swayMultiplier
					* (1 - 0.6 * aimBlend),
				math.min(1, dt * response)
			)
			local humanoid = character and character:FindFirstChildOfClass("Humanoid")
			local speed = if humanoid then humanoid.MoveDirection.Magnitude * humanoid.WalkSpeed else 0
			bobPhase += dt * speed * 0.75
			local bx, byy, broll = GunFeel.bob(bobPhase, speed / 12)
			local bobScale = 1 - 0.8 * aimBlend
			local bob = CFrame.new(bx * bobScale, byy * bobScale, 0) * CFrame.Angles(0, 0, broll * bobScale)

			-- Small, snappy kick: the camera does the climbing, the gun barely
			-- moves on screen and is back in about 0.12 s.
			vmKick = GunFeel.settle(vmKick, 18, dt)
			local kickScale = 1 - 0.5 * aimBlend
			local kick = CFrame.new(0, 0, 0.045 * vmKick * kickScale)
				* CFrame.Angles(math.rad((recoilPitch * 0.25 + 1.6 * vmKick) * kickScale), 0, 0)

			-- Reload, draw / holster, inspect, bolt work (WeaponAnims): the muzzle
			-- swings up and the gun rolls so the magwell faces you (pivoting near
			-- the grip, so the gun rises to the right).
			local a = anims
			local animNow = os.clock()
			-- Studio hold tuning: `reload=0.4` holds the reload at that part of it.
			local tuneReload = if HoldTune.enabled then HoldTune.number("reload", -1) else -1
			if a ~= nil and tuneReload >= 0 then
				if animNow - tuneReloadAt > 2 then
					tuneReloadAt = animNow
					a:reloadStarted(nil, 3, true)
				end
				animNow = tuneReloadAt + tuneReload * 3
			end
			local reloadPose = if a then a:pose(animNow) else CFrame.identity
			-- Sprint (BRM5): long guns drop to the bottom centre, swung left
			-- with the sight facing you, support hand off; handguns tuck low.
			local sprintTarget = if sprinting and moving and aimProgress < 0.05 then 1 else 0
			if HoldTune.enabled and HoldTune.number("sprint", 0) > 0 then
				sprintTarget = 1
			end
			-- Through a spring: swings a little past the pose and settles,
			-- slower with heavy guns.
			sprintSpring.freq = 3.2 / inertia
			sprintBlend = WeaponAnim.springStep(sprintSpring, sprintTarget, dt)
			local sprintPose = Viewmodel.poseCFrame(WeaponHold.sprintPose(vm.hold, sprintBlend))
			-- Low ready while walking: once the gun has been idle (no shot, aim,
			-- reload or busy hands) for half a second it dips to the bottom
			-- centre. Slow to settle in (slower with weight), snaps back out.
			local carryBusy = state.reloading
				or busyHands
				or Viewmodel.isLowered()
				or switching
				or triggerHeld
			lastActive = WeaponHold.markActive(lastActive, animNow, aimProgress, carryBusy)
			local carryTarget = WeaponHold.carryTarget(
				vm.hold,
				moving,
				sprinting,
				aimProgress,
				carryBusy,
				animNow - math.max(lastActive, lastShot)
			)
			carrySpring.freq = WeaponHold.carryFreq(carrySpring.x, carryTarget, inertia)
			local carryBlend = WeaponAnim.springStep(carrySpring, carryTarget, dt)
			-- Faded out by the aim blend so the sight is always centred in ADS.
			local carryPose = Viewmodel.poseCFrame(WeaponHold.carryPose(vm.hold, carryBlend * (1 - aimBlend)))
			-- Near a wall: pull back to a low ready instead of poking through it.
			local blockedNow = character ~= nil and muzzleBlocked(camera.CFrame, vm.gun.length, character)
			wallBlend = GunFeel.approach(wallBlend, if blockedNow then 1 else 0, dt, 0.2)
			local wallPose = CFrame.new(0, -0.05 * wallBlend, 0.3 * wallBlend)
				* CFrame.Angles(math.rad(-35) * wallBlend, math.rad(8) * wallBlend, 0)
			local fixing = os.clock() < fixingUntil
			local fixPose = if fixing
				then CFrame.Angles(0, 0, math.rad(40)) * CFrame.new(0, -0.05, 0)
				else CFrame.identity

			-- Landing dip and ADS settle.
			local settle = adsSettle * (1 - 0.6 * aimBlend)
			local landPose = CFrame.new(0, -0.06 * land, 0.02 * land)
				* CFrame.Angles(
					math.rad(-4) * land + math.rad(0.8) * settle,
					0,
					math.rad(1.5) * land + math.rad(1.4) * settle
				)
			local base = vm.hip:Lerp(vm.ads, aimBlend) * landPose
			local sway = CFrame.Angles(-swayOffset.Y, -swayOffset.X, -swayOffset.X * 0.6)
			local handleLocal = base
				* carryPose
				* sprintPose
				* reloadPose
				* wallPose
				* fixPose
				* bob
				* sway
				* kick
			-- The whole camera zooms when aiming a scope; the gun is pushed out by
			-- the same factor so it keeps its size on screen and stays in view,
			-- scope body and all (only the world beyond is magnified).
			local zoom = math.tan(math.rad(HIP_FOV) / 2) / math.tan(math.rad(fov) / 2)
			local shown = firstPerson and enabled and not scoped
			local overlay = if a then a:overlay(animNow, camera.CFrame, handleLocal, shown) else nil
			-- Sprinting with a long gun: the support hand lets go and drops
			-- out of view (unless an animation is already moving it).
			local release = WeaponHold.supportRelease(vm.hold, sprintBlend)
			if release > 0 and (overlay == nil or overlay.leftHand == nil) then
				local d = WeaponHold.SUPPORT_DROP
				local dropAt = handleLocal:PointToObjectSpace(Vector3.new(d.x, d.y, d.z))
				local left = vm.leftRest:Lerp(CFrame.new(dropAt) * vm.leftRest.Rotation, release)
				overlay = {
					parts = if overlay then overlay.parts else nil,
					hidden = if overlay then overlay.hidden else nil,
					rightHand = if overlay then overlay.rightHand else nil,
					leftHand = left,
				} :: Viewmodel.Overlay
			end
			vm:render(camera.CFrame, handleLocal, shown, zoom, overlay)
			-- The barrel's direction this frame (the handle's -Z is the bore).
			gunLook = (camera.CFrame * handleLocal).LookVector
		end

		-- Our own body-held and slung weapons only show in third person.
		if character ~= nil then
			for _, visual in character:GetChildren() do
				-- The uniform's 3D shells too: the default first-person fade
				-- doesn't reliably catch them, and the body's arms (posed
				-- holding the gun) would sit right in front of the camera.
				if
					visual.Name == "WeaponVisual"
					or visual.Name == "SlungVisual"
					or visual.Name == "WearShells"
					or visual.Name == "Gear"
				then
					for _, d in
						(if visual:IsA("BasePart") then { visual } else visual:GetDescendants()) :: { Instance }
					do
						if d:IsA("BasePart") then
							d.LocalTransparencyModifier = if firstPerson then 1 else 0
						end
					end
				end
			end
		end
	end)
end

return WeaponController
