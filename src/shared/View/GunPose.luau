--!strict
-- Works out the whole first-person picture for one frame: where the gun, its
-- magazine and both hands are. Pure maths in camera space, so tests and the
-- offline preview pictures use exactly what the game shows.
local ArmPose = require("./ArmPose")
local Cycles = require("./Cycles")
local Ease = require("../Core/Ease")
local Grip = require("./Grip")
local GunParts = require("./GunParts")
local Guns = require("../Guns")
local Holds = require("./Holds")
local Reloads = require("./Reloads")
local Scopes = require("./Scopes")

export type Input = {
	aim: number, -- 0 hip, 1 sights up
	sprint: number,
	wall: number,
	check: number?, -- 0 to 1: held up to look at the magazine
	checked: number?, -- how far along that look is, 0..1
	looks: Reloads.Kind?, -- at the port of a jammed gun instead
	away: number?, -- 0 in the hands, 1 put away
	aside: number?, -- 1 sunk out of the way, both hands on it, while they look into something
	reload: { kind: Guns.ReloadKind, progress: number }?,
	cycle: number?, -- working the bolt or pump after a shot, 0..1
	sway: CFrame?, -- looking around, walking and breathing
	kick: CFrame?, -- recoil and knocks, around the shoulder
	at: CFrame?, -- the gun is held here, by a soldier seen from outside
	pouch: CFrame?, -- where that soldier keeps magazines
}

export type Hand = { position: Vector3, wrap: CFrame }

export type Output = {
	gun: CFrame,
	magazine: CFrame?, -- nil while there's none to show
	support: Vector3, -- end of the left arm
	trigger: Vector3, -- end of the right arm
	left: Holds.Arm, -- where those arms come from
	right: Holds.Arm,
	boltCatch: number, -- how far it's pressed, 0..1
	charge: number, -- how far the charging handle is back, 0..1
	lift: number, -- how far a bolt handle is turned up
	open: number, -- how far the cylinder, the barrels or the feed cover are open
	round: CFrame?, -- the round or clip in the hand: its end, pointing forward
	leftOff: number, -- how far each hand is from its place on the gun, 0..1
	rightOff: number,
}

local GunPose = {}

GunPose.ZERO = 180 -- studs (50 m) where the shot meets the sights
local HIP_ZERO = 60
local GRAVITY = 35

local function turn(degrees: Vector3): CFrame
	return CFrame.Angles(0, math.rad(degrees.Y), 0)
		* CFrame.Angles(math.rad(degrees.X), 0, 0)
		* CFrame.Angles(0, 0, math.rad(degrees.Z))
end

-- Where the sights look at `distance`, in the gun's own space.
local function sightTarget(rig: Guns.Rig, distance: number): Vector3
	local rear, front = rig.points.RearAperture, rig.points.FrontPost
	return rear + (front - rear).Unit * distance
end

-- What the hand pulls to bring up the first round.
local function handle(rig: Guns.Rig): Vector3
	return rig.pivots.ChargingHandle or rig.pivots.Bolt or rig.points.Port
end

-- The end of it, where the hand is.
local function knob(rig: Guns.Rig): Vector3
	return rig.grips.handle or handle(rig)
end

-- A gun with its handle far ahead comes closer to the other hand for a reload.
local SUNK = 0.45 -- of the way to being put away
local ARM = 2.08 -- studs

local function withinReach(rig: Guns.Rig, hold: Holds.Hold, gun: CFrame): CFrame
	local away = gun * handle(rig) - hold.left.shoulder
	return gun - away.Unit * math.max(0, away.Magnitude - ARM)
end

-- A magazine far back or a long one would be off the screen while it is changed,
-- so such a gun is held out further and higher. Its grip is far ahead, and the
-- arm on it would lie across it, so it also points across the view.
local NEAREST, LOWEST = 1.2, 0.52 -- studs ahead, and share of that below the middle
local OUT, UP = 0.75, 0.6 -- studs at most
local ACROSS_AT = 0.4 -- studs out that turn it all the way
local ACROSS = CFrame.Angles(0, math.rad(35), 0) * CFrame.Angles(0, 0, math.rad(15))
local ASIDE, LESS = 0.2, 0.25 -- studs to the right, and share of the lift it no longer needs

