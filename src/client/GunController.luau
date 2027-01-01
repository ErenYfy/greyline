--!strict
-- The gun in the player's hands: firing, aiming, reloading, and the picture of
-- it on screen. It predicts everything with the server's own rules and takes
-- the server's word when the two disagree.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Ahead = require("./Ahead")
local Ailing = require(ReplicatedStorage.Shared.View.Ailing)
local Aimed = require("./Aimed")
local Ballistics = require(ReplicatedStorage.Shared.Guns.Ballistics)
local ArmPose = require(ReplicatedStorage.Shared.View.ArmPose)
local Check = require(ReplicatedStorage.Shared.Guns.Check)
local Cycles = require(ReplicatedStorage.Shared.View.Cycles)
local Ease = require(ReplicatedStorage.Shared.Core.Ease)
local Effects = require("./Effects")
local FreeHand = require("./FreeHand")
local GunLamps = require(ReplicatedStorage.Shared.Guns.Lamps)
local GunLoad = require(ReplicatedStorage.Shared.Inventory.GunLoad)
local GunModel = require(ReplicatedStorage.Shared.GunModel)
local GunParts = require(ReplicatedStorage.Shared.View.GunParts)
local GunPose = require(ReplicatedStorage.Shared.View.GunPose)
local GunSoundList = require(ReplicatedStorage.Shared.Guns.Sounds)
local GunSounds = require("./GunSounds")
local GunState = require(ReplicatedStorage.Shared.Guns.GunState)
local Guns = require(ReplicatedStorage.Shared.Guns)
local Gunsmith = require(ReplicatedStorage.Shared.Gunsmith)
local Input = require("./Input")
local Inventory = require(ReplicatedStorage.Shared.Inventory)
local InventoryClient = require("./InventoryClient")
local Items = require(ReplicatedStorage.Shared.Items)
local Models = require("./Models")
local Kickback = require(ReplicatedStorage.Shared.View.Kickback)
local Laden = require(ReplicatedStorage.Shared.View.Laden)
local Mastery = require(ReplicatedStorage.Shared.Progress.Mastery)
local Mover = require("./Mover")
local Nerves = require("./Effects/Nerves")
local ProgressClient = require("./ProgressClient")
local Movement = require(ReplicatedStorage.Shared.Movement)
local Net = require(ReplicatedStorage.Shared.Net)
local Pieces = require(ReplicatedStorage.Shared.Gunsmith.Pieces)
local Scope = require(ReplicatedStorage.Shared.Guns.Scope)
local RoundInHand = require("./RoundInHand")
local Own = require("./Own")
local Parts = require(ReplicatedStorage.Shared.Gunsmith.Parts)
local Recoil = require(ReplicatedStorage.Shared.View.Recoil)
local Rest = require(ReplicatedStorage.Shared.Guns.Rest)
local Steady = require(ReplicatedStorage.Shared.Guns.Steady)
local Stamina = require(ReplicatedStorage.Shared.Stamina)
local Reloads = require(ReplicatedStorage.Shared.View.Reloads)
local Screen = require("./Health/Screen")
local Settings = require("./Settings")
local Sfx = require("./Sfx")
local Sounds = require(ReplicatedStorage.Shared.Sounds)
local ScopeView = require("./ScopeView")
local SightGlass = require("./SightGlass")
local SightLine = require("./SightLine")
local Size = require(ReplicatedStorage.Shared.Guns.Size)
local ReachPose = require(ReplicatedStorage.Shared.View.ReachPose)
local Sleeves = require("./Sleeves")
local Strain = require(ReplicatedStorage.Shared.Effects.Strain)
local Stick = require("./Stick")
local Sway = require(ReplicatedStorage.Shared.View.Sway)
local Heave = require(ReplicatedStorage.Shared.View.Heave)
local Tread = require(ReplicatedStorage.Shared.View.Tread)
local Wear = require(ReplicatedStorage.Shared.Guns.Wear)
local WorldSounds = require(ReplicatedStorage.Shared.WorldSounds)

local GunController = {}

local SPRINT_TIME = 0.22
local WALL_TIME = 0.16
local WEARY = 0.4 -- how much longer tired arms take to bring the sights up
local STOW_TIME = 0.28
local ASIDE_TIME, BACK_TIME = 0.35, 0.14 -- seconds to sink out of the way, and to be back
local ASIDE_AFTER = 1.5 -- seconds after a shot before it sinks
local FIRES = 0.1 -- how far aside the gun may still be to fire
local REST_EVERY = 0.1 -- seconds between looks for something to rest the gun on
local DRAW = 1.7 -- times as long as bringing the sights up, so a heavy gun takes longer
local BUSY_AFTER_SHOT = 0.25 -- seconds before sprinting again
local PRESS_BUFFER = 0.09 -- a click just before the gun is ready still counts
local TRACER_EVERY = 4 -- rounds of a belt
local LEGS_DOWN = 0.35 -- seconds a bipod takes to fold out
local CHECK_TURN = 0.3 -- seconds to hold the gun up
local SEATED = Vector3.new(-0.32, 0.12, 0.5) -- radians a second, as the sights come to rest
local SEATED_BACK = 0.35 -- studs a second
local FLOOR = 12 -- studs down; from higher up a magazine isn't heard landing
local TREMBLE, TREMBLE_AIMED = 0.55, 0.1 -- degrees, at the worst of it

