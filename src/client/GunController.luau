--!strict
-- The gun in the player's hands: firing, aiming, reloading, and the picture of
-- it on screen. It predicts everything with the server's own rules and takes
-- the server's word when the two disagree.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Ballistics = require(ReplicatedStorage.Shared.Guns.Ballistics)
local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local Check = require(ReplicatedStorage.Shared.Guns.Check)
local Cycles = require(ReplicatedStorage.Shared.View.Cycles)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Effects = require("./Effects")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local GunModel = require(ReplicatedStorage.Shared.GunModel)
local GunParts = require(ReplicatedStorage.Shared.View.GunParts)
local GunPose = require(ReplicatedStorage.Shared.View.GunPose)
local GunSounds = require("./GunSounds")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Holds = require(ReplicatedStorage.Shared.View.Holds)
local Input = require("./Input")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Mover = require("./Mover")
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local Recoil = require(ReplicatedStorage.Shared.View.Recoil)
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local Reloads = require(ReplicatedStorage.Shared.View.Reloads)
local Spring = require(ReplicatedStorage.Shared.Core.Spring)
local Sway = require(ReplicatedStorage.Shared.View.Sway)
local Wear = require(ReplicatedStorage.Shared.Guns.Wear)

local GunController = {}

local FIELD_OF_VIEW = 70
local SPRINT_TIME = 0.22
local WALL_TIME = 0.16
local STOW_TIME = 0.25
local STOW = Vector3.new(0.1, -1.9, 0.35) -- studs down out of view
local BUSY_AFTER_SHOT = 0.25 -- seconds before sprinting again
local PRESS_BUFFER = 0.09 -- a click just before the gun is ready still counts
local TRACER_EVERY = 4 -- rounds of a belt
local CHECK_TURN = 0.3 -- seconds to hold the gun up

type Held = {
	lamps: { GunLamps.Lamp },
	gun: Guns.Gun,
	whole: boolean, -- has every part it needs to fire
	look: string, -- the parts it was drawn with
	state: GunState.State,
	model: GunModel.GunModel,
	arms: { Part }, -- left upper, left fore, right upper, right fore
	ports: CFrame,
}

local player = Players.LocalPlayer
local held: Held? = nil
local rig: Model? = nil
local heldUid: string? = nil -- the item, as the server names it
local heldListeners: { (uid: string?) -> () } = {}

local aim, sprint, wall = 0, 0, 0
local stowed = 0
local stowing: { [string]: boolean } = {} -- who wants the gun away
local waiting: { () -> () } = {} -- to call when it is
local shots, burst = 0, 0
local theirs = 0 -- shots of everybody else
local lastShot = -10
local checkedAt = -10 -- when they last held the gun up to look at the magazine
local seenAt = -10 -- when they last saw how full it is
local checking = 0
local pressedAt = -10
local soundsPlayed, bumpsPlayed = 0, 0
local cyclePlayed, caseOut = 0, false
local gunFrame = CFrame.new()

local kickBack = Spring.new(0, 26, 0.62)
local kickTurn = Spring.new(Vector3.zero, 24, 0.55)
local sway = Sway.new()
local pendingClimb, pendingSide, settling = 0, 0, 0

-- The colour the character's own arms have: that of the uniform.
local function sleeveColour(side: string): Color3
	local character = Players.LocalPlayer.Character
	local arm = character and character:FindFirstChild(`{side}UpperArm`)
	return if arm and arm:IsA("BasePart") then arm.Color else Color3.fromRGB(86, 90, 66)
end

