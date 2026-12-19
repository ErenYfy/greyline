--!strict
-- Procedural first-person weapon animations on top of the viewmodel:
-- reloads (tactical / empty / rack-only) with the magazine really leaving the
-- gun (old one dropped, new one carried in by the support hand), charging
-- handle, bolt and slide work, shotgun shells one by one, bolt-action and
-- pump cycles after a shot, slide lock on empty, ejected casings, draw and
-- holster, inspect and mag check.
--
-- Timing: reloads last exactly what the server times (WeaponState.reloadSeconds,
-- i.e. Weapons reloadTime + chamberTime when empty); WeaponAnim (shared, pure)
-- splits that time into phases. Nothing here changes what the server allows.
--
-- WeaponController owns one of these per viewmodel. Each frame it calls
-- `pose` (a camera-space CFrame it multiplies into the gun's placement) and
-- `overlay` (part and hand targets for Viewmodel.render, in handle space).
--
-- Gun parts are found by name: Mag / Magazine (or Move = "Mag"), Slide, Bolt,
-- Pump (GunModel.moving), ChargingHandle (or the "charging" slot's part),
-- Port (ejection port). Anything missing falls back to hand motion only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponAnim = require(ReplicatedStorage.Shared.WeaponAnim)
local Weapons = require(ReplicatedStorage.Shared.Weapons)
local Audio = require(script.Parent.Audio)
local Viewmodel = require(script.Parent.Viewmodel)

type Overlay = Viewmodel.Overlay

export type Anims = {
	style: WeaponAnim.Style,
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
	-- Starts the holster animation; returns its length in seconds.
	holster: (self: Anims) -> number,
	cancelLooks: (self: Anims) -> (), -- stops inspect / mag check
	blocksFire: (self: Anims) -> boolean,
	blocksAim: (self: Anims) -> boolean,
	-- Camera-space offset to multiply into the gun's placement this frame.
	pose: (self: Anims, now: number) -> CFrame,
	-- Part / hand targets for Viewmodel.render. `handleLocal` is the gun's final
	-- camera-space placement; also moves the dropped mag, casings and shell.
	overlay: (self: Anims, now: number, camera: CFrame, handleLocal: CFrame, visible: boolean) -> Overlay?,
	destroy: (self: Anims) -> (),
}

local WeaponAnims = {}

-- Where the support hand goes to fetch a mag or shell: below the view, by the
-- chest rig (camera space).
local POUCH = CFrame.new(-0.25, -1.45, -0.4)
-- Rack / slide travel in studs (towards the shooter, +Z in handle space).
local TRAVEL: { [string]: number } = { handle = 0.2, slide = 0.12, bolt = 0.32, pump = 0.3 }
local BOLT_LIFT = math.rad(60)
local SLIDE_KICK_SECONDS = 0.07
local MAX_CASINGS = 24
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

function WeaponAnims.new(vm: Viewmodel.Viewmodel, itemId: string): Anims
	local gun = vm.gun
	local stats = Weapons.get(itemId)
	local style: WeaponAnim.Style = if stats then WeaponAnim.styleOf(stats :: any) else "rifle"
	local spec = WeaponAnim.STYLES[style]
	local chamberTime = if stats then stats.chamberTime else 0.5
	local pumpTime = if stats then stats.pumpTime or 0.8 else 0.8
	local shellSeconds = if stats then stats.reloadTime else 0.5

	-- Rig: which parts are what.
	local magParts: { number } = {}
	local chargeParts: { number } = {}
	local portOffset: CFrame? = nil
	local largestMag = 0
	local magRef = 0
	for i, p in gun.parts do
		local path = modPath(p)
		local move = p:GetAttribute("Move")
		if path == nil and (move == "Mag" or isMagName(p.Name)) then
			table.insert(magParts, i)
			local volume = p.Size.X * p.Size.Y * p.Size.Z
			if volume > largestMag then
				largestMag, magRef = volume, i
			end
		elseif path == "charging" or (path == nil and string.find(p.Name, "Charging", 1, true) ~= nil) then
			table.insert(chargeParts, i)
		elseif path == nil and (p.Name == "Port" or p.Name == "EjectionPort") and portOffset == nil then
			portOffset = gun.offsets[i] * CFrame.new(p.Size.X / 2 + 0.02, 0, 0)
		end
	end
	local boltParts = gun.moving.Bolt or {}
	local slideParts = gun.moving.Slide or {}
	local pumpParts = gun.moving.Pump or {}
	-- Rack target parts per style, with fallbacks.
	local rackKind = spec.rack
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
	-- The bolt knob: the bolt piece furthest to the right.
	local knob: CFrame? = nil
	for _, i in boltParts do
		local o = gun.offsets[i]
		if knob == nil or o.Position.X > (knob :: CFrame).Position.X then
			knob = CFrame.new(o.Position)
		end
	end
	local boreY = (gun.offsets[gun.muzzle.index] * gun.muzzle.offset).Position.Y
	local boltPivot = CFrame.new(0, boreY, 0)
	local magSeat = if magRef > 0 then gun.offsets[magRef] else nil
	local magHalf = if magRef > 0 then halfHeight(gun.offsets[magRef], gun.parts[magRef].Size) else 0.2
	local port = portOffset or CFrame.new(0.12, math.max(0.02, boreY), -0.05)
	local loadingPort = CFrame.new(0, -0.17, -0.25)

	local alive = true
	local now0 = os.clock()
	local drawStart = now0
	local holsterStart: number? = nil
	local inspectStart: number? = nil
	local magCheckStart: number? = nil
	local plan: WeaponAnim.Plan? = nil
	local reloadStart = 0
	local abortAt: number? = nil
	local lastPhase: WeaponAnim.PhaseName? = nil
	local magDropped = false
	local magSeated = false
	local slideLocked = false
	local shellsOn = false
	local shellStart = 0
	local shellHold = 0
	local lastShellNow = now0
	-- After-shot action: bolt / pump cycle or slide kick.
	local action: Action? = nil

	local flyers: { Flyer } = {}
	local casingCount = 0
	local shellProp: Part? = nil
	local lastHandle = CFrame.identity -- world handle CFrame of the last frame

	local function flyerParent(): Instance
		return Workspace.CurrentCamera or Workspace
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

	-- The old mag falls away: copies of the mag parts, dropped in the world.
	local function dropMag(handleWorld: CFrame)
		if magDropped or #magParts == 0 then
			return
		end
		magDropped = true
		local rng = Random.new()
		local velocity = handleWorld.UpVector * -1.5 + handleWorld.RightVector * rng:NextNumber(-0.6, 0.3)
		local spin = Vector3.new(rng:NextNumber(-3, 3), rng:NextNumber(-1, 1), rng:NextNumber(-3, 3))
		for _, i in magParts do
			local source = gun.parts[i]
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
			copy.LocalTransparencyModifier = 0
			local cf = handleWorld * gun.offsets[i]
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
		Audio.foley("mag_out")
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

	local self = {} :: Anims
	self.style = style

	function self.reloadStarted(_self: Anims, kind: string?, seconds: number?, chambered: boolean)
		local k = WeaponAnim.kindFor(kind, chambered)
		local length = seconds
		if length == nil then
			length = if k == "rack"
				then chamberTime
				else (if stats then stats.reloadTime else 2.4) + (if k == "empty" then chamberTime else 0)
		end
		plan = WeaponAnim.reloadPlan(k, length :: number, chamberTime)
		reloadStart = os.clock()
		abortAt = nil
		lastPhase = nil
		magDropped = false
		magSeated = false
		inspectStart = nil
		magCheckStart = nil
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
			inspectStart = nil
			magCheckStart = nil
		end
		shellsOn = on
	end

	function self.shellLoaded(_self: Anims)
		-- The server starts the next shell now: restart the hand's loop.
		shellStart = os.clock()
	end

	function self.fired(_self: Anims, mode: string, dry: boolean)
		inspectStart = nil
		magCheckStart = nil
		shellsOn = false
		local t = os.clock()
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
			eject()
		end
	end

	function self.setChambered(_self: Anims, chambered: boolean)
		if chambered then
			slideLocked = false
		end
	end

	function self.inspect(_self: Anims)
		if plan == nil and not shellsOn and holsterStart == nil then
			inspectStart = os.clock()
			magCheckStart = nil
			Audio.foley("inspect")
		end
	end

	function self.magCheck(_self: Anims)
		if plan == nil and not shellsOn and holsterStart == nil then
			magCheckStart = os.clock()
			inspectStart = nil
			Audio.foley("mag_check")
		end
	end

	function self.holster(_self: Anims): number
		if holsterStart == nil then
			holsterStart = os.clock()
			inspectStart = nil
			magCheckStart = nil
			Audio.foley("holster")
		end
		return spec.holster
	end

	function self.cancelLooks(_self: Anims)
		inspectStart = nil
		magCheckStart = nil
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
		return holsterStart ~= nil or now - drawStart < spec.draw * 0.8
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
		return 1 - WeaponAnim.ease(WeaponAnim.window(now, a, a + 0.2))
	end

	local function reloadFrame(now: number): WeaponAnim.ReloadFrame?
		local p = plan
		if p == nil then
			return nil
		end
		local t = now - reloadStart
		local scale = reloadScale(now)
		if t >= p.total or scale <= 0 then
			plan = nil
			abortAt = nil
			return nil
		end
		local f = WeaponAnim.sampleReload(p, t)
		if abortAt ~= nil then
			f.raise *= scale
			f.jolt *= scale
			f.handAway *= scale
			f.handWell *= scale
			f.handRack *= scale
			-- The swap never happened: the old mag is still in.
			f.magOut = false
			f.magInHand = false
			f.magInsert = 1
		end
		return f
	end

	function self.pose(_self: Anims, now: number): CFrame
		local pose = CFrame.identity
		checkHolster(now)
		-- Draw / holster: from (to) low right, rolled over.
		local away = WeaponAnim.drawAway(now - drawStart, spec.draw)
		local h = holsterStart
		if h ~= nil then
			away = math.max(away, WeaponAnim.holsterAway(now - h, spec.holster))
		end
		if away > 0 then
			pose *= CFrame.new(0.06 * away, -0.5 * away, 0.15 * away) * CFrame.Angles(
				math.rad(-40) * away,
				math.rad(15) * away,
				math.rad(30) * away
			)
		end

		-- Reload hold, shell loading hold and the seating jolt.
		local f = reloadFrame(now)
		local dt = math.clamp(now - lastShellNow, 0, 0.1)
		lastShellNow = now
		shellHold = WeaponAnim.window(shellHold + (if shellsOn then dt else -dt) / 0.25, 0, 1)
		local raise = math.max(if f then f.raise else 0, WeaponAnim.ease(shellHold))
		if raise > 0 then
			pose *= CFrame.new(spec.x * raise, spec.y * raise, spec.z * raise) * CFrame.Angles(
				math.rad(spec.pitch) * raise,
				math.rad(spec.yaw) * raise,
				math.rad(spec.roll) * raise
			)
		end
		if f ~= nil and f.jolt > 0 then
			pose *= CFrame.Angles(math.rad(spec.jolt) * f.jolt, 0, 0) * CFrame.new(0, 0.01 * f.jolt, 0)
		end

		-- Bolt cycle: the gun rolls a little towards the working hand.
		local a = action
		if a ~= nil and a.kind == "bolt" then
			local _, _, hand = WeaponAnim.boltCycle((now - a.start) / a.length)
			pose *= CFrame.Angles(math.rad(3) * hand, 0, math.rad(-8) * hand)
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
		return pose
	end

	-- Mag parts posed so the reference part sits at `at` (handle space).
	local function placeMag(parts: { [number]: CFrame }, at: CFrame)
		local seat = magSeat
		if seat == nil then
			return
		end
		local rel = at * seat:Inverse()
		for _, i in magParts do
			parts[i] = rel * gun.offsets[i]
		end
	end

	local function handUnderMag(at: CFrame): CFrame
		return CFrame.new(at.Position - Vector3.new(0, magHalf + 0.06, 0))
	end

	local function moveParts(parts: { [number]: CFrame }, list: { number }, by: CFrame)
		for _, i in list do
			parts[i] = by * gun.offsets[i]
		end
	end

	local function boltFrame(lift: number, travel: number): CFrame
		return CFrame.new(0, 0, TRAVEL.bolt * travel)
			* boltPivot
			* CFrame.Angles(0, 0, BOLT_LIFT * lift)
			* boltPivot:Inverse()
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
		local used = false
		local pouch = handleLocal:Inverse() * POUCH
		local leftRest = vm.leftRest
		local rightRest = vm.rightRest
		local showShell: CFrame? = nil

		-- Reload.
		local f = reloadFrame(now)
		if f ~= nil then
			used = true
			local phaseName = f.phase
			if phaseName ~= lastPhase then
				if phaseName == "magOut" and abortAt == nil then
					dropMag(lastHandle)
				elseif phaseName == "rack" then
					Audio.foley(
						if rackKind == "slide" and slideLocked then "slide_release" else "charging_handle"
					)
				end
				lastPhase = phaseName
			end
			local seat = magSeat
			local hand = leftRest
			if seat ~= nil then
				local below = CFrame.new(0, -0.42, 0.06) * seat * CFrame.Angles(math.rad(14), 0, 0)
				local magAt = below:Lerp(seat, f.magInsert)
				local wellHand = handUnderMag(magAt)
				hand = leftRest:Lerp(wellHand, f.handWell)
				if f.magInHand then
					if f.magInsert <= 0 then
						-- Carried up from the rig: the mag rides the hand.
						local h = hand:Lerp(pouch, f.handAway)
						magAt = CFrame.new(h.Position + Vector3.new(0, magHalf + 0.06, 0)) * below.Rotation
					end
					placeMag(parts, magAt)
				elseif f.magOut then
					for _, i in magParts do
						hidden[i] = true
					end
				end
				if f.phase == "insert" and not f.magInHand and not magSeated then
					magSeated = true -- home: one click, at the jolt
					Audio.foley("mag_in")
				end
			else
				hand = leftRest:Lerp(pouch * CFrame.new(0, 0.9, 0), f.handWell)
			end
			-- The support hand lets go as the gun tips up (like the reference:
			-- it drops off the handguard at once) instead of riding the
			-- handguard up past the camera.
			local letGo = math.max(f.handAway, f.raise * (1 - f.handWell) * (1 - f.handRack))
			hand = hand:Lerp(pouch, letGo)

			-- Rack: work the charging handle / bolt / slide / pump.
			if f.phase == "rack" then
				local travel = WeaponAnim.rackTravel(f.rack, rackKind == "slide" and slideLocked)
				if rackKind == "bolt" then
					local lift, bt, onBolt = WeaponAnim.boltCycle(f.rack)
					local by = boltFrame(lift, bt)
					moveParts(parts, boltParts, by)
					if knob ~= nil then
						right = rightRest:Lerp(by * knob, onBolt)
					end
				elseif rackKind == "pump" then
					local pt = WeaponAnim.pumpCycle(f.rack)
					local by = CFrame.new(0, 0, TRAVEL.pump * pt)
					moveParts(parts, pumpParts, by)
					hand = by * leftRest
				else
					local by = CFrame.new(0, 0, TRAVEL[rackKind] * travel)
					moveParts(parts, rackParts, by)
					if not (rackKind == "slide" and slideLocked) then
						hand = hand:Lerp(by * rackPoint * CFrame.new(0, 0.06, 0.04), f.handRack)
					end
				end
				if f.rack >= 0.58 then
					slideLocked = false
				end
			elseif slideLocked then
				moveParts(parts, slideParts, CFrame.new(0, 0, TRAVEL.slide))
			end
			left = hand
		end

		-- Shells into the tube, one per server cycle.
		if shellHold > 0 then
			used = true
			local u = if shellsOn then (now - shellStart) / shellSeconds else 1
			local down, port, push = WeaponAnim.shellCycle(u)
			if not shellsOn then
				down, port, push = 0, 0, 0
			end
			local portHand = loadingPort * CFrame.new(0, -0.08, 0.05)
			local hand = leftRest:Lerp(portHand, WeaponAnim.ease(shellHold))
			hand = hand:Lerp(pouch, down) * CFrame.new(0, 0.05 * push, -0.08 * push)
			left = hand
			if shellsOn and u > 0.3 and push < 0.95 and port > 0 then
				showShell = hand * CFrame.new(0, 0.08, -0.02)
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
					local by = CFrame.new(0, 0, TRAVEL.pump * WeaponAnim.pumpCycle(u))
					moveParts(parts, pumpParts, by)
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
			local at = CFrame.new(0, -0.12 * pull, 0.02 * pull) * (magSeat :: CFrame)
			placeMag(parts, at)
			left = (left or leftRest):Lerp(handUnderMag(at), onMag)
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
	end

	Audio.foley("draw")
	return self
end

return WeaponAnims