type Held = {
	lamps: { GunLamps.Lamp },
	gun: Guns.Gun,
	whole: boolean, -- has every part it needs to fire
	look: string, -- the parts it was drawn with
	state: GunState.State,
	model: GunModel.GunModel,
	arms: Sleeves.Sleeves,
	times: number, -- how much closer the sight shows things, turned all the way up
	glass: SightGlass.SightGlass?,
	line: SightLine.SightLine?,
	scope: ScopeView.ScopeView?,
	bare: number, -- the view while aiming without a scope (aimZoom)
	ports: CFrame,
	sight: Sight,
}
-- How much the sight magnifies now, and what it's turned to.
type Sight = { shown: number, now: number }

local player = Players.LocalPlayer
local held: Held? = nil
local rig: Model? = nil
local heldUid: string? = nil -- the item, as the server names it
local heldListeners: { (uid: string?) -> () } = {}

local aim, sprint, wall = 0, 0, 0
local raised = false -- the sights are coming up
local stowed = 0
local aside, looksIn = 0, false -- sunk while they look into something open
local WHOLE = 1.5 -- seconds a gun waits out of sight for its meshes at most
local firm = true -- the hands aren't on the ground
local stowing: { [string]: boolean } = {} -- who wants the gun away
local waiting: { () -> () } = {} -- to call when it is
local shots, burst = 0, 0
local theirs = 0 -- shots of everybody else
local lastShot = -10
local checkedAt = -10 -- when they last held the gun up to look at the magazine
local askedAt: number? = nil -- the key for that is down, not yet clear for which look
local looking: Reloads.Kind = "check" -- the look they are taking, or took last
local seen: Check.Seen = "all" -- what they know since `seenAt`
local seenAt = -10 -- when they last saw how full it is
local checking = 0
local legsDown = 0 -- of a bipod, 0 folded
local pressedAt = -10
local heardTo, bumpsPlayed = -1, 0 -- of the reload or look that runs
local ejected = false
local sights: { [string]: Sight } = {} -- by gun, they stay as they were left
local fallen = false -- the old magazine, let go of in this reload
local cycledTo, caseOut, stops = -1, false, 0
local gunFrame = CFrame.new()
local rest, restLookedAt = 0, 0 -- how firmly the gun lies on something
local drawing = 0 -- counts, so a gun whose model comes too late isn't drawn
local practice: Items.Item? = nil -- on the hideout's range: a copy the server knows nothing of

local kickback = Kickback.new()
local breath = Steady.new()
local faced: Vector3? = nil -- where the view was when the last frame was done
local sway = Sway.new()

local asked = 0 -- shots, reloads and so on that were sent

-- Asks the server, which has the last word everywhere but on the range.
local function tell(name: "GunFire" | "GunReload" | "GunMode", ...: any)
	if practice == nil then
		asked += 1
		Net.event(name):FireServer(...)
	end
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
	drawing += 1
	stowing.loading = nil
	if held then
		if held.scope then
			held.scope:destroy()
		end
		if held.glass then
			held.glass:destroy()
		end
		held.model:destroy()
		RoundInHand.show(nil, nil)
		-- They may have been aiming.
		workspace.CurrentCamera.FieldOfView = Settings.get().fov
		Settings.look(1, 0)
		Effects.barrel(nil, 0)
		Effects.caught(held.gun.caliber, {})
		held = nil
	end
	if rig then
		rig:Destroy()
		rig = nil
	end
end

-- What still holds the bolt, until it's cleared out.
local function stuckBy(h: Held, reload: { kind: Guns.ReloadKind, progress: number }?): Guns.Jam?
	local out = if reload then Reloads[h.gun.reload][reload.kind].eject else nil
	return if reload and out and reload.progress >= out then nil else h.state.wear.jammed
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

-- The lamps of a gun that hangs on its sling while the hands do something else.
function GunController.slung(): { GunLamps.Lamp }?
	local h = held
	return if h and stowed > 0.5 then h.lamps else nil
end

-- The item in the hands, with its parts.
local function heldItem(): Items.Item?
	if practice then
		return practice
	end
	local person = InventoryClient.person()
	local place = if person and heldUid then Inventory.find(person, heldUid) else nil
	return place and place.item
end