local function sleeve(name: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Fabric
	return part
end

function GunController.current(): (Guns.Gun?, GunState.State?)
	if held then
		return held.gun, held.state
	end
	return nil, nil
end

-- Which item is in the hands.
function GunController.uid(): string?
	return heldUid
end

-- Called every time the server says what is in the hands.
function GunController.onHeld(listener: (uid: string?) -> ())
	table.insert(heldListeners, listener)
end

function GunController.drop()
	if held then
		held.model:destroy()
		Effects.barrel(nil, 0)
		held = nil
	end
	if rig then
		rig:Destroy()
		rig = nil
	end
end

-- When the stuck round is out.
local function racked(gun: Guns.Gun): number
	local line = Reloads[gun.reload].jam
	local cycle, action = line.cycle, Cycles.get(gun.action)
	if cycle and action then
		return cycle[1] + (cycle[2] - cycle[1]) * action.out
	end
	return (line.charge :: { number })[2]
end

-- What the lamps on the gun need: the gun this frame, seen from the camera. Nil
-- when it's out of sight.
function GunController.view(): { gun: Guns.Gun, frame: CFrame, lamps: { GunLamps.Lamp }, aimed: boolean }?
	local h = held
	if h == nil or stowed > 0.5 then
		return nil
	end
	return { gun = h.gun, frame = gunFrame, lamps = h.lamps, aimed = aim > 0.9 }
end

-- The item in the hands, with its parts.
local function heldItem(): Items.Item?
	local person = InventoryClient.person()
	local place = if person and heldUid then Inventory.find(person, heldUid) else nil
	return place and place.item
end

-- `same` is the gun that was already in the hands, with other parts on it.
function GunController.equip(id: string, state: GunState.State, same: boolean?)
	GunController.drop()
	local item = heldItem()
	local built = if item then Gunsmith.gun(item) else nil
	local gun = built or Guns.get(id)
	if gun == nil then
		warn(`[Guns] server gave an unknown gun: {id}`)
		return
	end
	local model = GunModel.new(id, gun.rig.pivots.Magazine, item)
	if model == nil then
		return
	end
	local view = Instance.new("Model")
	view.Name = "FirstPerson"
	local arms = {}
	for i, name in { "LeftUpper", "LeftFore", "RightUpper", "RightFore" } do
		arms[i] = sleeve(name)
		arms[i].Parent = view
	end
	model.root.Parent = view
	view.Parent = workspace.CurrentCamera
	rig = view
	held = {
		gun = gun,
		whole = item == nil or built ~= nil,
		look = if item then Gunsmith.look(item) else id,
		state = state,
		model = model,
		lamps = if item then GunLamps.of(item, gun) else {},
		arms = arms,
		ports = CFrame.new(gun.rig.points.Port),
	}
	if not same then
		aim, sprint, wall, checking = 0, 0, 0, 0
		checkedAt, seenAt = -10, -10
		stowed = 1 -- it comes up from below
	end
end

-- Takes the gun down out of view while something else is in the hands. It comes
-- back once everyone who wanted it away is done. `done` runs when it's down.
function GunController.stow(who: string, away: boolean, done: (() -> ())?)
	stowing[who] = if away then true else nil
	if away and done then
		table.insert(waiting, done)
	end
end

-- 0 in the hands, 1 fully away.
function GunController.stowed(): number
	return if held then stowed else 1
end

local function stepStow(dt: number)
	local away = next(stowing) ~= nil
	stowed = Ease.approach(stowed, if away then 1 else 0, dt / STOW_TIME)
	if not away then
		table.clear(waiting)
	elseif stowed >= 1 or held == nil then
		local ready = waiting
		waiting = {}
		for _, done in ready do
			task.spawn(done)
		end
	end
end

-- Pulls the gun in when there's no room for the barrel.
local function wallAhead(h: Held, camera: Camera): boolean
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = { player.Character :: any, camera }
	local reach = 0.5 - h.gun.rig.min.Z
	return workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * reach, params) ~= nil
end

-- Everything thrown out of the gun starts here, facing ahead.
local function ejectionPort(h: Held, camera: Camera): CFrame
	return camera.CFrame * gunFrame * h.ports
end

local function throwCase(h: Held)
	local camera = workspace.CurrentCamera
	Effects.brass(h.gun.caliber, ejectionPort(h, camera), Mover.velocity, { player.Character :: any, camera })
end

local function shoot(h: Held, camera: Camera, now: number)
	shots += 1
	burst = if now - lastShot < 0.35 then burst + 1 else 1
	lastShot = now
	local origin, direction = GunPose.shot(h.gun, gunFrame, aim > 0.9)
	origin = camera.CFrame * origin
	direction = camera.CFrame:VectorToWorldSpace(direction)
	-- Leaning on cover can push the muzzle through it. Then the shot leaves from the eye.
	local ignore: { Instance } = { player.Character :: any, camera }
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = ignore
	local eye = camera.CFrame.Position
	if workspace:Raycast(eye, origin - eye, params) then
		origin = eye
	end
	Net.event("GunFire"):FireServer(origin, direction)
	-- The round that just left, which the server hasn't taken out yet.
	local item = heldItem()
	local round = if item and item.chamber then Items.get(item.chamber) else nil
	local ammo = round and round.ammo
	local share = if ammo then ammo.speed else 1
	local belt = h.gun.reload == "beltBox"
	Effects.bullet(origin, direction, {
		caliber = h.gun.caliber,
		speed = h.gun.muzzleSpeed * share,
		pellets = ammo and ammo.pellets,
		scatter = ammo and ammo.scatter,
		trail = if belt and shots % TRACER_EVERY == 0 then "tracer" else nil,
		mine = true,
		ignore = ignore,
	})
	Effects.shot(
		h.gun,
		camera.CFrame * gunFrame * CFrame.new(h.gun.rig.points.Muzzle),
		ejectionPort(h, camera),
		ignore
	)
	if h.gun.action == "self" and h.gun.reload ~= "cylinder" and h.gun.reload ~= "breakOpen" then
		throwCase(h)
	end
	GunSounds.shot(h.gun.sounds, Ballistics.loud(h.gun, share))

	local skill = (player.Character :: Instance):GetAttribute("SkillRecoil") :: number?
	local kick = Recoil.shot(h.gun.recoil, burst, aim, Mover.stance(), skill)
	pendingClimb += kick.climb
	pendingSide += kick.side
	settling += kick.climb * h.gun.recoil.settle
	kickBack:push(kick.back * 42)
	kickTurn:push(Vector3.new(kick.tilt * 34, kick.side * 40, kick.roll * 34))