local function inSight(rig: Guns.Rig, hold: Holds.Hold, gun: CFrame): CFrame
	local foot = rig.grips.magazine
	if foot == nil or hold.reach == nil then
		return gun
	end
	local at = gun * foot
	local out = math.clamp(NEAREST + at.Z, 0, OUT)
	local up = math.clamp((at.Z - out) * LOWEST - at.Y, 0, UP)
	-- One on top of the gun is above that arm anyway.
	local share = if foot.Y > rig.points.PistolGrip.Y then 0 else math.min(out / ACROSS_AT, 1)
	local grip = CFrame.new(rig.points.PistolGrip)
	local spot = CFrame.new((gun * grip).Position)
	local across = spot * CFrame.new():Lerp(ACROSS, share) * spot:Inverse() * gun
	return across + Vector3.new(ASIDE * share, up * (1 - LESS * share), -out)
end

local MOVE = 0.35 -- studs a gun is held closer or further at most

-- How this gun is held: its kind's way, and for loading the one where its own way of
-- being loaded can be seen.
local AT_GRIP, BEHIND_GRIP = -0.12, 0.25 -- studs its magazine is behind the grip
local held: { [string]: Holds.Hold } = {}
local function holdOf(gun: Guns.Gun): Holds.Hold
	local hold = Holds.kinds[gun.hold]
	local way: string? = nil
	if Holds.loads[gun.reload] then
		way = gun.reload
	elseif hold.reach then
		local back = gun.rig.pivots.Magazine.Z - gun.rig.points.PistolGrip.Z
		way = if back > BEHIND_GRIP then "behind" elseif back > AT_GRIP then "inGrip" else nil
	end
	local load = if way then Holds.loads[way] else nil
	if way == nil or load == nil then
		return hold
	end
	local name = `{gun.hold}/{way}`
	local own = held[name]
	if own == nil then
		own = table.clone(hold)
		own.reload, own.loading = load.pose, load.arms
		held[name] = own
	end
	return own
end
GunPose.holdOf = holdOf

-- Gun placed by its grip and turned so its sights meet the middle of the screen.
local function pointedHold(rig: Guns.Rig, hold: Holds.Hold, pose: Holds.Pose): CFrame
	local grip = rig.points.PistolGrip
	local out = if hold.pull then rig.max.Z - grip.Z - hold.pull else 0
	if pose == hold.reload then
		out = math.min(out, 0) -- out of the shoulder
	end
	local at = pose.grip - Vector3.new(0, 0, math.clamp(out, -MOVE, MOVE))
	local target = sightTarget(rig, HIP_ZERO)
	-- Only leaning to the side, it still points there: the lean comes first then.
	local leans = pose.turn.X == 0 and pose.turn.Y == 0
	local rotation = if leans then turn(pose.turn) else CFrame.new()
	for _ = 1, 4 do
		local origin = at - rotation * grip
		local want = (Vector3.new(0, 0, -HIP_ZERO) - origin).Unit
		local have = (rotation * target).Unit
		local axis = have:Cross(want)
		if axis.Magnitude > 1e-7 then
			local angle = math.asin(math.clamp(axis.Magnitude, 0, 1))
			rotation = CFrame.fromAxisAngle(axis.Unit, angle) * rotation
		end
	end
	return CFrame.new(at) * (if leans then rotation else rotation * turn(pose.turn)) * CFrame.new(-grip)
end

-- While running a short gun would be all but below the view, so it's held higher.
local LONG, RAISE, RAISED_MOST = 1.55, 0.3, 0.2 -- studs from grip to muzzle, share, studs

local function sprintHold(rig: Guns.Rig, hold: Holds.Hold): CFrame
	local pose = pointedHold(rig, hold, hold.sprint)
	if hold.reach == nil then
		return pose
	end
	local ahead = rig.points.PistolGrip.Z - rig.points.Muzzle.Z
	return pose + Vector3.new(0, math.clamp((LONG - ahead) * RAISE, 0, RAISED_MOST), 0)
end

local CLOSEST = 0.3 -- studs from the eye to a sight
-- Irons one looks through a ring of, only 4 mm wide: from the usual place it is a
-- few pixels, so the eye comes right up to it. Any closer and the sight hides the
-- street. Roblox draws nothing nearer than 0.1. The AR-556 isn't in it: its aim is
-- approved as it is.
local RING = 0.26
local RINGS: { [string]: true } = {
	bh9_cicada = true,
	cm85_rampart = true,
	dw28_marshal = true,
	dw308_talon = true,
	dw36_granit = true,
	dw556_lancer = true,
	dw7_flint = true,
	hn16_meridian = true,
	hn20_stratus = true,
	hn76_paladin = true,
	k45_bramble = true,
	lmg556_anvil = true,
	mr556_carillon = true,
	sr308_longrun = true,
	sw20_tanager = true,
	t9_hornet = true,
	tg55_alder = true,
	vd54k_tundra = true,
}