-- `same` is the gun that was already in the hands, with other parts on it.
function GunController.equip(id: string, state: GunState.State, same: boolean?)
	GunController.drop()
	local item = heldItem()
	local built = if item then Gunsmith.gun(item) else nil
	local bare = Guns.get(id)
	local real = built or bare
	if real == nil or bare == nil then
		warn(`[Guns] server gave an unknown gun: {id}`)
		return
	end
	local names = Pieces.needs(id, item)
	if not Models.here(names) then
		local this = drawing
		Models.with(names, function()
			if this == drawing then
				GunController.equip(id, state, same)
			end
		end)
		return
	end
	-- As big as it is drawn; what it does is the same.
	local gun, scale = Size.own(real)
	local model = GunModel.new(id, gun.rig.pivots.Magazine, item, scale)
	if model == nil then
		return
	end
	local lamps: { GunLamps.Lamp } = {}
	for i, lamp in if item then GunLamps.of(item, real) else {} do
		lamps[i] = { kind = lamp.kind, id = lamp.id, frame = Size.at(lamp.frame, scale) }
	end
	local view = Instance.new("Model")
	view.Name = "FirstPerson"
	model.root.Parent = view
	view.Parent = workspace.CurrentCamera
	rig = view
	local least = if gun.magnifies then gun.magnifies.least else 1
	local key = heldUid or id
	local sight = sights[key]
	if sight == nil or gun.magnifies == nil or sight.now > gun.magnifies.most or sight.now < least then
		sight = { shown = least, now = least }
		sights[key] = sight
	end
	held = {
		sight = sight,
		gun = gun,
		whole = item == nil or built ~= nil,
		look = if item then Gunsmith.look(item) else id,
		state = state,
		model = model,
		lamps = lamps,
		arms = Sleeves.new(view),
		times = bare.aimZoom / gun.aimZoom,
		glass = SightGlass.new(gun, model),
		line = SightLine.new(gun, model),
		scope = ScopeView.new(gun, view),
		bare = bare.aimZoom,
		ports = CFrame.new(gun.rig.points.Port),
	}
	Kickback.hold(kickback, gun.recoil)
	if not same then
		aim, sprint, wall, checking = 0, 0, 0, 0
		checkedAt, seenAt = -10, -10
		stowed = 1 -- it comes up from below, once it's whole
		local this = held
		stowing.loading = true
		if
			Ahead.whole(names, WHOLE, function()
				if held == this then
					stowing.loading = nil
				end
			end)
		then
			stowing.loading = nil
		end
	end
end

-- A gun to try on the range, or nil to put it away. `step` is then up to the
-- caller, once a frame after it has set the camera.
function GunController.practise(item: Items.Item?)
	GunController.drop()
	practice = item
	local gun = item and Gunsmith.gun(item)
	if item and gun then
		local state, progress = GunState.new(gun, 0), ProgressClient.get()
		state.skill = Mastery.time(progress and progress.record, item.id)
		GunController.equip(item.id, state)
	end
	Settings.look(1, 0)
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
	local time = if away or held == nil then STOW_TIME else held.gun.aimTime * DRAW
	stowed = Ease.approach(stowed, if away then 1 else 0, dt / time)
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
	local reach = 0.5 - h.gun.rig.min.Z
	return workspace:Raycast(camera.CFrame.Position, camera.CFrame.LookVector * reach, Own.ray()) ~= nil
end

-- Everything thrown out of the gun starts here, facing ahead.
local function ejectionPort(h: Held, camera: Camera): CFrame
	return camera.CFrame * gunFrame * h.ports
end

local function throwCase(h: Held)
	local camera = workspace.CurrentCamera
	Effects.brass(h.gun.caliber, ejectionPort(h, camera), Mover.velocity, Own.ignored(), true)
end

-- Which arm is bad: -1 the left one, 1 the right one.
local function badArm(): number
	local character = player.Character
	return if character then (character:GetAttribute("BadArm") :: number?) or 0 else 0
end

local function shoot(h: Held, camera: Camera, now: number)
	shots += 1
	burst = if now - lastShot < 0.35 then burst + 1 else 1
	lastShot = now
	local origin, direction = GunPose.shot(h.gun, gunFrame, aim > 0.9)
	origin = camera.CFrame * origin
	direction = camera.CFrame:VectorToWorldSpace(direction)
	-- Leaning on cover can push the muzzle through it. Then the shot leaves from the eye.
	local eye = camera.CFrame.Position
	if workspace:Raycast(eye, origin - eye, Own.ray()) then
		origin = eye
	end
	tell("GunFire", origin, direction, Aimed.at(origin, direction))
	-- The round that just left, which the server hasn't taken out yet.
	local item = heldItem()
	local round = if item and item.chamber then Items.get(item.chamber) else nil
	local ammo = round and round.ammo
	local share = if ammo then ammo.speed else 1
	local speed = h.gun.muzzleSpeed * share
	local belt = h.gun.reload == "beltBox"
	Effects.bullet(origin, direction, {
		caliber = h.gun.caliber,
		speed = speed,
		drag = Ballistics.drag(h.gun, speed),
		penetration = ammo and ammo.penetration,
		pellets = ammo and ammo.pellets,
		scatter = ammo and ammo.scatter,
		trail = if belt and shots % TRACER_EVERY == 0 then "tracer" else nil,
		mine = true,
		ignore = Own.ignored(),
	})
	Effects.shot(
		h.gun,
		camera.CFrame * gunFrame * CFrame.new(h.gun.rig.points.Muzzle),
		ejectionPort(h, camera),
		Own.ignored()
	)
	if h.gun.action == "self" and h.gun.reload ~= "cylinder" and h.gun.reload ~= "breakOpen" then
		throwCase(h)
	end
	GunSounds.shot(h.gun, Ballistics.loud(h.gun, share))

	local character = player.Character
	local skill = character and character:GetAttribute("SkillRecoil") :: number?
	local kick = Recoil.shot(h.gun.recoil, burst, aim, Mover.stance(), (skill or 1) * Ailing.kick(badArm()))
	Kickback.shot(kickback, kick, Rest.kick(rest), h.gun.recoil.settle)
