--!strict
-- Procedural first-person weapon animations on top of the viewmodel:
-- reloads with real mag handling per gun (tactical: the old mag is pulled
-- in hand, kept while the new one goes in, then stowed; empty: thumb or
-- paddle release and the old mag falls), tap-and-tug, the action worked per
-- gun (AR bolt catch slap, AK-like side handle, SMG hook and slap, pistol
-- slide stop or overhand rack, bolt-action, pump, LMG lid), shells one by
-- one, bolt and pump cycles after a shot, slide lock on empty, ejected
-- casings, draw and holster, inspect, mag check, chamber check, fire
-- selector flick and dry-fire trigger twitch.
--
-- Motion: the reload hold runs through a damped spring tuned by the
-- weapon's weight and ergonomics (WeaponAnim.inertia), so heavy guns lag
-- and swing further; impacts (mag seat, bolt / handle release, lid slap,
-- tap and tug) kick the gun through their own springs and give the camera
-- a small pitch / roll (`cameraOffset`). The support hand never sits still
-- while it works (small noise).
--
-- Timing: reloads last exactly what the server times (WeaponState.reloadSeconds,
-- i.e. Weapons reloadTime + chamberTime when empty); WeaponAnim (shared, pure)
-- splits that time into phases and events. Nothing here changes what the
-- server allows.
--
-- WeaponController owns one of these per viewmodel. Each frame it calls
-- `pose` (a camera-space CFrame it multiplies into the gun's placement),
-- `cameraOffset` and `overlay` (part and hand targets for Viewmodel.render,
-- in handle space).
--
-- Gun parts are found by exact name first (GunParts roles, GunModel.roles:
-- the detail rework's Magazine, ChargingHandle, Bolt, BoltCatch, MagRelease,
-- Selector, Trigger, Slide, SlideStop, BoltHandle, Pump, LoadingPort,
-- ActionRelease, each with whatever is welded under it, turning about its own
-- pivot where GunParts.artPivots trusts the import), then by
-- the older heuristics: Mag* (or Move = "Mag"), Slide, Bolt, Pump
-- (GunModel.moving), *Charging* (or the "charging" slot's part), a Port part,
-- Lid / FeedCover. The rig points Port (casings) and MagWell (mag seat,
-- support hand) win over guesses when the art has them. Anything missing
-- falls back to hand motion only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GunParts = require(ReplicatedStorage.Shared.GunParts)
local Items = require(ReplicatedStorage.Shared.Items)
local WeaponAnim = require(ReplicatedStorage.Shared.WeaponAnim)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Audio = require(script.Parent.Audio)
local Viewmodel = require(script.Parent.Viewmodel)

type Overlay = Viewmodel.Overlay
type Anchor = WeaponAnim.Anchor

export type Anims = {
	style: WeaponAnim.Style,
	profile: WeaponAnim.Profile,
	inertia: number, -- 1 = a 3 kg rifle; heavier guns move slower
	-- Server reload started (`kind` / `seconds` from WeaponState) or ended.
	reloadStarted: (self: Anims, kind: string?, seconds: number?, chambered: boolean) -> (),
	reloadEnded: (self: Anims) -> (),
	-- Tube loading (shotgun): on while loading; `loaded` when a shell went in.
	setLoadingShells: (self: Anims, on: boolean) -> (),
	shellLoaded: (self: Anims) -> (),
	-- A shot left the gun. `mode` its fire mode; `dry` = nothing left to chamber.
	fired: (self: Anims, mode: string, dry: boolean) -> (),
	-- The chamber is loaded again (server state): a locked slide goes home.
	setChambered: (self: Anims, chambered: boolean) -> (),
	inspect: (self: Anims) -> (),
	magCheck: (self: Anims) -> (),
	-- Pull the action back a little and look into the port.
	chamberCheck: (self: Anims) -> (),
	-- Thumb flick on the selector; `mode` the new fire mode (turns the
	-- Selector part to its position).
	fireModeSwitched: (self: Anims, mode: string?) -> (),
	-- Trigger pulled on an empty chamber: finger twitch and a tiny jerk.
	dryFire: (self: Anims) -> (),
	-- Starts the holster animation; returns its length in seconds.
	holster: (self: Anims) -> number,
	cancelLooks: (self: Anims) -> (), -- stops inspect / mag check / chamber check
	blocksFire: (self: Anims) -> boolean,
	blocksAim: (self: Anims) -> boolean,
	-- Camera-space offset to multiply into the gun's placement this frame.
	pose: (self: Anims, now: number) -> CFrame,
	-- Degrees of camera pitch and roll from handling impacts (call after pose).
	cameraOffset: (self: Anims) -> (number, number),
	-- Part / hand targets for Viewmodel.render. `handleLocal` is the gun's final
	-- camera-space placement; also moves the dropped mag, casings and shell.
	overlay: (self: Anims, now: number, camera: CFrame, handleLocal: CFrame, visible: boolean) -> Overlay?,
	destroy: (self: Anims) -> (),
}

local WeaponAnims = {}

-- Where the support hand goes to fetch a mag or shell: below the view, by the
-- chest rig (camera space).
local POUCH = CFrame.new(-0.25, -1.45, -0.4)
local LID_OPEN = math.rad(75)
local SLIDE_KICK_SECONDS = 0.07
local MAX_CASINGS = 24
local MAG_SLIDE = 0.16 -- studs the old mag slides down the well before it falls
local BRASS = Color3.fromRGB(190, 150, 70)
local SHELL_RED = Color3.fromRGB(150, 30, 26)

-- After-shot action: bolt / pump cycle or slide kick.
type Action = { kind: "bolt" | "pump" | "slide", start: number, length: number, lockOpen: boolean }

-- A part flying free in world space (dropped mag, casing): drawn by hand at
-- real gravity, no physics.
type Flyer = {
	part: BasePart,
	start: number,
	from: CFrame,
	velocity: Vector3,
	spin: Vector3, -- radians per second
	lifetime: number,
}

local function isMagName(name: string): boolean
	local lower = string.lower(name)
	if string.sub(lower, 1, 3) ~= "mag" then
		return false
	end
	-- Not a magnifier, mag release or magwell.
	return string.find(lower, "release", 1, true) == nil
		and string.find(lower, "well", 1, true) == nil
		and string.find(lower, "nif", 1, true) == nil
end

local function isLidName(name: string): boolean
	local lower = string.lower(name)
	return string.find(lower, "lid", 1, true) ~= nil
		or string.find(lower, "feedcover", 1, true) ~= nil
		or string.find(lower, "topcover", 1, true) ~= nil
end

-- Parts inside a mod sub-model (GunModel puts each fitted part in a Model
-- with a "Path" attribute).
local function modPath(part: BasePart): string?
	local node: Instance? = part.Parent
	while node ~= nil and node:IsA("Model") do
		local path = node:GetAttribute("Path")
		if typeof(path) == "string" then
			return path
		end
		node = node.Parent
	end
	return nil
end

-- Half the part's height along handle-space Y.
local function halfHeight(offset: CFrame, size: Vector3): number
	return (
		math.abs(offset.RightVector.Y) * size.X
		+ math.abs(offset.UpVector.Y) * size.Y
		+ math.abs(offset.LookVector.Y) * size.Z
	) / 2
end

local function flyerPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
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
	p.Parent = parent
	return p
end

-- A loose copy of a gun part (dropped or held mag): no attachments, no physics.
local function looseCopy(source: BasePart): BasePart
	local copy = source:Clone()
	for _, d in copy:GetChildren() do
		if d:IsA("Attachment") then
			d:Destroy()
		end
	end
	copy.Anchored = true
	copy.CanCollide = false
	copy.CanQuery = false
	copy.CanTouch = false
	copy.CastShadow = false
	copy.LocalTransparencyModifier = 0
	return copy
end

local function noise3(t: number, seed: number): Vector3
	return Vector3.new(
		math.noise(t * 1.7, seed, 0.3),
		math.noise(t * 1.9, seed + 5.1, 0.7),
		math.noise(t * 1.5, seed + 9.7, 0.1)
	)
end

-- Handle-space unit vector of a GunParts axis.
local function axisVector(axis: GunParts.Axis): Vector3
	return if axis == "X" then Vector3.xAxis elseif axis == "Y" then Vector3.yAxis else Vector3.zAxis
end

-- `fireMode`: the gun's current fire mode, for the selector's starting position.
function WeaponAnims.new(vm: Viewmodel.Viewmodel, itemId: string, fireMode: string?): Anims
	local gun = vm.gun
	-- Rack / slide travel in studs (towards the shooter, +Z in handle space).
	local TRAVEL: { [string]: number } = {
		handle = GunParts.travel(itemId, "handle"),
		carrier = GunParts.travel(itemId, "carrier"),
		slide = GunParts.travel(itemId, "slide"),
		bolt = GunParts.travel(itemId, "bolt"),
		pump = GunParts.travel(itemId, "pump"),
	}
	local boltLiftMotion = GunParts.motion(itemId, "BoltHandle")
	local BOLT_LIFT = if boltLiftMotion then boltLiftMotion.amount else math.rad(60)
	local stats = Weapons.get(itemId)
	local style: WeaponAnim.Style = if stats then WeaponAnim.styleOf(stats :: any) else "rifle"
	local profile: WeaponAnim.Profile = if stats
		then WeaponAnim.profileOf(stats :: any)
		else WeaponAnim.DEFAULT_PROFILES[style]
	local spec = WeaponAnim.STYLES[style]
	local chamberTime = if stats then stats.chamberTime else 0.5
	local pumpTime = if stats then stats.pumpTime or 0.8 else 0.8
	local shellSeconds = if stats then stats.reloadTime else 0.5
	local def = Items.get(itemId)
	local inertia = WeaponAnim.inertia(if def then def.weight else 3, if stats then stats.ergonomics else 50)
	local kickScale = math.sqrt(inertia)
	-- Heavier guns come up a little slower.
	local drawSeconds = spec.draw * math.clamp(inertia, 0.85, 1.25)

	-- Springs: the reload hold (weight-tuned), impact kicks, camera.
	local poseFreq, poseDamping = WeaponAnim.poseSpring(inertia)
	local raiseSpring = WeaponAnim.spring(poseFreq, poseDamping)
	local kickFreq = 9 / kickScale
	local kickPitch = WeaponAnim.spring(kickFreq, 0.35)
	local kickRoll = WeaponAnim.spring(kickFreq * 0.8, 0.35)
	local kickZ = WeaponAnim.spring(kickFreq, 0.4)
	local camPitch = WeaponAnim.spring(6, 0.4)
	local camRoll = WeaponAnim.spring(5, 0.4)

	-- Rig: which parts are what. Exact names (roles) first.
	local roles = gun.roles
	local function role(name: GunParts.Role): { number }
		return roles[name] or {}
	end
	-- The part that is named the role itself (pieces under it follow it).
	local function roleRoot(name: GunParts.Role): number?
		local list = role(name)
		for _, i in list do
			if gun.parts[i].Name == name then
				return i
			end
		end
		return list[1]
	end
	-- A Magazine mesh that never leaves the gun (the M12's tube) is no mag.
	local magFixed = GunParts.fixedOnGun(itemId, "Magazine")
	local magParts: { number } = if magFixed then {} else table.clone(role("Magazine"))
	local exactMag = #magParts > 0
	local chargeParts: { number } = table.clone(role("ChargingHandle"))
	local lidParts: { number } = {}
	local portOffset: CFrame? = nil
	local largestMag = 0
	local magRef = 0
	if exactMag then
		magRef = roleRoot("Magazine") or magParts[1]
	end
	local portPoint = gun.port
	if portPoint ~= nil then
		local at = (gun.offsets[portPoint.index] * portPoint.offset).Position
		portOffset = CFrame.new(at + Vector3.new(0.02, 0, 0))
	end
	for i, p in gun.parts do
		local path = modPath(p)
		local move = p:GetAttribute("Move")
		if path == nil and exactMag then
			if table.find(magParts, i) ~= nil then
				continue
			end
		end
		if path == nil and not exactMag and not magFixed and (move == "Mag" or isMagName(p.Name)) then
			table.insert(magParts, i)
			local volume = p.Size.X * p.Size.Y * p.Size.Z
			if volume > largestMag then
				largestMag, magRef = volume, i
			end
		elseif path == "charging" or (path == nil and string.find(p.Name, "Charging", 1, true) ~= nil) then
			if table.find(chargeParts, i) == nil then
				table.insert(chargeParts, i)
			end
		elseif path == nil and (p.Name == "Port" or p.Name == "EjectionPort") and portOffset == nil then
			portOffset = gun.offsets[i] * CFrame.new(p.Size.X / 2 + 0.02, 0, 0)
		elseif path == nil and isLidName(p.Name) then
			table.insert(lidParts, i)
		end
	end
	local boltParts = gun.moving.Bolt or {}
	local slideParts = gun.moving.Slide or {}
	local pumpParts = gun.moving.Pump or {}
	-- Detail-rework pieces (empty on older art).
	local carrierParts = role("Bolt") -- the carrier seen in the port (AR, SR, DU-45, VK)
	-- What moves it: the handle and the shots, the pump (M12), or the bolt
	-- handle (B-338, where it is one of the boltParts already).
	local carrierDriver = GunParts.carrierDriver(itemId)
	local actionReleaseParts = role("ActionRelease")
	local catchParts = role("BoltCatch")
	local releaseParts = role("MagRelease")
	local selectorParts = role("Selector")
	local triggerParts = role("Trigger")
	local slideStopParts = role("SlideStop")
	local portGateParts = role("LoadingPort")
	-- A part's pivot in handle space: the art origin (MeshPart PivotOffset)
	-- when the import kept it, else `fallback` (default the part's centre).
	-- Batch-2 imports put every pivot at the model origin: not a hinge.
	local artPivots = GunParts.artPivots(itemId)
	local function pivotOf(i: number, fallback: Vector3?): Vector3
		local p = gun.parts[i]
		if artPivots and p.PivotOffset ~= CFrame.identity then
			return (gun.offsets[i] * p.PivotOffset).Position
		end
		return fallback or gun.offsets[i].Position
	end
	local function rolePivot(name: GunParts.Role): Vector3
		local i = roleRoot(name)
		if i == nil then
			return Vector3.zero
		end
		local fallback: Vector3? = nil
		if name == "Trigger" then
			-- Without the art pivot: the blade's top (where its pin is).
			fallback = gun.offsets[i].Position
				+ Vector3.new(0, halfHeight(gun.offsets[i], gun.parts[i].Size), 0)
		end
		return pivotOf(i, fallback)
	end
	-- Handle-space move of a role part at `amount` (0..1, may overshoot) of its motion.
	local function motionFrame(name: GunParts.Role, amount: number, scale: number?): CFrame?
		local m = GunParts.motion(itemId, name)
		if m == nil then
			return nil
		end
		local v = m.amount * amount * (scale or 1)
		if m.kind == "slide" then
			return CFrame.new(axisVector(m.axis) * v)
		end
		local pivot = rolePivot(name)
		return CFrame.new(pivot) * CFrame.fromAxisAngle(axisVector(m.axis), v) * CFrame.new(-pivot)
	end
	-- Rack target parts per profile, with fallbacks.
	local rackKind: string = if profile.rack == "slideRelease"
		then "slide"
		elseif profile.rack == "boltAction" then "bolt"
		elseif profile.rack == "pump" then "pump"
		else "handle"
	-- Whether working the action (rack, chamber check, pump stroke) drags
	-- the Bolt mesh along: an AR / VK handle, or the M12's action bars.
	local carrierFollowsRack = (rackKind == "handle" and carrierDriver == "handle")
		or (rackKind == "pump" and carrierDriver == "pump")
	local rackParts: { number } = if rackKind == "bolt"
		then boltParts
		elseif rackKind == "slide" then slideParts
		elseif rackKind == "pump" then pumpParts
		else chargeParts
	if #rackParts == 0 and rackKind == "handle" then
		rackParts = if #boltParts > 0 then boltParts else slideParts
	end
	local function centre(list: { number }): CFrame?
		if #list == 0 then
			return nil
		end
		local sum = Vector3.zero
		for _, i in list do
			sum += gun.offsets[i].Position
		end
		return CFrame.new(sum / #list)
	end
	local rackPoint = centre(rackParts) or CFrame.new(0, 0.15, 0.3)
	-- The bolt knob: the bolt piece furthest to the right. A single
	-- BoltHandle mesh (rework): its right-hand end.
	local knob: CFrame? = nil
	local handleRoot = roleRoot("BoltHandle")
	if handleRoot ~= nil then
		local o = gun.offsets[handleRoot]
		local size = gun.parts[handleRoot].Size
		local halfX = (
			math.abs(o.RightVector.X) * size.X
			+ math.abs(o.UpVector.X) * size.Y
			+ math.abs(o.LookVector.X) * size.Z
		) / 2
		knob = CFrame.new(o.Position + Vector3.new(halfX * 0.85, 0, 0))
	else
		for _, i in boltParts do
			local o = gun.offsets[i]
			if knob == nil or o.Position.X > (knob :: CFrame).Position.X then
				knob = CFrame.new(o.Position)
			end
		end
	end
	local boreY = (gun.offsets[gun.muzzle.index] * gun.muzzle.offset).Position.Y
	local boltPivot = CFrame.new(0, boreY, 0)
	-- The rework's BoltHandle turns about its own origin (on the bore line).
	if handleRoot ~= nil and gun.parts[handleRoot].PivotOffset ~= CFrame.identity then
		local pivot = pivotOf(handleRoot)
		boltPivot = CFrame.new(pivot.X, pivot.Y, 0)
	end
	local magSeat = if magRef > 0 then gun.offsets[magRef] else nil
	local magHalf = if magRef > 0 then halfHeight(gun.offsets[magRef], gun.parts[magRef].Size) else 0.2
	local port = portOffset or CFrame.new(0.12, math.max(0.02, boreY), -0.05)
	local gateRoot = roleRoot("LoadingPort")
	local loadingPort = if gateRoot ~= nil
		then CFrame.new(gun.offsets[gateRoot].Position)
		else CFrame.new(0, -0.17, -0.25)
	-- Magazine well opening (rig point MagWell): the old mag slides out and the
	-- new one rocks in about it, along the well's axis.
	local well: Vector3? = nil
	local wellPoint = gun.magWell
	if wellPoint ~= nil then
		well = (gun.offsets[wellPoint.index] * wellPoint.offset).Position
	end
	-- Out of the well (handle space, unit): down the mag's own axis, or from
	-- the opening through the seated mag's centre when the rig has MagWell.
	local wellOut = Vector3.new(0, -1, 0)
	-- Feed cover hinge: the rear edge of the lid.
	local lidCentre = centre(lidParts)
	local lidHinge = if lidCentre ~= nil
		then lidCentre * CFrame.new(0, 0, gun.parts[lidParts[1]].Size.Z / 2)
		else CFrame.new(0, 0.15, 0.2)

	-- Support-hand anchors (handle space; the pouch moves with the camera).
	local leftRest = vm.leftRest
	local rightRest = vm.rightRest
	if magSeat ~= nil then
		local seatCf = magSeat :: CFrame
		wellOut = -seatCf.UpVector
		local w = well
		if w ~= nil then
			local d = seatCf.Position - w
			if d.Magnitude > 0.02 and d.Unit.Y < -0.5 then
				wellOut = d.Unit
			end
		end
	end
	-- A magazine on top of the gun lifts off upwards, held from above.
	local topMag = GunParts.topMag(itemId)
	local magSide = if topMag then -1 else 1
	if topMag then
		wellOut = Vector3.new(0, 1, 0)
	end
	local magBelow: CFrame? = nil
	if magSeat ~= nil then
		local w = well
		if topMag then
			magBelow = CFrame.new(0, 0.3, 0.08) * magSeat * CFrame.Angles(math.rad(-10), 0, 0)
		elseif w ~= nil then
			-- Rocked in about the well opening (feed lips first), below it.
			magBelow = CFrame.new(wellOut * 0.42 + Vector3.new(0, 0, 0.06))
				* CFrame.new(w)
				* CFrame.Angles(math.rad(14), 0, 0)
				* CFrame.new(-w)
				* magSeat
		else
			magBelow = CFrame.new(0, -0.42, 0.06) * magSeat * CFrame.Angles(math.rad(14), 0, 0)
		end
	end
	local function handUnder(at: CFrame): Vector3
		return at.Position - Vector3.new(0, (magHalf + 0.06) * magSide, 0)
	end
	local anchorMag = if magSeat ~= nil
		then handUnder(magSeat)
		else leftRest.Position + Vector3.new(0, -0.3, 0.2)
	local anchorBelow = if magBelow ~= nil
		then handUnder(magBelow)
		else anchorMag - Vector3.new(0, 0.4, -0.06)
	local rackHand = if profile.rack == "sideHandle"
		then rackPoint * CFrame.new(0.1, -0.03, 0.04)
		elseif profile.rack == "hook" then rackPoint * CFrame.new(-0.04, 0.05, 0)
		else rackPoint * CFrame.new(0, 0.06, 0.04)
	local anchors: { [Anchor]: Vector3 } = {
		rest = leftRest.Position,
		mag = anchorMag,
		below = anchorBelow,
		pouch = Vector3.zero, -- set per frame
		rack = rackHand.Position,
		catch = if roleRoot("BoltCatch") ~= nil
			then rolePivot("BoltCatch") + Vector3.new(-0.06, 0, 0)
			elseif well ~= nil then (well :: Vector3) + Vector3.new(-0.1, 0.04, 0.02)
			elseif magSeat ~= nil then magSeat.Position + Vector3.new(-0.1, magHalf - 0.02, -0.02)
			else Vector3.new(-0.1, 0.02, 0),
		top = if profile.reload == "belt"
			then lidHinge.Position + Vector3.new(0, 0.1, -0.12)
			else rackPoint.Position + Vector3.new(0, 0.12, 0.02),
	}

	local alive = true
	local now0 = os.clock()
	local drawStart = now0
	local holsterStart: number? = nil
	local inspectStart: number? = nil
	local magCheckStart: number? = nil
	local chamberCheckStart: number? = nil
	local flickStart: number? = nil
	local twitchStart: number? = nil
	local plan: WeaponAnim.Plan? = nil
	local reloadStart = 0
	local abortAt: number? = nil
	local nextEvent = 1
	local magDropped = false
	local slideLocked = false
	local chamberedNow = true
	local shellsOn = false
	local shellsFromEmpty = false
	local shellsIn = 0
	local shellStart = 0
	local shellHold = 0
	local lastShellU = 0
	local lastPoseNow = now0
	local frameNow = -1
	local frameCached: WeaponAnim.ReloadFrame? = nil
	-- After-shot action: bolt / pump cycle or slide kick.
	local action: Action? = nil
	-- Rework parts: AR / SR carrier held back on empty (until the catch slap
	-- or the handle release), trigger pull, release press, selector turn,
	-- slide stop, loading gate.
	local carrierLocks = profile.rack == "boltCatch" and #carrierParts > 0
	local boltLocked = false
	local boltReleasedAt: number? = nil
	local triggerAt: number? = nil
	local releaseAt: number? = nil
	local startMode: string? = fireMode
	if startMode == nil and stats ~= nil and stats.fireModes ~= nil then
		startMode = stats.fireModes[1]
	end
	local selectorFrom = GunParts.selectorTurn(itemId, startMode)
	local selectorTo = selectorFrom
	local selectorAt: number? = nil
	local slideStopUp = 0
	local lastOverlayNow = now0

	local flyers: { Flyer } = {}
	local casingCount = 0
	local shellProp: Part? = nil
	local heldCopy: { BasePart }? = nil -- the old mag held aside (tactical)
	local lastHandle = CFrame.identity -- world handle CFrame of the last frame
	local lastMagPose: CFrame? = nil -- handle-space pose of the mag ref last frame

	local function flyerParent(): Instance
		return Workspace.CurrentCamera or Workspace
	end

	-- A hit on the gun: degrees of pitch / roll, studs back; and the camera.
	local function impact(pitch: number, roll: number, back: number, cameraPitch: number, cameraRoll: number)
		WeaponAnim.springKick(kickPitch, pitch * kickScale)
		WeaponAnim.springKick(kickRoll, roll * kickScale)
		WeaponAnim.springKick(kickZ, back * kickScale)
		WeaponAnim.springKick(camPitch, cameraPitch)
		WeaponAnim.springKick(camRoll, cameraRoll)
	end

	-- A brass casing out of the ejection port, flung right and up.
	local function eject()
		if not alive or casingCount >= MAX_CASINGS then
			return
		end
		local from = lastHandle * port
		local right = from.RightVector
		local caliberShell = style == "shotgun"
		local size = if caliberShell then Vector3.new(0.09, 0.09, 0.24) else Vector3.new(0.045, 0.045, 0.13)
		local p = flyerPart("Casing", size, if caliberShell then SHELL_RED else BRASS, flyerParent())
		p.CFrame = from
		casingCount += 1
		local rng = Random.new()
		table.insert(flyers, {
			part = p,
			start = os.clock(),
			from = from,
			velocity = right * rng:NextNumber(5, 7.5)
				+ from.UpVector * rng:NextNumber(4, 6)
				+ from.LookVector * rng:NextNumber(-1.5, 0.5),
			spin = Vector3.new(rng:NextNumber(-20, 20), rng:NextNumber(-25, 25), rng:NextNumber(-20, 20)),
			lifetime = WeaponAnim.CASING_LIFETIME,
		})
	end

	-- The old mag falls away: copies of the mag parts, dropped in the world
	-- from where they slid to, moving down the well and tumbling.
	local function dropMag()
		local seat = magSeat
		if magDropped or #magParts == 0 or seat == nil then
			return
		end
		magDropped = true
		local at = lastMagPose or seat
		local rel = at * seat:Inverse()
		local down = (lastHandle.Rotation * at.Rotation).UpVector * -1
		local rng = Random.new()
		local velocity = down * rng:NextNumber(2.5, 3.5)
			+ lastHandle.RightVector * rng:NextNumber(-0.4, 0.4)
			+ Vector3.new(0, -0.5, 0)
		local spin = Vector3.new(rng:NextNumber(2, 5), rng:NextNumber(-1, 1), rng:NextNumber(-2.5, 2.5))
		for _, i in magParts do
			local copy = looseCopy(gun.parts[i])
			local cf = lastHandle * rel * gun.offsets[i]
			copy.CFrame = cf
			copy.Parent = flyerParent()
			table.insert(flyers, {
				part = copy,
				start = os.clock(),
				from = cf,
				velocity = velocity,
				spin = spin,
				lifetime = WeaponAnim.DROP_LIFETIME,
			})
		end
	end

	local function stepFlyers(now: number)
		for i = #flyers, 1, -1 do
			local f = flyers[i]
			local t = now - f.start
			if t >= f.lifetime then
				if f.part.Name == "Casing" then
					casingCount -= 1
				end
				f.part:Destroy()
				table.remove(flyers, i)
			else
				local pos = f.from.Position
					+ Vector3.new(f.velocity.X * t, WeaponAnim.fall(t, f.velocity.Y), f.velocity.Z * t)
				local spin = f.spin * t
				f.part.CFrame = CFrame.new(pos) * f.from.Rotation * CFrame.Angles(spin.X, spin.Y, spin.Z)
			end
		end
	end

	-- The old mag held aside while the new one goes in (tactical reload).
	local function showHeld(at: CFrame?)
		local seat = magSeat
		if at == nil or seat == nil then
			local copy = heldCopy
			if copy ~= nil then
				for _, p in copy do
					p.LocalTransparencyModifier = 1
				end
			end
			return
		end
		local copy = heldCopy
		if copy == nil then
			local list: { BasePart } = {}
			for _, i in magParts do
				local c = looseCopy(gun.parts[i])
				c.Name = "HeldMag"
				c.Parent = gun.model
				table.insert(list, c)
			end
			heldCopy = list
			copy = list
		end
		local rel = lastHandle * at * seat:Inverse()
		for n, i in magParts do
			local p = (copy :: { BasePart })[n]
			p.CFrame = rel * gun.offsets[i]
			p.LocalTransparencyModifier = 0
		end
	end

	local function onEvent(name: WeaponAnim.EventName)
		local jolt = spec.jolt
		if name == "magRelease" then
			releaseAt = os.clock()
			Audio.foley("mag_release")
			impact(0.2, -0.6, 0, 0, 0.1)
		elseif name == "magDrop" then
			dropMag()
			Audio.foley("mag_out")
			impact(0.4, 1.2, 0, 0.05, 0.25)
		elseif name == "magOut" then
			Audio.foley("mag_out")
			impact(-0.6, 0.4, 0, -0.05, 0.1)
		elseif name == "magGrab" or name == "stow" then
			Audio.foley("mag_pouch")
		elseif name == "magSeat" then
			Audio.foley("mag_in")
			impact(jolt, 0.5, -0.006, 0.25 * jolt, 0.2)
		elseif name == "tap" then
			Audio.foley("mag_tap")
			impact(0.6 * jolt, 0, 0, 0.12 * jolt, 0)
		elseif name == "tug" then
			impact(-0.5 * jolt, 0, 0.004, -0.06 * jolt, 0)
		elseif name == "handleBack" then
			Audio.foley("charging_handle")
			impact(-0.5, 0.3, 0.01, -0.05, 0)
		elseif name == "hook" then
			impact(0.3, 0, 0, 0, 0)
		elseif name == "handleRelease" or name == "boltRelease" or name == "slideRelease" then
			Audio.foley(
				if name == "boltRelease"
					then "bolt_catch"
					elseif name == "slideRelease" then "slide_release"
					else "bolt_forward"
			)
			if name == "slideRelease" then
				slideLocked = false
			elseif boltLocked then
				-- Catch slapped / handle let go: the carrier slams home.
				boltLocked = false
				boltReleasedAt = os.clock()
			end
			impact(0.9 * jolt, -0.8, -0.02, 0.3 * jolt, -0.35)
		elseif name == "boltBack" then
			Audio.foley("bolt_back")
			impact(-0.4, 0.5, 0.01, 0, 0.05)
		elseif name == "boltForward" then
			Audio.foley("bolt_forward")
			impact(0.6, -0.5, -0.01, 0.1, -0.1)
		elseif name == "lidOpen" then
			Audio.foley("lid_open")
			impact(-0.4, 0, 0, 0, 0)
		elseif name == "lidSlap" then
			Audio.foley("lid_close")
			impact(-jolt, 0.6, 0, -0.3 * jolt, 0.3)
		elseif name == "beltIn" then
			Audio.foley("mag_in")
			impact(0.3, 0, 0, 0, 0)
		elseif name == "pump" then
			Audio.foley("pump")
		end
	end

	local self = {} :: Anims
	self.style = style
	self.profile = profile
	self.inertia = inertia

	local function clearLooks()
		inspectStart = nil
		magCheckStart = nil
		chamberCheckStart = nil
	end

	function self.reloadStarted(_self: Anims, kind: string?, seconds: number?, chambered: boolean)
		local k = WeaponAnim.kindFor(kind, chambered)
		local length = seconds
		if length == nil then
			length = if k == "rack"
				then chamberTime
				else (if stats then stats.reloadTime else 2.4) + (if k == "empty" then chamberTime else 0)
		end
		plan = WeaponAnim.reloadPlan(k, length :: number, chamberTime, profile, slideLocked)
		reloadStart = os.clock()
		abortAt = nil
		nextEvent = 1
		magDropped = false
		clearLooks()
	end

	function self.reloadEnded(_self: Anims)
		local p = plan
		if p ~= nil and os.clock() - reloadStart < p.total - 0.05 and abortAt == nil then
			abortAt = os.clock() -- cut short: settle back quickly
		end
	end

	function self.setLoadingShells(_self: Anims, on: boolean)
		if on and not shellsOn then
			shellStart = os.clock()
			shellsFromEmpty = not chamberedNow
			shellsIn = 0
			lastShellU = 0
			clearLooks()
		elseif not on and shellsOn and shellsFromEmpty and shellsIn > 0 then
			-- Loaded into an empty gun: work the pump to chamber one.
			action = { kind = "pump", start = os.clock() + 0.12, length = pumpTime, lockOpen = false }
			task.delay(0.12, function()
				if alive then
					Audio.foley("pump")
				end
			end)
		end
		shellsOn = on
	end

	function self.shellLoaded(_self: Anims)
		-- The server starts the next shell now: restart the hand's loop.
		shellStart = os.clock()
		shellsIn += 1
		lastShellU = 0
	end

	function self.fired(_self: Anims, mode: string, dry: boolean)
		clearLooks()
		shellsOn = false
		local t = os.clock()
		triggerAt = t
		-- The selector is wherever the mode says (e.g. switched while holstered).
		local turn = GunParts.selectorTurn(itemId, mode)
		if selectorAt == nil and turn ~= selectorTo then
			selectorFrom, selectorTo = turn, turn
		end
		if mode == "bolt" then
			action = { kind = "bolt", start = t + 0.12, length = pumpTime, lockOpen = false }
			task.delay(0.12, function()
				if alive then
					Audio.foley("bolt_back")
				end
			end)
			task.delay(0.12 + pumpTime * 0.45, function()
				eject()
			end)
			task.delay(0.12 + pumpTime * 0.6, function()
				if alive then
					Audio.foley("bolt_forward")
				end
			end)
		elseif mode == "pump" then
			action = { kind = "pump", start = t + 0.1, length = pumpTime, lockOpen = false }
			task.delay(0.1, function()
				if alive then
					Audio.foley("pump")
				end
			end)
			task.delay(0.1 + pumpTime * 0.4, function()
				eject()
			end)
		else
			action = { kind = "slide", start = t, length = SLIDE_KICK_SECONDS, lockOpen = dry }
			if dry and #slideParts > 0 then
				slideLocked = true
			end
			if dry and carrierLocks then
				boltLocked = true
				boltReleasedAt = nil
			end
			eject()
		end
	end

	function self.setChambered(_self: Anims, chambered: boolean)
		chamberedNow = chambered
		if chambered then
			slideLocked = false
			if boltLocked then
				boltLocked = false
				boltReleasedAt = os.clock()
			end
		end
	end

	local function idle(): boolean
		return plan == nil and not shellsOn and holsterStart == nil
	end

	function self.inspect(_self: Anims)
		if idle() then
			clearLooks()
			inspectStart = os.clock()
			Audio.foley("inspect")
		end
	end

	function self.magCheck(_self: Anims)
		if idle() then
			clearLooks()
			magCheckStart = os.clock()
			Audio.foley("mag_check")
		end
	end

	function self.chamberCheck(_self: Anims)
		if idle() then
			clearLooks()
			chamberCheckStart = os.clock()
			Audio.foley("chamber_check")
		end
	end

	function self.fireModeSwitched(_self: Anims, mode: string?)
		flickStart = os.clock()
		if mode ~= nil then
			local now = os.clock()
			local from = selectorFrom
			local at = selectorAt
			if at ~= nil then
				from = from + (selectorTo - from) * GunParts.selectorBlend(now - at)
			else
				from = selectorTo
			end
			selectorFrom, selectorTo, selectorAt = from, GunParts.selectorTurn(itemId, mode), now
		end
		impact(0, -0.4, 0, 0, 0)
	end

	function self.dryFire(_self: Anims)
		twitchStart = os.clock()
		triggerAt = twitchStart
		impact(0.35, 0, 0.004, 0.04, 0)
	end

	function self.holster(_self: Anims): number
		if holsterStart == nil then
			holsterStart = os.clock()
			clearLooks()
			Audio.foley("holster")
		end
		return spec.holster
	end

	function self.cancelLooks(_self: Anims)
		clearLooks()
	end

	-- A holster the server never answered (no switch came): draw again.
	local function checkHolster(now: number)
		local h = holsterStart
		if h ~= nil and now - h > spec.holster + 1.5 then
			holsterStart = nil
			drawStart = now
		end
	end

	function self.blocksFire(_self: Anims): boolean
		local now = os.clock()
		checkHolster(now)
		return holsterStart ~= nil or now - drawStart < drawSeconds * 0.8
	end

	function self.blocksAim(_self: Anims): boolean
		return holsterStart ~= nil or shellsOn
	end

	-- How much of the reload is still shown (1, or fading after an abort).
	local function reloadScale(now: number): number
		local a = abortAt
		if a == nil then
			return 1
		end
		return 1 - WeaponAnim.ease(WeaponAnim.window(now, a, a + 0.25))
	end

	-- The reload frame at `now` (sampled once per frame; fires its events).
	local function reloadFrame(now: number): WeaponAnim.ReloadFrame?
		if now == frameNow then
			return frameCached
		end
		frameNow = now
		frameCached = nil
		local p = plan
		if p == nil then
			return nil
		end
		local t = now - reloadStart
		local scale = reloadScale(now)
		if t >= p.total or scale <= 0 then
			-- Anything not yet played (a frame hitch at the end) still lands.
			if abortAt == nil then
				while nextEvent <= #p.events do
					onEvent(p.events[nextEvent].name)
					nextEvent += 1
				end
			end
			plan = nil
			abortAt = nil
			return nil
		end
		if abortAt == nil then
			while nextEvent <= #p.events and p.events[nextEvent].at <= t do
				onEvent(p.events[nextEvent].name)
				nextEvent += 1
			end
		end
		local f = WeaponAnim.sampleReload(p, t)
		if abortAt ~= nil then
			f.raise *= scale
			f.tiltPitch *= scale
			f.tiltRoll *= scale
			for anchor, w in f.hand do
				f.hand[anchor] = w * scale
			end
			f.hand.rest = (f.hand.rest or 0) + (1 - scale)
			f.handPull *= scale
			f.handLift *= scale
			f.slap *= scale
			f.thumb *= scale
			f.rack *= scale
			f.boltLift *= scale
			f.rightOnBolt *= scale
			f.lid *= scale
			-- The swap never happened: the old mag is still in.
			f.oldMag = "gun"
			f.oldSlide = 0
			f.newMag = "none"
		end
		frameCached = f
		return f
	end

	function self.pose(_self: Anims, now: number): CFrame
		local dt = math.clamp(now - lastPoseNow, 0, 0.1)
		lastPoseNow = now
		local pose = CFrame.identity
		checkHolster(now)
		-- Draw / holster: from (to) low right, rolled over; the draw swings
		-- a little past ready and settles.
		local away = WeaponAnim.drawAway(now - drawStart, drawSeconds)
		local h = holsterStart
		if h ~= nil then
			away = math.max(away, WeaponAnim.holsterAway(now - h, spec.holster))
		end
		if math.abs(away) > 1e-4 then
			pose *= CFrame.new(0.06 * away, -0.5 * away, 0.15 * away) * CFrame.Angles(
				math.rad(-40) * away,
				math.rad(15) * away,
				math.rad(30) * away
			)
		end

		-- Reload hold (through the weight-tuned spring), shell loading hold.
		local f = reloadFrame(now)
		shellHold = WeaponAnim.window(shellHold + (if shellsOn then dt else -dt) / 0.25, 0, 1)
		local target = if f then f.raise else 0
		if f ~= nil and spec.rack == "handle" then
			-- Working the catch / charging handle: bring the gun down towards
			-- the hip first so the support arm reaches it low, not across the
			-- camera (Studio check: the slap filled the screen when held high).
			local onAction = math.max(f.hand.catch or 0, f.hand.rack or 0)
			target *= 1 - 0.9 * onAction
		end
		if shellHold > 0 then
			target = math.max(target, WeaponAnim.ease(shellHold))
		end
		local raise = WeaponAnim.springStep(raiseSpring, target, dt)
		if math.abs(raise) > 1e-4 then
			pose *= CFrame.new(spec.x * raise, spec.y * raise, spec.z * raise) * CFrame.Angles(
				math.rad(spec.pitch) * raise,
				math.rad(spec.yaw) * raise,
				math.rad(spec.roll) * raise
			)
			-- Hands busy: the gun is never perfectly still.
			local drift = noise3(now * 0.6, 3) * math.clamp(raise, 0, 1)
			pose *= CFrame.Angles(math.rad(0.8) * drift.X, math.rad(0.5) * drift.Y, math.rad(0.8) * drift.Z)
		end
		if f ~= nil then
			local hold = math.clamp(raise, 0, 1)
			pose *= CFrame.Angles(math.rad(8) * f.tiltPitch * hold, 0, math.rad(10) * f.tiltRoll * hold)
		end

		-- Impact kicks.
		local kp = WeaponAnim.springStep(kickPitch, 0, dt)
		local kr = WeaponAnim.springStep(kickRoll, 0, dt)
		local kz = WeaponAnim.springStep(kickZ, 0, dt)
		WeaponAnim.springStep(camPitch, 0, dt)
		WeaponAnim.springStep(camRoll, 0, dt)
		pose *= CFrame.new(0, 0.004 * kp, kz) * CFrame.Angles(math.rad(kp), 0, math.rad(kr))

		-- Bolt cycle: the gun rolls a little towards the working hand.
		local a = action
		if a ~= nil and a.kind == "bolt" then
			local _, _, hand = WeaponAnim.boltCycle((now - a.start) / a.length)
			pose *= CFrame.Angles(math.rad(3) * hand, 0, math.rad(-8) * hand)
		end

		-- Selector flick: a hint of roll as the thumb pushes.
		local fs = flickStart
		if fs ~= nil then
			local flick = WeaponAnim.thumbFlick(now - fs)
			if now - fs >= WeaponAnim.THUMB_FLICK_SECONDS then
				flickStart = nil
			end
			pose *= CFrame.Angles(0, 0, math.rad(-1.5) * flick)
		end

		-- Inspect: raised and turned towards the camera.
		local i = inspectStart
		if i ~= nil then
			local blend, turn = WeaponAnim.inspect(now - i, WeaponAnim.INSPECT_SECONDS)
			if now - i >= WeaponAnim.INSPECT_SECONDS then
				inspectStart = nil
			end
			pose *= CFrame.new(-0.1 * blend, 0.08 * blend, 0.12 * blend) * CFrame.Angles(
				math.rad(12) * blend,
				math.rad(45 + 20 * turn) * blend,
				math.rad(-15 + 25 * turn) * blend
			)
		end
		-- Mag check: rolled over so the mag faces the camera.
		local m = magCheckStart
		if m ~= nil then
			local tilt = WeaponAnim.magCheck(now - m, WeaponAnim.MAG_CHECK_SECONDS)
			if now - m >= WeaponAnim.MAG_CHECK_SECONDS then
				magCheckStart = nil
			end
			pose *= CFrame.new(0, 0.03 * tilt, 0.05 * tilt) * CFrame.Angles(
				math.rad(18) * tilt,
				0,
				math.rad(-35) * tilt
			)
		end
		-- Chamber check: rolled the other way so the ejection port (right
		-- side) faces the camera; kept right of centre and away from the eye.
		local c = chamberCheckStart
		if c ~= nil then
			local tilt = WeaponAnim.chamberCheck(now - c, WeaponAnim.CHAMBER_CHECK_SECONDS)
			if now - c >= WeaponAnim.CHAMBER_CHECK_SECONDS then
				chamberCheckStart = nil
			end
			pose *= CFrame.new(0.03 * tilt, 0.03 * tilt, -0.06 * tilt) * CFrame.Angles(
				math.rad(10) * tilt,
				math.rad(-10) * tilt,
				math.rad(28) * tilt
			)
		end
		return pose
	end

	function self.cameraOffset(_self: Anims): (number, number)
		return camPitch.x, camRoll.x
	end

	-- Mag parts posed so the reference part sits at `at` (handle space).
	local function placeMag(parts: { [number]: CFrame }, at: CFrame)
		local seat = magSeat
		if seat == nil then
			return
		end
		lastMagPose = at
		local rel = at * seat:Inverse()
		for _, i in magParts do
			parts[i] = rel * gun.offsets[i]
		end
	end

	-- A mag held by its base in the support hand: upright when seated,
	-- tilted like the one below the well once lower; `aside` shifts it off
	-- to the side (the old mag while the new one goes in).
	local function magInHand(hand: Vector3, aside: number, clampToSeat: boolean): CFrame
		local seat = magSeat :: CFrame
		local below = magBelow :: CFrame
		local span = math.max(0.05, (anchorMag.Y - anchorBelow.Y) * magSide)
		local depth = (anchorMag.Y - hand.Y) * magSide / span
		if clampToSeat and depth <= 0.02 then
			return seat
		end
		local rot = seat.Rotation:Lerp(below.Rotation, math.clamp(depth, 0, 1))
		local cf = CFrame.new(hand + Vector3.new(0, (magHalf + 0.06) * magSide, 0)) * rot
		if aside > 0 then
			cf = CFrame.new(-0.1 * aside, -0.03 * aside, 0.06 * aside)
				* cf
				* CFrame.Angles(0, 0, math.rad(25) * aside)
		end
		return cf
	end

	local function moveParts(parts: { [number]: CFrame }, list: { number }, by: CFrame)
		for _, i in list do
			parts[i] = by * gun.offsets[i]
		end
	end

	-- This frame's bolt move, for a safety lever that rides on the bolt.
	local boltNow = CFrame.identity
	local selectorOnBolt = GunParts.selectorOnBolt(itemId)
	local function boltFrame(lift: number, travel: number): CFrame
		local by = CFrame.new(0, 0, TRAVEL.bolt * travel)
			* boltPivot
			* CFrame.Angles(0, 0, BOLT_LIFT * lift)
			* boltPivot:Inverse()
		boltNow = by
		return by
	end

	-- Support hand position for a reload frame (handle space).
	local function reloadHand(f: WeaponAnim.ReloadFrame, now: number): Vector3
		local pos = Vector3.zero
		for anchor, w in f.hand do
			pos += anchors[anchor] * w
		end
		pos += Vector3.new(0, 0.035 * f.handLift, TRAVEL[rackKind] * f.handPull)
		if f.slap ~= 0 then
			local motion = if f.phase == "lidClose" then "lid" else (plan and plan.motion or profile.rack)
			if motion == "boltCatch" then
				pos += Vector3.new(0.04 * f.slap, 0, 0) -- palm wind-up out, strike in
			else
				pos += Vector3.new(0, -0.045 * f.slap, 0) -- hand comes down on it
			end
		end
		-- Micro-motion: more while it travels, a little even when holding.
		local busy = WeaponAnim.handBusy(f)
		return pos + noise3(now, 11) * (0.004 + 0.012 * busy)
	end

	function self.overlay(
		_self: Anims,
		now: number,
		camera: CFrame,
		handleLocal: CFrame,
		visible: boolean
	): Overlay?
		lastHandle = camera * handleLocal
		stepFlyers(now)
		local parts: { [number]: CFrame } = {}
		local hidden: { [number]: boolean } = {}
		local left: CFrame? = nil
		local right: CFrame? = nil
		local rightNudge = Vector3.zero
		local used = false
		boltNow = CFrame.identity
		local pouch = handleLocal:Inverse() * POUCH
		anchors.pouch = pouch.Position
		local showShell: CFrame? = nil
		local held: CFrame? = nil
		local carrier = 0 -- 0..1 of the carrier's travel this frame
		local catchPress = 0 -- 0..1 the bolt catch slapped in
		local gatePush = 0 -- 0..1 the loading gate pushed in by a shell
		local actionRelease = 0 -- 0..1 the pump's action release pressed

		-- Reload.
		local f = reloadFrame(now)
		if f ~= nil then
			used = true
			local hand = reloadHand(f, now)
			local seat = magSeat
			if seat ~= nil then
				if f.newMag == "hand" then
					placeMag(parts, magInHand(hand, 0, true))
					if f.oldMag == "hand" then
						held = magInHand(hand, f.oldAside, false)
					end
				elseif f.newMag == "well" then
					lastMagPose = seat
					if f.oldMag == "hand" then
						held = magInHand(hand, f.oldAside, false)
					end
				elseif f.oldMag == "hand" then
					placeMag(parts, magInHand(hand, f.oldAside, false))
				elseif f.oldMag == "gun" then
					if f.oldSlide > 0 then
						placeMag(parts, CFrame.new(wellOut * (MAG_SLIDE * f.oldSlide)) * seat)
					else
						lastMagPose = seat
					end
				else
					for _, i in magParts do
						hidden[i] = true
					end
				end
			end
			local motion = plan and plan.motion or profile.rack

			-- Action parts: handle / slide / bolt / pump / lid.
			if f.rack > 0 or f.boltLift > 0 then
				if motion == "boltAction" then
					moveParts(parts, boltParts, boltFrame(f.boltLift, f.rack))
				elseif motion ~= "boltCatch" then
					moveParts(parts, rackParts, CFrame.new(0, 0, TRAVEL[rackKind] * f.rack))
					if carrierFollowsRack then
						carrier = math.max(carrier, f.rack) -- the handle (or pump) drags the carrier
					end
				end
			elseif slideLocked then
				moveParts(parts, slideParts, CFrame.new(0, 0, TRAVEL.slide))
			end
			if f.lid > 0 and #lidParts > 0 then
				moveParts(
					parts,
					lidParts,
					lidHinge * CFrame.Angles(LID_OPEN * f.lid, 0, 0) * lidHinge:Inverse()
				)
			end
			if motion == "pump" then
				-- The support hand rides the pump.
				hand = (CFrame.new(0, 0, TRAVEL.pump * f.rack) * leftRest).Position
			end
			if f.rightOnBolt > 0 and knob ~= nil then
				local by = boltFrame(f.boltLift, f.rack)
				right = rightRest:Lerp(by * (knob :: CFrame), f.rightOnBolt)
			end
			if motion == "boltCatch" and f.slap > 0 then
				catchPress = f.slap
			end
			rightNudge += Vector3.new(-0.025, 0.015, 0) * f.thumb
			left = CFrame.new(hand)
		end
		showHeld(if visible then held else nil)

		-- Shells into the tube, one per server cycle; the thumb pushes each
		-- one home with a little jolt.
		if shellHold > 0 then
			used = true
			local u = if shellsOn then (now - shellStart) / shellSeconds else 1
			local down, portIn, push = WeaponAnim.shellCycle(u)
			if not shellsOn then
				down, portIn, push = 0, 0, 0
			end
			if shellsOn and lastShellU < WeaponAnim.SHELL_PUSH_AT and u >= WeaponAnim.SHELL_PUSH_AT then
				impact(0.5, 0.6, 0, 0.06, 0.08)
			end
			lastShellU = if shellsOn then u else 0
			local portHand = loadingPort * CFrame.new(0, -0.08, 0.05)
			local hand = leftRest:Lerp(portHand, WeaponAnim.ease(shellHold))
			hand = hand:Lerp(pouch, down) * CFrame.new(0, 0.05 * push, -0.08 * push)
			left = CFrame.new(hand.Position + noise3(now, 17) * (0.004 + 0.01 * down))
			if shellsOn and u > 0.3 and push < 0.95 and portIn > 0 then
				showShell = hand * CFrame.new(0, 0.08, -0.02)
			end
			if shellsOn then
				gatePush = push
			end
		end

		-- Action after a shot.
		local a = action
		if a ~= nil then
			local u = (now - a.start) / a.length
			if a.kind == "slide" then
				local travel = WeaponAnim.slideKick(now - a.start, a.length, a.lockOpen)
				if u >= 1 then
					action = nil
				end
				if travel > 0 and #slideParts > 0 then
					used = true
					moveParts(parts, slideParts, CFrame.new(0, 0, TRAVEL.slide * travel))
				end
				if rackKind == "handle" and carrierDriver == "handle" then
					carrier = math.max(carrier, travel) -- the carrier cycles, the handle stays
				end
			elseif u >= 1 then
				action = nil
			elseif u > 0 then
				used = true
				if a.kind == "bolt" then
					local lift, travel, onBolt = WeaponAnim.boltCycle(u)
					local by = boltFrame(lift, travel)
					moveParts(parts, boltParts, by)
					if knob ~= nil then
						right = rightRest:Lerp(by * knob, onBolt)
					end
				else
					local stroke = WeaponAnim.pumpCycle(u)
					local by = CFrame.new(0, 0, TRAVEL.pump * stroke)
					moveParts(parts, pumpParts, by)
					if carrierFollowsRack then
						carrier = math.max(carrier, stroke)
					end
					left = by * (left or leftRest)
				end
			end
		end
		if slideLocked and f == nil and #slideParts > 0 then
			used = true
			moveParts(parts, slideParts, CFrame.new(0, 0, TRAVEL.slide))
		end

		-- Mag check: support hand to the mag, pull it a little and look.
		local m = magCheckStart
		if m ~= nil and magSeat ~= nil then
			used = true
			local _, onMag, pull = WeaponAnim.magCheck(now - m, WeaponAnim.MAG_CHECK_SECONDS)
			local out = if well ~= nil then wellOut * 0.12 else Vector3.new(0, -0.12, 0)
			local at = CFrame.new(out * pull + Vector3.new(0, 0, 0.02 * pull)) * (magSeat :: CFrame)
			placeMag(parts, at)
			left = (left or leftRest):Lerp(CFrame.new(handUnder(at)), onMag)
		end

		-- Chamber check: the action back a little, the hand (or thumb) on it.
		local c = chamberCheckStart
		if c ~= nil then
			used = true
			local _, onAction, pull = WeaponAnim.chamberCheck(now - c, WeaponAnim.CHAMBER_CHECK_SECONDS)
			if rackKind == "bolt" then
				local by = boltFrame(onAction, pull)
				moveParts(parts, boltParts, by)
				if knob ~= nil then
					right = rightRest:Lerp(by * (knob :: CFrame), onAction)
				end
			elseif rackKind == "pump" then
				local by = CFrame.new(0, 0, TRAVEL.pump * pull)
				moveParts(parts, pumpParts, by)
				left = by * leftRest
				if carrierFollowsRack then
					carrier = math.max(carrier, pull)
				end
				-- The trigger finger presses the action release to unlock the pump.
				actionRelease = GunParts.press(now - c)
			else
				local travel = TRAVEL[rackKind] * pull
				moveParts(parts, rackParts, CFrame.new(0, 0, travel))
				if carrierFollowsRack then
					carrier = math.max(carrier, pull)
				end
				local grip = if rackKind == "slide" then anchors.top else anchors.rack
				left = leftRest:Lerp(CFrame.new(grip + Vector3.new(0, 0, travel)), onAction)
			end
			local l = left
			if l ~= nil then
				left = CFrame.new(noise3(now, 23) * 0.006 * onAction) * l
			end
		end

		-- Rework parts (exact names; none on older art).
		local dt = math.clamp(now - lastOverlayNow, 0, 0.1)
		lastOverlayNow = now
		-- Carrier: held back on empty, slams home when let go.
		local heldBack = if boltLocked then 1 else 0
		local released = boltReleasedAt
		if released ~= nil then
			if now - released >= GunParts.SLAM_SECONDS then
				boltReleasedAt = nil
			else
				heldBack = math.max(heldBack, GunParts.slam(now - released))
			end
		end
		-- (A bolt-action's Bolt already went with the bolt handle.)
		if #carrierParts > 0 and carrierDriver ~= "bolt" then
			carrier = math.max(carrier, heldBack)
			if carrier > 1e-3 then
				used = true
				local stroke = if carrierDriver == "pump" then TRAVEL.pump else TRAVEL.carrier
				moveParts(parts, carrierParts, CFrame.new(0, 0, stroke * carrier))
			end
		end
		-- Pump action release (M12): pressed while the action opens.
		if #actionReleaseParts > 0 and actionRelease > 1e-3 then
			local by = motionFrame("ActionRelease", actionRelease)
			if by ~= nil then
				used = true
				moveParts(parts, actionReleaseParts, by)
			end
		end
		-- Bolt catch: up (top out) while the carrier is held, pressed in by the slap.
		local catchTurn = heldBack - 0.6 * catchPress
		if #catchParts > 0 and math.abs(catchTurn) > 1e-3 then
			local by = motionFrame("BoltCatch", catchTurn)
			if by ~= nil then
				used = true
				moveParts(parts, catchParts, by)
			end
		end
		-- Mag release pressed at the release event.
		local ra = releaseAt
		if ra ~= nil then
			if now - ra >= GunParts.PRESS_SECONDS then
				releaseAt = nil
			elseif #releaseParts > 0 then
				local by = motionFrame("MagRelease", GunParts.press(now - ra))
				if by ~= nil then
					used = true
					moveParts(parts, releaseParts, by)
				end
			end
		end
		-- Selector at its fire-mode position, turning on a switch.
		local turn = selectorTo
		local sa = selectorAt
		if sa ~= nil then
			local b = GunParts.selectorBlend(now - sa)
			turn = selectorFrom + (selectorTo - selectorFrom) * b
			if b >= 1 then
				selectorAt = nil
				selectorFrom = selectorTo
			end
		end
		local selectorMotion = GunParts.motion(itemId, "Selector")
		if #selectorParts > 0 and math.abs(turn) > 1e-4 and selectorMotion ~= nil then
			local by = motionFrame("Selector", turn / selectorMotion.amount)
			if by ~= nil then
				used = true
				if selectorOnBolt then
					-- Back with the bolt; the shroud it sits on doesn't lift.
					by = CFrame.new(0, 0, boltNow.Position.Z) * by
				end
				moveParts(parts, selectorParts, by)
			end
		end
		-- Trigger: back on each shot and on a dry pull.
		local ta = triggerAt
		if ta ~= nil then
			if now - ta >= GunParts.TRIGGER_SECONDS then
				triggerAt = nil
			elseif #triggerParts > 0 then
				local by = motionFrame("Trigger", GunParts.triggerPull(now - ta))
				if by ~= nil then
					used = true
					moveParts(parts, triggerParts, by)
				end
			end
		end
		-- Slide stop: up while the slide is locked back, down on release.
		local stopTarget = if slideLocked then 1 else 0
		slideStopUp += math.clamp(stopTarget - slideStopUp, -dt / 0.05, dt / 0.05)
		if #slideStopParts > 0 and slideStopUp > 1e-3 then
			local by = motionFrame("SlideStop", slideStopUp)
			if by ~= nil then
				used = true
				moveParts(parts, slideStopParts, by)
			end
		end
		-- Loading gate pushed in with each shell.
		if #portGateParts > 0 and gatePush > 1e-3 then
			local by = motionFrame("LoadingPort", gatePush)
			if by ~= nil then
				used = true
				moveParts(parts, portGateParts, by)
			end
		end

		-- Selector flick and dry-fire twitch: small firing-hand moves.
		local fs = flickStart
		if fs ~= nil then
			rightNudge += Vector3.new(-0.02, 0.022, 0.006) * WeaponAnim.thumbFlick(now - fs)
		end
		local ts = twitchStart
		if ts ~= nil then
			if now - ts >= WeaponAnim.DRY_FIRE_SECONDS then
				twitchStart = nil
			else
				rightNudge += Vector3.new(0, -0.004, 0.014) * WeaponAnim.triggerTwitch(now - ts)
			end
		end
		if rightNudge.Magnitude > 1e-5 then
			used = true
			right = CFrame.new(rightNudge) * (right or rightRest)
		end

		-- The shell in the hand.
		if showShell ~= nil and visible then
			local prop: Part = shellProp
				or flyerPart("ShellInHand", Vector3.new(0.09, 0.09, 0.24), SHELL_RED, gun.model)
			shellProp = prop
			prop.CFrame = lastHandle * showShell
			prop.LocalTransparencyModifier = 0
		else
			local prop = shellProp
			if prop ~= nil then
				prop.LocalTransparencyModifier = 1
			end
		end

		if not used then
			return nil
		end
		return { parts = parts, hidden = hidden, leftHand = left, rightHand = right }
	end

	function self.destroy(_self: Anims)
		alive = false
		for _, f in flyers do
			f.part:Destroy()
		end
		table.clear(flyers)
		local prop = shellProp
		if prop ~= nil then
			prop:Destroy()
		end
		local copy = heldCopy
		if copy ~= nil then
			for _, p in copy do
				p:Destroy()
			end
		end
	end

	Audio.foley("draw")
	return self
end

return WeaponAnims