-- Every other notch or bead: with the head all the way back at the stock it was a
-- twentieth of the screen wide. The coach gun's lever would stand in front of its bead.
local NOTCH = 0.5
local FROM_AFAR: { [string]: true } = { ar556_sentry = true, b20_coach = true }

-- Irons are small, so the whole view comes a little closer than with a red dot. Not
-- on a pistol, held far out, and not on the AR-556 (see above).
local CLOSER = 0.88
-- More of it where the rear sight is far down the gun (AKs, old rifles).
local FAR_SIGHT, CLOSER_YET = 0.6, 0.8 -- studs from the grip to the sight

function GunPose.irons(gun: Guns.Gun): number
	if gun.optic or gun.hold == "pistol" or gun.id == "ar556_sentry" then
		return 1
	end
	local points = gun.rig.points
	return if points.PistolGrip.Z - points.RearAperture.Z > FAR_SIGHT then CLOSER_YET else CLOSER
end

-- A dot or holo sight comes closer than its place on the gun puts it: its glass was
-- a twentieth of the screen, and the dot in it hard to find.
local GLASS, GLASS_NEAR, GLASS_FAR = 0.58, 0.36, 0.6 -- share, and studs from the eye

local function aimedHold(gun: Guns.Gun, hold: Holds.Hold): CFrame
	local rig = gun.rig
	local rear, front = rig.points.RearAperture, rig.points.FrontPost
	local eyeRelief = hold.eyeRelief
	if hold.pull then
		-- Never so close that the sight is in the eye.
		eyeRelief = math.max(CLOSEST, rig.max.Z - hold.eyeRelief - rear.Z)
	end
	if (RINGS[gun.id] or gun.ring) and not gun.optic then
		eyeRelief = math.min(eyeRelief, RING)
	elseif hold.pull and not gun.optic and not FROM_AFAR[gun.id] then
		eyeRelief = math.min(eyeRelief, NOTCH)
	end
	if hold.pull and gun.sight and Scopes.get(gun.sight, gun.magnified) == nil then
		eyeRelief = math.min(eyeRelief, math.clamp(eyeRelief * GLASS, GLASS_NEAR, GLASS_FAR))
	end
	local look = CFrame.lookAt(Vector3.zero, front - rear)
	return CFrame.new(0, 0, -eyeRelief) * look:Inverse() * CFrame.new(-rear)
end

-- Blends two gun poses around the grip, so the gun swings in the hand instead
-- of around some point in the air.
local function blend(rig: Guns.Rig, a: CFrame, b: CFrame, t: number): CFrame
	if t <= 0 then
		return a
	elseif t >= 1 then
		return b
	end
	local grip = CFrame.new(rig.points.PistolGrip)
	return (a * grip):Lerp(b * grip, t) * grip:Inverse()
end

-- A foregrip far ahead takes the shoulder along, as a pump does.
local FURTHER, LEAN = 0.82, 0.75 -- studs, and how much of it the shoulder does

-- What the other hand holds: a foregrip, the underside of the gun, or its grip.
local function supportAt(rig: Guns.Rig, hold: Holds.Hold): Vector3
	local grip = rig.points.PistolGrip
	if hold.reach == nil then
		return grip
	end
	local fist = rig.grips.hold
	if fist and fist.Z >= grip.Z - hold.reach - FURTHER then
		return fist
	end
	local z = math.max(rig.points.Handguard.Z, grip.Z - hold.reach)
	return Grip.under(rig, Grip.free(rig, z, rig.points.Handguard.Z))
end

local function reaching(rig: Guns.Rig, hold: Holds.Hold, arm: Holds.Arm): Holds.Arm
	if hold.reach == nil or rig.grips.hold == nil then
		return arm
	end
	local more = rig.points.PistolGrip.Z - hold.reach - supportAt(rig, hold).Z
	if more <= 0 then
		return arm
	end
	return {
		shoulder = arm.shoulder - Vector3.new(0, 0, more * LEAN),
		pole = arm.pole,
		back = arm.back,
		wide = arm.wide,
	}
end
GunPose.supportAt = supportAt