end

local function tryFire(h: Held, camera: Camera, now: number)
	local mode = GunState.fireMode(h.gun, h.state)
	local wants = if mode == "auto" then Input.held("fire") else now - pressedAt < PRESS_BUFFER
	if
		not wants
		or checking > 0.1
		or wall > 0.5
		or sprint > 0.35
		or stowed > 0.05
		or aside > FIRES
		or not firm
	then
		return
	end
	local why = if h.whole then GunState.blocked(h.gun, h.state, now) else "empty"
	if why == "empty" or why == "safe" or why == "jam" then
		if now - pressedAt < PRESS_BUFFER then
			pressedAt = -10
			GunSounds.handling(h.gun, "dry")
		end
		return
	end
	if GunState.fire(h.gun, h.state, now) then
		pressedAt = -10
		shoot(h, camera, now)
	end
end

-- They look into something that stands open, or at a body: the gun gets out of
-- the way until they aim, shoot or turn away.
function GunController.aside(away: boolean)
	looksIn = away
end

local function stepAside(h: Held, now: number, dt: number)
	local wants = looksIn
		and h.state.reload == nil
		and checking == 0
		and not Input.held("aim")
		and not Input.held("fire")
		and not Mover.sprinting()
		and now - math.max(lastShot, pressedAt) > ASIDE_AFTER
	if aside > FIRES and now - pressedAt < PRESS_BUFFER + dt then
		pressedAt = now -- that shot comes as soon as the gun is up
	end
	aside = Ease.approach(aside, if wants then 1 else 0, dt / (if wants then ASIDE_TIME else BACK_TIME))
end

-- The hands are on a bandage instead of the gun.
function GunController.handsBusy(): boolean
	local character = player.Character
	return character ~= nil and character:GetAttribute("HandsBusy") ~= nil
end

local resetMove: () -> ()

local LACKS = 2.5 -- seconds
local lacks: string?, lacksAt = nil, -10

local function startReload()
	local h = held
	if h == nil or GunController.handsBusy() or next(stowing) ~= nil then
		return
	end
	if GunState.hurry(h.gun, h.state, os.clock()) then
		tell("GunReload", "fast")
		return
	elseif GunState.stop(h.gun, h.state, os.clock()) then
		resetMove()
		tell("GunReload", "stop")
		return
	end
	if GunState.startReload(h.gun, h.state, os.clock()) then
		checkedAt = -10
		resetMove()
		tell("GunReload", h.state.wear.jammed ~= nil)
	elseif h.state.reload == nil then
		local person, item = InventoryClient.person(), heldItem()
		lacks = if person and item then GunLoad.lacks(person, item) else nil
		lacksAt = os.clock()
	end
end

-- Whether what this gun could be loaded with is all in the backpack.
function GunController.packed(): boolean
	local person, item = InventoryClient.person(), heldItem()
	return person ~= nil and item ~= nil and GunLoad.packed(person, item)
end

-- Why the last press on the reload key did nothing, for a moment.
function GunController.lacks(): string?
	return if os.clock() - lacksAt < LACKS then lacks else nil
end

-- Plays what is due of a move's sounds, each early enough to be heard on time.
local function moveSounds(h: Held, sounds: { GunSoundList.Timed }, length: number, progress: number)
	for _, due in GunSoundList.due(h.gun.sounds, sounds, length, heardTo, progress * length) do
		GunSounds.handling(h.gun, due.name, due.into)
	end
	heardTo = progress * length
end

function resetMove()
	heardTo, bumpsPlayed, ejected, fallen = -1, 0, false, false
end