end

local function tryFire(h: Held, camera: Camera, now: number)
	local mode = GunState.fireMode(h.gun, h.state)
	local wants = if mode == "auto" then Input.held("fire") else now - pressedAt < PRESS_BUFFER
	if not wants or checking > 0.1 or wall > 0.5 or sprint > 0.35 or stowed > 0.05 then
		return
	end
	local why = if h.whole then GunState.blocked(h.gun, h.state, now) else "empty"
	if why == "empty" or why == "safe" or why == "jam" then
		if now - pressedAt < PRESS_BUFFER then
			pressedAt = -10
			GunSounds.handling(h.gun.sounds, "dry")
		end
		return
	end
	if GunState.fire(h.gun, h.state, now) then
		pressedAt = -10
		shoot(h, camera, now)
	end
end

-- The hands are on a bandage instead of the gun.
function GunController.handsBusy(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("HandsBusy") ~= nil
end

local function startReload()
	local h = held
	if h == nil or GunController.handsBusy() or next(stowing) ~= nil then
		return
	end
	if GunState.stop(h.gun, h.state, os.clock()) then
		soundsPlayed, bumpsPlayed = 0, 0
		Net.event("GunReload"):FireServer("stop")
		return
	end
	if GunState.startReload(h.gun, h.state, os.clock()) then
		checkedAt = -10
		soundsPlayed, bumpsPlayed = 0, 0
		Net.event("GunReload"):FireServer(h.state.wear.jammed)
	end
end

-- Runs the sounds and knocks of a reload and finishes it.
local function stepReload(h: Held, now: number): { kind: Guns.ReloadKind, progress: number }?
	local reload = h.state.reload
	if reload == nil then
		return nil
	end
	local progress = (now - reload.startedAt) / (reload.endsAt - reload.startedAt)
	local timeline = Reloads[h.gun.reload][reload.kind]
	while timeline.sounds[soundsPlayed + 1] and progress >= timeline.sounds[soundsPlayed + 1].at do
		soundsPlayed += 1
		local name = timeline.sounds[soundsPlayed].name
		GunSounds.handling(h.gun.sounds, name :: any)
		if (reload.kind == "jam" and name == "chamberBack") or name == "magOut" and h.gun.inside then
			throwCase(h)
		end
	end
	while timeline.bumps[bumpsPlayed + 1] and progress >= timeline.bumps[bumpsPlayed + 1].at do
		bumpsPlayed += 1
		local turn = timeline.bumps[bumpsPlayed].turn
		kickTurn:push(turn * math.rad(1))
	end
	if GunState.finishReload(h.gun, h.state, now) then
		seenAt = now -- they just had the rounds in their hand
		soundsPlayed, bumpsPlayed = 0, 0
		local after = h.state.reload -- the next round, or closing it
		return if after then { kind = after.kind, progress = 0 } else nil
	end
	return { kind = reload.kind, progress = progress }
end

local function startCheck()
	local h, now = held, os.clock()
	if
		h
		and h.state.reload == nil
		and now - checkedAt > Check.TIME
		and next(stowing) == nil
		and not GunController.handsBusy()
		and not Mover.sprinting()
	then
		checkedAt = now
		GunSounds.handling(h.gun.sounds, "selector")
	end
end

-- Whether they know how full the magazine is, from a look a moment ago.
function GunController.knows(): boolean
	return os.clock() - seenAt < Check.KNOWN
end

local function stepCheck(now: number, dt: number)
	local since = now - checkedAt
	if Mover.sprinting() or next(stowing) ~= nil then
		checkedAt = -10
	elseif since >= Check.SEEN and since < Check.TIME then
		seenAt = now
	end
	checking = Ease.approach(checking, if now - checkedAt < Check.TIME then 1 else 0, dt / CHECK_TURN)
end

-- Sounds and the empty case while the bolt or pump is worked.
local function stepCycle(h: Held, now: number): number?
	local cycle = Cycles.get(h.gun.action)
	local progress = Cycles.at(h.gun.rpm, now - lastShot)
	if cycle == nil or progress == nil or h.state.reload then
		cyclePlayed, caseOut = 0, false
		return nil
	end
	while cycle.sounds[cyclePlayed + 1] and progress >= cycle.sounds[cyclePlayed + 1].at do
		cyclePlayed += 1
		GunSounds.handling(h.gun.sounds, cycle.sounds[cyclePlayed].name :: any)
	end
	if progress >= cycle.out and not caseOut then
		caseOut = true
		throwCase(h)
	end
	return progress
end

local function settleCamera(camera: Camera, dt: number)
	local now = 1 - math.exp(-dt * 38)
	local climb, side = pendingClimb * now, pendingSide * now
	pendingClimb -= climb
	pendingSide -= side
	-- Let part of the climb come back once the shooting stops.
	if settling > 0 and os.clock() - lastShot > 0.09 then
		local back = settling * (1 - math.exp(-dt * 9))
		settling -= back
		climb -= back
	end
	local look = camera.CFrame
	local pitch = math.asin(math.clamp(look.LookVector.Y, -1, 1))
	climb = math.clamp(climb, math.rad(-79) - pitch, math.rad(79) - pitch)
	camera.CFrame = CFrame.new(look.Position)
		* CFrame.Angles(0, side, 0)
		* look.Rotation
		* CFrame.Angles(climb, 0, math.rad(-Movement.LEAN_ROLL) * Mover.lean())
end

-- How much more the gun moves about because of wounds and tired arms.
local function shake(): number
	local character = player.Character
	local wounds = character and character:GetAttribute("HurtShake") :: number?
	return (wounds or 1) + Stamina.shake(Mover.stamina())
end

function GunController.step(dt: number)
	local camera = workspace.CurrentCamera
	local h = held
	stepStow(dt)
	if camera == nil or h == nil then
		return
	end
	local now = os.clock()
	settleCamera(camera, dt)

	local reload = stepReload(h, now)
	stepCheck(now, dt)
	local cycle = stepCycle(h, now)
	local blocked = GunController.handsBusy() or next(stowing) ~= nil or wallAhead(h, camera)
	local aiming = Input.held("aim")
		and reload == nil
		and checking < 0.1
		and not blocked
		and not Mover.sprinting()
	aim = Ease.approach(aim, if aiming then 1 else 0, dt / h.gun.aimTime)
	sprint = Ease.approach(sprint, if Mover.sprinting() then 1 else 0, dt / SPRINT_TIME)
	wall = Ease.approach(wall, if blocked and reload == nil then 1 else 0, dt / WALL_TIME)
	local shown = Ease.smooth(aim)
	camera.FieldOfView = FIELD_OF_VIEW * (1 + (h.gun.aimZoom - 1) * shown)
	UserInputService.MouseDeltaSensitivity = 1 + (h.gun.aimZoom - 1) * shown

	local back, turn = kickBack:step(dt), kickTurn:step(dt)
	local pose = GunPose.solve(h.gun, {
		aim = aim,
		sprint = sprint,
		wall = wall,
		check = checking,
		reload = reload,
		cycle = cycle,
		sway = Sway.step(
			sway,
			camera.CFrame.Rotation,
			Mover.velocity,
			Mover.grounded,
			shown,
			sprint,
			dt,
			shake()
		),
		kick = CFrame.new(0, 0, back) * CFrame.Angles(turn.X, turn.Y, turn.Z),
	})
	-- The arms go down with it.
	local down = STOW * Ease.smooth(stowed)
	pose.gun = CFrame.new(down) * pose.gun
	pose.magazine = if pose.magazine then CFrame.new(down) * pose.magazine else nil
	pose.support += down
	pose.trigger += down
	gunFrame = pose.gun
	tryFire(h, camera, now)

	local world = camera.CFrame
	h.model:pose(
		world * pose.gun,
		GunParts.solve(h.gun, {
			sinceShot = now - lastShot,
			boltOpen = h.gun.locksOpen
				and h.state.boltOpen
				and (
					reload == nil
					or not (
						Reloads[h.gun.reload].empty.bolt
						and reload.progress >= Reloads[h.gun.reload].empty.bolt :: number
					)
				),
			trigger = if Input.held("fire") then 1 else 0,
			mode = GunState.fireMode(h.gun, h.state),
			boltCatch = pose.boltCatch,
			charge = pose.charge,
			lift = pose.lift,
			open = pose.open,
			stuck = h.state.wear.jammed and (reload == nil or reload.progress < racked(h.gun)),
		}),
		if pose.magazine then world * pose.magazine else nil
	)
	Effects.barrel(world * pose.gun * CFrame.new(h.gun.rig.points.Muzzle), Wear.heat(h.state.wear, now))
	local hold = Holds[h.gun.hold]
	local left = ArmPose.solve(
		hold.left.shoulder:Lerp(hold.leftAimed.shoulder, shown) + down,
		pose.support,
		hold.left.pole:Lerp(hold.leftAimed.pole, shown)
	)
	local right = ArmPose.solve(hold.right.shoulder + down, pose.trigger, hold.right.pole)
	for i, block in { left.upper, left.fore, right.upper, right.fore } do
		h.arms[i].Size = block.size
		h.arms[i].CFrame = world * block.cframe
		h.arms[i].Color = sleeveColour(if i <= 2 then "Left" else "Right")
	end
end

function GunController.busy(): boolean
	return GunController.handsBusy()
		or held ~= nil and (held.state.reload ~= nil or os.clock() - lastShot < BUSY_AFTER_SHOT)
end

function GunController.aimShare(): number
	return aim
end

function GunController.start()
	Input.onPressed("fire", function()
		pressedAt = os.clock()
		-- Shooting comes first: no more rounds go in.
		local loading = held and held.gun.inside and held.state.reload
		if
			loading
			and loading.kind ~= "close"
			and loading.kind ~= "jam"
			and (held :: Held).state.chambered
		then
			startReload()
		end
	end)
	Input.onPressed("reload", startReload)
	Input.onPressed("check", startCheck)
	Input.onPressed("mode", function()
		if held and held.state.reload == nil then
			GunState.nextMode(held.gun, held.state)
			GunSounds.handling(held.gun.sounds, "selector")
			Net.event("GunMode"):FireServer()
		end
	end)
	Net.event("GunState").OnClientEvent
		:Connect(function(id: string?, state: GunState.State, reloadLeft: number?, uid: string?)
			local same = uid == heldUid
			heldUid = uid
			for _, listener in heldListeners do
				task.spawn(listener, uid)
			end
			if id == nil then
				GunController.drop()
				return
			end
			-- The server's clock isn't ours: only what's left of a reload counts.
			local now = os.clock()
			state.nextShotAt = 0
			state.wear.at = now
			if state.reload and reloadLeft then
				local length = state.reload.endsAt - state.reload.startedAt
				state.reload = {
					kind = state.reload.kind,
					startedAt = now + reloadLeft - length,
					endsAt = now + reloadLeft,
				}
			end
			if held and held.gun.id == id and same then
				held.state = state
			else
				GunController.equip(id, state)
			end
		end)
	-- Other parts on the gun in the hands: draw it again.
	InventoryClient.onChanged(function()
		local h, item = held, heldItem()
		if h and item and item.id == h.gun.id and Gunsmith.look(item) ~= h.look then
			GunController.equip(item.id, h.state, true)
		end
	end)
	Net.event("GunFire").OnClientEvent:Connect(
		function(
			by: Model,
			id: string,
			origin: Vector3,
			direction: Vector3,
			loud: number,
			speed: number,
			roundId: string,
			device: Guns.Device?
		)
			local base = Guns.get(id)
			if base == nil then
				return
			end
			local gun = table.clone(base)
			gun.loud, gun.device = loud, device
			local round = Items.get(roundId)
			local ammo = round and round.ammo
			theirs += 1
			local bright = gun.reload == "beltBox" and theirs % TRACER_EVERY == 0
			Effects.bullet(origin, direction, {
				caliber = if ammo then ammo.caliber else gun.caliber,
				speed = speed,
				pellets = ammo and ammo.pellets,
				scatter = ammo and ammo.scatter,
				trail = if bright then "tracer" else "faint",
				ignore = { by },
			})
			Effects.shotBy(gun, by, origin, direction)
			GunSounds.shotAt(gun.sounds, origin, loud)
		end
	)
	RunService:BindToRenderStep("Mover", Enum.RenderPriority.Camera.Value - 1, function(dt)
		Mover.step(dt, aim, GunController.busy())
	end)
	RunService:BindToRenderStep("Gun", Enum.RenderPriority.Camera.Value + 1, GunController.step)
end

return GunController