-- The firing hand's end, from the grip point: far enough in to close around it.
local TRIGGER_HAND = Vector3.new(-0.10, 0.02, -0.08)
-- A straight stock has its grip right behind the bolt: the hand comes around it
-- from below, or it would hide the gun and the sights.
local BELOW = -0.3
local PORT_HAND = Vector3.new(-0.05, -0.07, -0.06) -- pushing a round in
local PUSH = Vector3.new(0, 0, -0.1) -- and all the way
-- The firing hand on a bolt handle, which is on the right.
local BOLT_HAND = Vector3.new(0.02, -0.02, 0.04)
local CHARGE_HAND = Vector3.new(-0.03, 0.02, 0.05)
-- Pulled straight out of the well before it swings away.
local MAG_OUT = Vector3.new(-0.04, -0.62, 0.06)
local HALF_OUT = 0.32 -- share of that for a look
local MOUTH_OUT = 0.13 -- and where it catches on the edge of the well
local FOLLOW = 0.6 -- studs the hands on a pistol rise for a full turn upwards
local POUCH = CFrame.new(-0.45, -1.75, -0.55) * CFrame.Angles(math.rad(-35), math.rad(20), math.rad(15))
-- A magazine held up before the eyes: its side and the rounds on top.
local SHOWN = CFrame.new(-0.3, 0, -1.05) * CFrame.Angles(math.rad(22), math.rad(48), math.rad(-6))
local FIST_LOW = -0.55
local HEAVE = 0.035 -- studs a gun comes back with its handle
local TOSS = Vector3.new(-2.2, 0.3, 0.4) -- studs a second an old magazine is thrown aside with
local OVER = Vector3.new(-0.05, 0.3, 0.02) -- a hand ready to slap a handle
local FRONT_LUG = Vector3.new(0, 0, -0.12) -- what a magazine turns around, from its top
local UNDER_PORT = Vector3.new(0.05, -0.1, 0.02)
local RELEASE = Vector3.new(0.04, -0.13, 0.06) -- the bolt button under the port
local ROD = 0.3 -- studs from a cylinder to the end of its rod
local BREECH = Vector3.new(0, 0, -0.18) -- where the barrels end
local AHEAD = 0.6 -- of the way from its back to its pin
local FLICK = 0.3 -- a cover is thrown open this far and swings on by itself
local MOUTH = Vector3.new(-0.04, 0.02, 0.12) -- a hand at the mouth of what is open

-- Seconds a magazine that was let go takes for this many studs.
function GunPose.falls(studs: number): number
	return math.sqrt(2 * studs / GRAVITY)
end

-- The hand on the magazine, from the magazine's own pivot.
local function magazineHand(rig: Guns.Rig, hold: Holds.Hold): Vector3
	return (rig.grips.magazine or rig.pivots.Magazine) - rig.pivots.Magazine + hold.magazine
end

-- What lets the bolt go. Not every model has it as a part.
local function boltCatch(rig: Guns.Rig): Vector3
	local pivots = rig.pivots
	return pivots.BoltCatch
		or pivots.SlideStop
		or (pivots.MagRelease or pivots.Magazine) + Vector3.new(-0.06, 0.1, 0)
end
GunPose.boltCatch = boltCatch

-- The gun and how its parts are right now.
type Now = {
	gun: Guns.Gun,
	hold: Holds.Hold,
	pose: CFrame,
	charge: number,
	lift: number,
	open: number,
	pull: Vector3?,
	rock: number?,
	pouch: CFrame,
}

-- A round on its way lies in the hand: half of it shows, a little nose up.
local RISES, HELD = 18, 0.13 -- degrees, studs

-- Fed right in front of the eyes: only the fingertips are at it then, so the hand
-- doesn't hide what it does.
local BACK: { [string]: number } = { clip = 0.12, cylinder = 0.25, breakOpen = 0.08 } -- studs
local FEEDS: { [string]: boolean } = { port = true, pushed = true }

-- Where rounds go in, in the gun's own space.
function GunPose.mouth(gun: Guns.Gun, open: number): Vector3
	local rig = gun.rig
	local pivots = rig.pivots
	if gun.reload == "breakOpen" then
		return GunParts.hinged(gun, open) * BREECH + MOUTH
	elseif gun.reload == "cylinder" then
		return GunParts.hinged(gun, open) * pivots.Cylinder + MOUTH + Vector3.new(0, 0, 0.07)
	elseif gun.reload == "clip" then
		return rig.points.Port + Vector3.new(-0.08, 0.06, 0.08)
	end
	return (pivots.LoadingPort or pivots.Magazine) + PORT_HAND
end