-- The old magazine lands at their feet a moment after it was let go.
local function dropMagazine(rounds: number)
	local from = workspace.CurrentCamera.CFrame * CFrame.new(-0.2, -0.8, -1)
	local below = workspace:Raycast(from.Position, Vector3.new(0, -FLOOR, 0), Own.ray())
	if below then
		task.delay(GunPose.falls(below.Distance), function()
			Sfx.at(Sounds.takes(WorldSounds.magazine(below.Material.Name, rounds)), below.Position, 0.4, 40)
		end)
	end
end

-- Runs the sounds and knocks of a reload and finishes it.
local function stepReload(h: Held, now: number): { kind: Guns.ReloadKind, progress: number }?
	local reload = h.state.reload
	if reload == nil then
		return nil
	end
	local length = reload.endsAt - reload.startedAt
	local progress = (now - reload.startedAt) / length
	local timeline = Reloads[h.gun.reload][reload.kind]
	moveSounds(h, timeline.sounds, length, math.min(progress, 1))
	if timeline.drop and progress >= timeline.drop and not fallen then
		fallen = true
		dropMagazine(h.state.mag)
	end
	if timeline.eject and progress >= timeline.eject and not ejected then
		ejected = true
		-- A jam throws out what was stuck, an opened gun all that were fired.
		local cases = if Wear.lost(reload.kind)
			then (if reload.kind == "feed" then 2 else 1)
			else h.gun.magSize - GunState.rounds(h.state)
		for _ = 1, cases do
			throwCase(h)
		end
	end
	while timeline.bumps[bumpsPlayed + 1] and progress >= timeline.bumps[bumpsPlayed + 1].at do
		bumpsPlayed += 1
		local turn = timeline.bumps[bumpsPlayed].turn
		Kickback.knock(kickback, turn * math.rad(1))
	end
	local jam = h.state.wear.jammed
	if GunState.finishReload(h.gun, h.state, now) then
		seenAt = if jam and jam ~= "feed" then -10 else now -- they just had the rounds in their hand
		seen = "all"
		resetMove()
		local after = h.state.reload -- the next round, or closing it
		return if after then { kind = after.kind, progress = 0 } else nil
	end
	return { kind = reload.kind, progress = progress }
end

-- A look at a jammed gun is at its port, and so is one at a chamber that stands open.
local function lookAt(h: Held, chamber: boolean): Reloads.Kind
	if h.state.wear.jammed then
		return "look"
	elseif not chamber or Reloads[h.gun.reload].chamber == nil then
		return "check"
	end
	return if h.state.boltOpen and Reloads[h.gun.reload].look then "look" else "chamber"
end

local function startCheck(chamber: boolean)
	local h, now = held, os.clock()
	if
		h
		and h.state.reload == nil
		and now - checkedAt > Check.TIME
		and next(stowing) == nil
		and not GunController.handsBusy()
		and not Mover.sprinting()
	then
		checkedAt, looking = now, lookAt(h, chamber)
		resetMove()
	end
end

-- What they know about the rounds in the gun, from a look a moment ago.
function GunController.knows(): Check.Seen?
	return if os.clock() - seenAt < Check.KNOWN then seen else nil
end

local jammed: Guns.Jam? = nil -- as of the last frame

local function stepCheck(now: number, dt: number)
	if askedAt and (not Input.held("check") or now - askedAt > Check.HOLD) then
		startCheck(Input.held("check"))
		askedAt = nil
	end
	local since = now - checkedAt
	local jam = if held then held.state.wear.jammed else nil
	if jam ~= jammed then
		jammed = jam
		if jam then
			checkedAt, seenAt = -10, -10 -- what they knew is no longer so
		end
	end
	if Mover.sprinting() or next(stowing) ~= nil then
		checkedAt = -10
	elseif since >= Check.SEEN and since < Check.TIME then
		seenAt = now
		local h = held
		seen = if h and Reloads[h.gun.reload].chamber == nil
			then "all"
			elseif looking == "check" then "magazine"
			else "chamber"
	end
	local h = held
	if h and now - checkedAt < Check.TIME then
		moveSounds(h, Reloads[h.gun.reload][looking].sounds, Check.TIME, (now - checkedAt) / Check.TIME)
	end
	checking = Ease.approach(checking, if now - checkedAt < Check.TIME then 1 else 0, dt / CHECK_TURN)
end

-- Sounds and the empty case while the bolt or pump is worked.
local function stepCycle(h: Held, now: number): number?
	local cycle = Cycles.get(h.gun.action)
	local progress = Cycles.at(h.gun.rpm, now - lastShot)
	if cycle == nil or progress == nil or h.state.reload then
		cycledTo, caseOut, stops = -1, false, 0
		return nil
	end
	local length = Cycles.length(h.gun.rpm)
	for _, due in GunSoundList.due(h.gun.sounds, cycle.sounds, length, cycledTo, progress * length) do
		GunSounds.handling(h.gun, due.name, due.into)
	end
	cycledTo = progress * length
	while cycle.bumps[stops + 1] and progress >= cycle.bumps[stops + 1].at do
		stops += 1
		local bump = cycle.bumps[stops]
		Kickback.knock(kickback, bump.turn * math.rad(1), bump.back)
	end
	if progress >= cycle.out and not caseOut then
		caseOut = true
		throwCase(h)
	end
	return progress