local function handPlace(place: string, now: Now): (Vector3, CFrame)
	local gun, pose = now.gun, now.pose
	local rig, hold = gun.rig, now.hold
	local seated = pose * CFrame.new(rig.pivots.Magazine)
	local onMagazine = magazineHand(rig, hold)
	local travel = GunParts.travel(gun)
	if place == "handguard" then
		local back = Vector3.new(0, 0, if gun.action == "pump" then travel * now.charge else 0)
		local at = supportAt(rig, hold) + hold.support + back
		-- The barrels take the hand along.
		return pose * (if gun.reload == "breakOpen" then GunParts.hinged(gun, now.open) * at else at), seated
	elseif place == "boltCatch" then
		return pose * (boltCatch(rig) + Vector3.new(-0.05, -0.08, -0.06)), seated
	elseif place == "charge" then
		local bolt = GunParts.bolt(gun, now.charge, now.lift)
		return pose * (bolt * knob(rig) + CHARGE_HAND), seated
	elseif place == "over" or place == "slap" then
		local locked = knob(rig) + CHARGE_HAND + Vector3.new(0, 0, travel)
		return pose * (if place == "over" then locked + OVER else locked), seated
	elseif place == "chamber" then
		return pose * (rig.points.Port + UNDER_PORT), seated
	elseif place == "release" then
		return pose * (rig.points.Port + RELEASE), seated
	elseif place == "cover" then
		-- By its left side, well ahead of the latch: an arm to the back of it would
		-- lie right in front of the eyes.
		local back = gun.drill.latch or rig.points.Port
		local cover = back:Lerp(gun.drill.hinge or back, AHEAD)
		return pose * (GunParts.hinged(gun, math.min(now.open, FLICK)) * cover + Vector3.new(-0.12, 0.02, 0)),
			seated
	elseif place == "tray" then
		return pose * (rig.points.Port + Vector3.new(-0.16, 0.06, 0.02)), seated
	elseif place == "rod" or place == "struck" or place == "wheel" then
		local wheel = GunParts.hinged(gun, now.open) * (rig.pivots.Cylinder or rig.pivots.Magazine)
		local from = if place == "rod"
			then Vector3.new(0, 0.04, -ROD - 0.04)
			elseif place == "struck" then Vector3.new(0, 0.05, -ROD + 0.17)
			else Vector3.new(-0.07, 0, 0)
		return pose * (wheel + from), seated
	elseif place == "port" or place == "pushed" or (place == "seated" and rig.grips.magazine == nil) then
		local mouth = GunPose.mouth(gun, now.open)
		if gun.reload == "clip" then
			-- Pressed down from above.
			return pose * (if place == "port"
				then mouth + Vector3.new(-0.02, 0, 0)
				else mouth - Vector3.new(0, 0.06, 0)),
				seated
		end
		return pose * (if place == "pushed" then mouth + PUSH else mouth), seated
	elseif place == "seated" then
		return seated * onMagazine, seated
	elseif place == "rocked" or place == "mouth" or place == "peek" or place == "below" then
		local tilt = CFrame.new()
		if now.rock then
			tilt = CFrame.new(FRONT_LUG) * CFrame.Angles(math.rad(now.rock), 0, 0) * CFrame.new(-FRONT_LUG)
		end
		local out = now.pull or MAG_OUT
		local share = if place == "below"
			then 1
			elseif place == "peek" then HALF_OUT
			elseif place == "mouth" then MOUTH_OUT
			else 0
		local at = seated * CFrame.new(out * share) * tilt
		return at * onMagazine, at
	elseif place == "shown" then
		-- The fist by its foot stays where one sees it, however long it is.
		local by = magazineHand(rig, now.hold)
		local at = SHOWN + Vector3.new(0, FIST_LOW + math.abs(by.Y), 0)
		return at * onMagazine, at
	elseif place == "pouch" then
		return now.pouch * onMagazine, now.pouch
	end
	error(`unknown hand place {place}`)
end