end

local function facing(camera: Camera): Vector3
	local pitch, yaw = camera.CFrame:ToOrientation()
	return Vector3.new(pitch, yaw, 0)
end

-- How far the player turned the view since the last frame.
local function turned(camera: Camera): Vector3
	local now = facing(camera)
	local change = if faced then now - faced else Vector3.zero
	return Vector3.new(change.X, (change.Y + math.pi) % (2 * math.pi) - math.pi, 0)
end

-- How far the head is over, which comes a little after the body.
local function leaned(): number
	local heave = Mover.heave()
	return if heave then Heave.over(heave) else Mover.lean()
end

-- The shots' part in where the view goes. Roblox keeps the direction from frame
-- to frame, so only the change goes in; the roll it forgets.
local function climbCamera(camera: Camera, step: Kickback.Step)
	local look = camera.CFrame
	local pitch = math.asin(math.clamp(look.LookVector.Y, -1, 1))
	local climb = math.clamp(step.look.X, math.rad(-79) - pitch, math.rad(79) - pitch)
	camera.CFrame = CFrame.new(look.Position)
		* CFrame.Angles(0, step.look.Y, 0)
		* look.Rotation
		* CFrame.Angles(climb, 0, step.roll + math.rad(-Movement.LEAN_ROLL) * leaned())
end

-- How much more the gun moves about because of wounds and tired arms.
local function shake(): number
	local character = player.Character
	local wounds = character and character:GetAttribute("HurtShake") :: number?
	return Rest.shake((wounds or 1) + Stamina.shake(Mover.stamina()), rest)
end

local function solid(from: Vector3, move: Vector3): Vector3?
	local hit = workspace:Raycast(from, move, Own.ray())
	return hit and hit.Position
end

local function hasBipod(item: Items.Item?): boolean
	return item ~= nil
		and Inventory.walk(item, function(inner)
			local part = Parts.get(inner.id)
			return part ~= nil and part.kind == "bipod"
		end)
end

-- Looks now and then whether there is something to rest the gun on.
local function stepRest(camera: Camera, now: number, dt: number)
	if aim < 0.6 then
		rest = 0
	elseif now - restLookedAt > REST_EVERY then
		restLookedAt = now
		local bipod = hasBipod(heldItem())
		local flat = Mover.velocity * Vector3.new(1, 0, 1)
		rest = if Mover.stance() == "prone" and not bipod
			then 0
			else Rest.find(
				solid,
				camera.CFrame.Position,
				camera.CFrame.LookVector,
				flat.Magnitude,
				bipod
			)
	end
	legsDown = Ease.approach(legsDown, if rest > 0 then 1 else 0, dt / LEGS_DOWN)
end

-- Whether the gun lies on something.
function GunController.rested(): boolean
	return held ~= nil and rest > 0
end

local nodded = 0 -- radians the last frame's step tipped the view

-- The head goes with every step. Roblox keeps the tilt up and down from frame
-- to frame, so only the change goes on top; the roll it forgets.
local function nod(camera: Camera)
	local tread, heave = Mover.tread(), Mover.heave()
	if tread == nil or heave == nil then
		return
	end
	local sights, share = Ease.smooth(aim), Settings.get().bob
	local head, body = Tread.head(tread, sights, share), Heave.head(heave, sights, share, Tread.beat(tread))
	local pitch, tilted = head.pitch + body.pitch, camera.CFrame:ToOrientation()
	-- Looking at their own feet already, they don't go over.
	local change =
		math.clamp(pitch - nodded, math.min(0, math.rad(-79) - tilted), math.max(0, math.rad(79) - tilted))
	camera.CFrame *= CFrame.Angles(change, 0, 0) * CFrame.Angles(0, 0, head.roll + body.roll)
	nodded += change
end

-- How hands shake after being shot at: the gun hangs in them, or sits firmer in
-- the shoulder.
local function tremble(now: number, shown: number, seen: number): CFrame
	local shakes = Strain.tremble(now, Nerves.shock()) * math.rad(TREMBLE + (TREMBLE_AIMED - TREMBLE) * shown)
	-- Through strong glass the same shaking would look many times as wild.
	shakes *= math.min(1, seen ^ 0.5) * (1 - 0.6 * rest)
	return CFrame.Angles(shakes.X, shakes.Y, shakes.Z)
end

local usualField = 0 -- the last one from the settings that the camera got