-- Between which two places a hand is, and how far along.
local function between(keys: { Reloads.Key }, p: number): (string, string, number)
	local from, to = keys[#keys], keys[#keys]
	for i = 2, #keys do
		if p < keys[i].at then
			from, to = keys[i - 1], keys[i]
			break
		end
	end
	return from.place, to.place, if to.at > from.at then Ease.ramp(p, from.at, to.at) else 1
end

-- Where the hand is while it changes a magazine.
local CHANGING =
	{ seated = true, rocked = true, mouth = true, peek = true, below = true, shown = true, pouch = true }

-- How the gun is turned on top of its reload pose, around the grip.
local function leaning(line: { Reloads.Lean }, p: number): CFrame
	local from, to = line[#line], line[#line]
	for i, key in line do
		if p < key.at then
			from, to = line[math.max(1, i - 1)], key
			break
		end
	end
	local t = if to.at > from.at then Ease.ramp(p, from.at, to.at) else 1
	local move = (from.move or Vector3.zero):Lerp(to.move or Vector3.zero, t)
	return CFrame.new(move) * turn(from.turn:Lerp(to.turn, t))
end

-- On its way to the eye a gun isn't slid along a rail: the butt goes into the
-- shoulder first, so it leans over and the muzzle comes up last.
local RAISED = CFrame.new(0.02, -0.055, 0.03) * CFrame.Angles(math.rad(-2.2), math.rad(1.4), math.rad(-7))

local function raising(rig: Guns.Rig, aim: number): CFrame
	local grip = CFrame.new(rig.points.PistolGrip)
	return grip * CFrame.new():Lerp(RAISED, 4 * aim * (1 - aim)) * grip:Inverse()
end

local function armBetween(a: Holds.Arm, b: Holds.Arm, t: number): Holds.Arm
	return {
		shoulder = a.shoulder:Lerp(b.shoulder, t),
		pole = a.pole:Lerp(b.pole, t),
		back = (a.back or ArmPose.UP):Lerp(b.back or ArmPose.UP, t),
		wide = a.wide or b.wide,
	}
end

-- What the hands do for it with this gun.
local BEHIND = 0.1 -- studs its magazine is behind the grip
local function timelineOf(gun: Guns.Gun, kind: Reloads.Kind): Reloads.Timeline
	local lines = Reloads[gun.reload]
	local rig = gun.rig
	local hidden = gun.kind == "pistol" or rig.pivots.Magazine.Z > rig.points.PistolGrip.Z + BEHIND
	local held = if kind == "check" and hidden then lines.held else nil
	return held or lines[kind]
end
GunPose.timelineOf = timelineOf

-- How much of the pose for loading there is at this moment.
function GunPose.tipped(gun: Guns.Gun, kind: Reloads.Kind, p: number): number
	local timeline = timelineOf(gun, kind)
	return (timeline.tip or 1)
		* (if timeline.enter == false then 1 else Ease.ramp(p, 0, timeline.poseIn))
		* (if timeline.leave == false then 1 else 1 - Ease.ramp(p, timeline.poseOut[1], timeline.poseOut[2]))
end

function GunPose.solve(gun: Guns.Gun, input: Input): Output
	local rig = gun.rig
	local hold = holdOf(gun)
	local reload: { kind: Reloads.Kind, progress: number }? = if input.reload
		then { kind = input.reload.kind :: Reloads.Kind, progress = input.reload.progress }
		else nil
	local look = Ease.smooth(input.check or 0)
	if reload == nil and look > 0 then
		reload = { kind = (input.looks or "check") :: Reloads.Kind, progress = input.checked or 0.5 }
	else
		look = 1
	end
	local timeline = if reload then timelineOf(gun, reload.kind) else nil
	local p = if reload then reload.progress else 0

	local tippedBy = 0
	local pose = pointedHold(rig, hold, hold.hip)
	pose = blend(rig, pose, pointedHold(rig, hold, hold.wall), Ease.smooth(input.wall))
	pose = blend(rig, pose, sprintHold(rig, hold), Ease.smooth(input.sprint))
	local aim = Ease.smooth(input.aim)
	pose = blend(rig, pose, aimedHold(gun, hold), aim) * raising(rig, aim)
	local worked = if input.cycle then Cycles.get(gun.action) else nil
	if worked and timeline == nil then
		-- With the sights up it's held firmer, but it still goes with the hand.
		local grip = CFrame.new(rig.points.PistolGrip)
		local lean = CFrame.new():Lerp(leaning(worked.lean, input.cycle :: number), 1 - 0.3 * aim)
		pose = pose * grip * lean * grip:Inverse()
	end
	if timeline then
		tippedBy = GunPose.tipped(gun, (reload :: any).kind, p) * look
		local tipped = pointedHold(rig, hold, hold.reload)
		local from, to, t = between(timeline.hand, p)
		local out = (if CHANGING[from] then 1 - t else 0) + (if CHANGING[to] then t else 0)
		tipped = blend(rig, withinReach(rig, hold, tipped), inSight(rig, hold, tipped), out)
		pose = input.at or blend(rig, pose, tipped, tippedBy)
		if timeline.lean then
			local grip = CFrame.new(rig.points.PistolGrip)
			local lean = CFrame.new():Lerp(leaning(timeline.lean, p), look)
			pose = pose * grip * lean * grip:Inverse()
		end
		-- Swung out to the side or tipped up, but never further than the hand that
		-- stays at the front can follow. Seen from outside CarryPose takes care of that:
		-- these shoulders belong to one's own view.
		local front = if input.at
			then 0
			elseif timeline.tip == 0 then 1
			else tippedBy * ((if from == "handguard" then 1 - t else 0) + (if to == "handguard"
				then t
				else 0))
		if front > 0 then
			local arm = if hold.loading then armBetween(hold.left, hold.loading.left, tippedBy) else hold.left
			local far = pose * supportAt(rig, hold) - reaching(rig, hold, arm).shoulder
			pose -= far.Unit * math.max(0, far.Magnitude - ARM) * look * front
		end
		if timeline.push then
			local grip = CFrame.new(rig.points.PistolGrip)
			pose = pose * grip * CFrame.new():Lerp(leaning(timeline.push, p), look) * grip:Inverse()
		end
		local pulls = timeline.charge
		if pulls and pulls[1].share == 0 then
			pose = pose * CFrame.new(0, 0, HEAVE * Ease.along(p, pulls)) -- the gun comes along with the handle
		end
	end
	if input.at and timeline == nil then
		pose = input.at
	end
	pose = blend(rig, pose, pointedHold(rig, hold, hold.away), SUNK * Ease.smooth(input.aside or 0))
	local away = Ease.smooth(input.away or 0)
	pose = blend(rig, pose, pointedHold(rig, hold, hold.away), away)
	if input.sway then
		pose = input.sway * pose
	end
	if input.kick then
		-- Recoil turns the gun around the shoulder, at the end of the stock. A gun
		-- without one lifts both hands and turns around the wrists.
		local shoulder = if gun.kind == "pistol"
			then CFrame.new(0, rig.points.PistolGrip.Y - 0.1, rig.max.Z + 0.3)
			else CFrame.new(0, -0.1, rig.max.Z)
		pose = pose * shoulder * input.kick * shoulder:Inverse()
	end

	local now: Now =
		{ gun = gun, hold = hold, pose = pose, charge = 0, lift = 0, open = 0, pouch = input.pouch or POUCH }
	local boltCatch = 0
	local leftOff, rightOff = 0, 0
	local cycle = input.cycle
	if timeline then
		now.pull, now.rock = timeline.pull, timeline.rock
		now.charge = if timeline.charge then Ease.along(p, timeline.charge) else 0
		if timeline.open then
			now.open = Ease.along(p, timeline.open)
			if gun.reload == "clip" then
				now.charge, now.lift = GunParts.opened(now.open)
				now.open = 0
			end
		end
		if timeline.lift then
			now.lift = Ease.along(p, timeline.lift)
		end
		if timeline.bolt then
			boltCatch = Ease.window(
				p,
				timeline.bolt - 0.02,
				timeline.bolt,
				timeline.bolt + 0.02,
				timeline.bolt + 0.05
			)
		end
		local part = timeline.cycle
		if part then
			cycle = if p >= part[1] and p < part[2] then (p - part[1]) / (part[2] - part[1]) else nil
		end
	end
	local action = if cycle then Cycles.get(gun.action) else nil
	if cycle and action then
		local rack, up = action.rack, action.lift
		now.charge = Ease.window(cycle, rack[1], rack[2], rack[3], rack[4])
		now.lift = if up then Ease.window(cycle, up[1], up[2], up[3], up[4]) else 0
	end

	local rest = handPlace("handguard", now)
	local support: Vector3 = rest
	local magazine: CFrame? = pose * CFrame.new(rig.pivots.Magazine)
	local firing: Vector3 = hold.trigger or TRIGGER_HAND
	if hold.loading then
		firing = firing:Lerp(hold.loading.trigger, tippedBy)
	end
	local gripped: Vector3 = rig.points.PistolGrip + firing
	if hold.reach and gripped.Y > BELOW then
		gripped = Vector3.new(gripped.X, BELOW, gripped.Z)
	end
	local onGrip: Vector3 = pose * gripped
	local trigger: Vector3 = onGrip
	local function onBolt(): Vector3
		return pose * (GunParts.bolt(gun, now.charge, now.lift) * knob(rig) + BOLT_HAND)
	end
	if cycle and action and action.lift then
		local up = action.lift
		rightOff = Ease.window(cycle, 0, up[1], up[4], 1)
		trigger = trigger:Lerp(onBolt(), rightOff)
	end

	local round: CFrame? = nil
	if reload and timeline then
		local from, to, t = between(timeline.hand, p)
		local handA, magA = handPlace(from, now)
		local handB, magB = handPlace(to, now)
		support = handA:Lerp(handB, t)
		leftOff = (if from == "handguard" then 0 else 1 - t) + (if to == "handguard" then 0 else t)
		local stowed = timeline.stowed
		if stowed and p >= stowed[1] and p < stowed[2] then
			magazine = nil
		elseif p >= timeline.carry[1] and p < timeline.carry[2] then
			local carried = magA:Lerp(magB, t)
			support = carried * magazineHand(rig, hold)
			magazine = (magazine :: CFrame):Lerp(carried, look)
		elseif timeline.tossed and p >= timeline.tossed[1] and p < timeline.tossed[2] then
			local carried = magA:Lerp(magB, t)
			support = carried * magazineHand(rig, hold)
			magazine = carried
		elseif timeline.drop and p >= timeline.drop and p < timeline.carry[1] then
			if timeline.tossed then
				magazine = select(2, handPlace("below", now))
			end
			local seconds = (p - timeline.drop) * gun.reloadTime[reload.kind :: Guns.ReloadKind]
			local fall = 0.5 * GRAVITY * seconds * seconds
			-- Out of the well along the gun first, then straight down. Out of a hand it's
			-- thrown aside.
			local slid = if timeline.tossed then 0 else math.min(fall, 0.45)
			local aside = if timeline.tossed then TOSS * seconds else Vector3.zero
			magazine = if fall > 4
				then nil
				else CFrame.new(aside.X, aside.Y + slid - fall, aside.Z) * (magazine :: CFrame) * CFrame.new(
					0,
					-slid,
					0
				) * CFrame.Angles(math.rad(-60 * seconds), 0, math.rad(25 * seconds))
		end
		local held = timeline.round
		if held and p >= held[1] and p < held[2] then
			round = CFrame.new(support) * pose.Rotation
			if from == "pouch" or to == "pouch" then
				-- Comes up nose first and is turned level on the way.
				local level = if to == "pouch" then 1 - t else t
				round = round
					* CFrame.Angles(math.rad(RISES * (1 - level)), 0, 0)
					* CFrame.new(0, 0, HELD * (1 - level))
			end
		end
		local back = BACK[gun.reload]
		if back then
			local at = (if FEEDS[from] then 1 - t else 0) + (if FEEDS[to] then t else 0)
			local arm = (if hold.loading then hold.loading.left else hold.left).shoulder
			support += (arm - support).Unit * (back * at)
		end
		if timeline.right then
			local a, b, s = between(timeline.right, p)
			local bolt = onBolt()
			trigger = (if a == "charge" then bolt else onGrip):Lerp(if b == "charge" then bolt else onGrip, s)
			rightOff = (if a == "charge" then 1 - s else 0) + (if b == "charge" then s else 0)
		end
		if look < 1 then
			support, trigger = rest:Lerp(support, look), onGrip:Lerp(trigger, look)
			boltCatch *= look
		end
	end
	if away > 0 then
		-- The other hand lets go of a small gun on its way to the holster.
		local free = Vector3.new(-0.5, -2, -0.5)
		support = support:Lerp(free, if hold.reach then 0 else Ease.ramp(away, 0.1, 0.8))
	end

	if input.kick and gun.kind == "pistol" then
		-- The ends of the arms don't tip with the gun, so they go up a bit more than it
		-- does, or it would stand on the gloves while it kicks.
		local more = pose.UpVector * (math.max(0, input.kick.LookVector.Y) * FOLLOW)
		support += more * (1 - leftOff)
		trigger += more * (1 - rightOff)
	end

	local left = reaching(rig, hold, armBetween(hold.left, hold.leftAimed, Ease.smooth(input.aim)))
	local right = armBetween(hold.right, hold.rightAimed or hold.right, Ease.smooth(input.aim))
	if hold.loading then
		left = armBetween(left, hold.loading.left, tippedBy)
		-- On the bolt the arm comes from below again, or it would hide the action.
		right = armBetween(right, hold.loading.right, tippedBy * (1 - rightOff))
	end
	return {
		gun = pose,
		left = left,
		right = right,
		magazine = magazine,
		support = support,
		trigger = trigger,
		boltCatch = boltCatch,
		charge = now.charge * look,
		lift = now.lift * look,
		open = now.open * look,
		round = round,
		leftOff = leftOff,
		rightOff = rightOff,
	}
end

-- Where a shot goes: from the muzzle to the point the sights are on. Works at
-- the hip too, because the hip hold points the same line at the middle of the view.
function GunPose.shot(gun: Guns.Gun, gunFrame: CFrame, aimed: boolean): (Vector3, Vector3)
	local rig = gun.rig
	local muzzle = gunFrame * rig.points.Muzzle
	local target = gunFrame * sightTarget(rig, if aimed then GunPose.ZERO else HIP_ZERO)
	return muzzle, (target - muzzle).Unit
end

return GunPose