function GunController.step(dt: number)
	local camera = workspace.CurrentCamera
	local h = held
	local moved = if camera then turned(camera) else Vector3.zero
	if camera then
		nod(camera)
	end
	stepStow(dt)
	if camera == nil then
		return
	elseif h == nil or stowed >= 1 then
		FreeHand.step(camera.CFrame, nil, GunController.handsBusy(), dt)
	end
	local field = Settings.get().fov
	if h == nil then
		-- Only when it was set anew: other cameras have their own.
		if field ~= usualField then
			usualField = field
			camera.FieldOfView = field
		end
		return
	end
	usualField = field
	local now = os.clock()
	local kick = Kickback.step(kickback, dt, moved)
	climbCamera(camera, kick)
	faced = facing(camera)

	local reload = stepReload(h, now)
	stepCheck(now, dt)
	local cycle = stepCycle(h, now)
	local heave = Mover.heave()
	firm = heave == nil or Heave.firm(heave)
	local blocked = GunController.handsBusy() or next(stowing) ~= nil or wallAhead(h, camera)
	local aiming = Input.held("aim")
		and reload == nil
		and checking < 0.1
		and not blocked
		and firm
		and not Mover.sprinting()
	if aiming and not raised and aim < 0.3 then
		Sfx.at(Sounds.takes("gear/raise"), camera.CFrame.Position, 0.14 * Sway.heft(h.gun.aimTime), 30) -- sleeve and sling
	end
	raised = aiming
	local before = aim
	local load = Mover.load()
	local heft = Sway.heft(h.gun.aimTime) * Laden.trails(load)
	aim = Ease.approach(
		aim,
		if aiming then 1 else 0,
		dt
			/ (
				h.gun.aimTime
				* (1 + WEARY * Stamina.weary(Mover.stamina()))
				* Ailing.slower(badArm())
				* Laden.raises(load)
			)
	)
	-- A heavy gun takes longer to swing up from a run.
	sprint = Ease.approach(sprint, if Mover.sprinting() then 1 else 0, dt / (SPRINT_TIME * heft ^ 0.7))
	wall = Ease.approach(wall, if blocked and reload == nil then 1 else 0, dt / WALL_TIME)
	if aim == 1 and before < 1 then
		Kickback.knock(kickback, SEATED * h.gun.recoil.aimed * heft, SEATED_BACK * heft) -- the butt meets the shoulder
	end
	stepRest(camera, now, dt)
	stepAside(h, now, dt)
	local legs = Mover.stamina().legs
	Steady.step(breath, dt, aiming and aim > 0.6 and Input.held("sprint"), legs)
	local shown = Ease.smooth(aim)
	h.sight.shown = Scope.follow(h.sight.shown, h.sight.now, dt)
	local wide = if h.gun.magnifies then h.gun.magnifies.most / h.sight.shown else 1
	local seen = 1 + (h.gun.aimZoom * GunPose.irons(h.gun) * wide - 1) * shown
	camera.FieldOfView = field * seen * kick.zoom
	Settings.look(seen, shown, h.times / wide)

	local pose = GunPose.solve(h.gun, {
		aim = aim,
		sprint = sprint,
		wall = wall,
		check = checking,
		checked = (now - checkedAt) / Check.TIME,
		looks = looking,
		away = stowed,
		aside = aside,
		reload = reload,
		cycle = cycle,
		sway = Screen.arms(shown) * Ailing.gun(badArm(), shown, now) * tremble(now, shown, seen) * (if heave
			then Heave.gun(heave, shown)
			else CFrame.identity) * Sway.step(
			sway,
			camera.CFrame.Rotation,
			Mover.velocity,
			Mover.grounded,
			shown,
			sprint,
			dt,
			shake(),
			Mover.tread(),
			heft,
			Steady.wander(breath, Mover.stance(), legs)
		),
		kick = kick.gun,
	})
	gunFrame = pose.gun
	tryFire(h, camera, now)

	local world = camera.CFrame
	local closes = if reload then Reloads[h.gun.reload][reload.kind].bolt else nil
	local home = reload ~= nil and closes ~= nil and reload.progress >= closes
	local stuck = stuckBy(h, reload)
	local caught = GunParts.caught(h.gun, stuck)
	for i, at in caught do
		caught[i] = world * pose.gun * at
	end
	Effects.caught(h.gun.caliber, caught)
	h.model:pose(
		world * pose.gun,
		GunParts.solve(h.gun, {
			sinceShot = now - lastShot,
			boltOpen = h.gun.locksOpen and h.state.boltOpen and not home,
			trigger = if Input.held("fire") then 1 else 0,
			mode = GunState.fireMode(h.gun, h.state),
			boltCatch = pose.boltCatch,
			charge = pose.charge,
			lift = pose.lift,
			open = pose.open,
			stuck = stuck,
			rested = legsDown,
		}),
		if pose.magazine then world * pose.magazine else nil
	)
	if h.line then
		h.line:step(shown)
	end
	if h.glass then
		h.glass:step(shown, pose.gun, camera.FieldOfView)
	end
	if h.scope then
		h.scope:step(shown, h.bare / (h.gun.aimZoom * wide), pose.gun, camera.FieldOfView)
	end
	local loads: Items.Item? = nil
	if reload and pose.round then
		local person, item = InventoryClient.person(), heldItem()
		loads = if person and item then GunLoad.inHand(reload.kind, person, item) else nil
	end
	RoundInHand.show(loads and loads.id, if pose.round then world * pose.round else nil)
	Effects.barrel(world * pose.gun * CFrame.new(h.gun.rig.points.Muzzle), Wear.heat(h.state.wear, now))
	local support, shoulder = pose.support, pose.left.shoulder
	if stowed < 1 then
		local hand, reaching = FreeHand.step(world, support, reload ~= nil or GunController.handsBusy(), dt)
		support = hand or support
		shoulder = if reaching then ReachPose.shoulder(shoulder, reaching) else shoulder
	end
	local left = ArmPose.solve(shoulder, support, pose.left.pole, pose.left.back, pose.left.wide)
	local right =
		ArmPose.solve(pose.right.shoulder, pose.trigger, pose.right.pole, pose.right.back, pose.right.wide)
	h.arms:show("Left", left, world)
	h.arms:show("Right", right, world)
end

function GunController.busy(): boolean
	return GunController.handsBusy()
		or held ~= nil and (held.state.reload ~= nil or os.clock() - lastShot < BUSY_AFTER_SHOT)
end

function GunController.aimShare(): number
	return aim
end

-- With the eye at a sight that can be turned, the wheel turns it.
local function turnSight(way: number): boolean
	local h = held
	local range = h and h.gun.magnifies
	if h == nil or range == nil or aim < 0.5 then
		return false
	end
	local new = Scope.turned(range, h.sight.now, way)
	if new ~= h.sight.now then
		h.sight.now = new
		if range.lever then
			GunSounds.handling(h.gun, "selector")
		end
	end
	return true
end

-- The keys that work a gun.
function GunController.keys()
	Mover.wheel = turnSight
	Input.onPressed("fire", function()
		pressedAt = os.clock()
		-- Shooting comes first: no more rounds go in.
		local loading = held and held.gun.inside and held.state.reload
		if
			loading
			and loading.kind ~= "close"
			and not Wear.lost(loading.kind)
			and (held :: Held).state.chambered
		then
			startReload()
		end
	end)
	Input.onPressed("reload", startReload)
	Input.onPressed("check", function()
		askedAt = os.clock()
	end)
	Input.onPressed("mode", function()
		if held and held.state.reload == nil then
			GunState.nextMode(held.gun, held.state)
			GunSounds.handling(held.gun, "selector")
			tell("GunMode")
		end
	end)
end

function GunController.start()
	GunController.keys()
	Net.event("GunState").OnClientEvent
		:Connect(
			function(id: string?, state: GunState.State, reloadLeft: number?, uid: string?, heard: number?)
				if heard and heard < asked then
					return -- from before what was done last; the next one comes
				end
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
				state.nextShotAt = if state.nextShotAt > 0 then now + state.nextShotAt else 0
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
			end
		)
	-- Other parts on the gun in the hands: draw it again.
	InventoryClient.onChanged(function()
		local h, item = held, heldItem()
		if h and item and item.id == h.gun.id and Gunsmith.look(item) ~= h.look then
			GunController.equip(item.id, h.state, true)
		end
	end)
	Net.event("GunFire").OnClientEvent:Connect(function(
		by: Model?, -- nil when their body is too far away to be here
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
		local ignore: { Instance } = if by then { by } else {}
		local bright = gun.reload == "beltBox" and theirs % TRACER_EVERY == 0
		Effects.bullet(origin, direction, {
			caliber = if ammo then ammo.caliber else gun.caliber,
			speed = speed,
			drag = Ballistics.drag(gun, speed),
			penetration = ammo and ammo.penetration,
			pellets = ammo and ammo.pellets,
			scatter = ammo and ammo.scatter,
			trail = if bright then "tracer" else "faint",
			ignore = ignore,
		})
		Effects.shotBy(gun, by, origin, direction)
		GunSounds.shotAt(gun, origin, loud)
	end)
	Stick.start()
	RunService:BindToRenderStep("Mover", Enum.RenderPriority.Camera.Value - 1, function(dt)
		GunController.stow("climb", false)
		Mover.handsFull = next(stowing) ~= nil
		local h, camera = held, workspace.CurrentCamera
		if camera then
			Stick.step(camera, dt)
		end
		Mover.step(dt, aim, GunController.busy(), {
			burden = (if h then Steady.burden(h.gun.weight, Mover.stance(), rest) else 1) * Ailing.tires(
				badArm()
			) * Laden.tires(Mover.load()),
			breath = if breath.holding then Steady.COST else 0,
		})
		GunController.stow("climb", Mover.climbing())
	end)
	RunService:BindToRenderStep("Gun", Enum.RenderPriority.Camera.Value + 1, GunController.step)
end

return GunController
