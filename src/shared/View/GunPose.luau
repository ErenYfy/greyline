--!strict
-- Works out the whole first-person picture for one frame: where the gun, its
-- magazine and both hands are. Pure maths in camera space, so tests and the
-- offline preview pictures use exactly what the game shows.
local Cycles = require("./Cycles")
local Ease = require("../Core/Ease")
local Grip = require("./Grip")
local GunParts = require("./GunParts")
local Guns = require("../Guns")
local Holds = require("./Holds")
local Reloads = require("./Reloads")

export type Input = {
	aim: number, -- 0 hip, 1 sights up
	sprint: number,
	wall: number,
	check: number?, -- 0 to 1: held up to look at the magazine
	reload: { kind: Guns.ReloadKind, progress: number }?,
	cycle: number?, -- working the bolt or pump after a shot, 0..1
	sway: CFrame?, -- looking around, walking and breathing
	kick: CFrame?, -- recoil and knocks, around the shoulder
}

export type Hand = { position: Vector3, wrap: CFrame }

export type Output = {
	gun: CFrame,
	magazine: CFrame?, -- nil while there's none to show
	support: Vector3, -- end of the left arm
	trigger: Vector3, -- end of the right arm
	boltCatch: number, -- how far it's pressed, 0..1
	charge: number, -- how far the charging handle is back, 0..1
	lift: number, -- how far a bolt handle is turned up
	open: number, -- how far the cylinder or the barrels are open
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
local ARM = 2.08 -- studs

local function withinReach(rig: Guns.Rig, hold: Holds.Hold, gun: CFrame): CFrame
	local away = gun * handle(rig) - hold.left.shoulder
	return gun - away.Unit * math.max(0, away.Magnitude - ARM)
end

local MOVE = 0.35 -- studs a gun is held closer or further at most

-- Gun placed by its grip and turned so its sights meet the middle of the screen.
local function pointedHold(rig: Guns.Rig, hold: Holds.Hold, pose: Holds.Pose): CFrame
	local grip = rig.points.PistolGrip
	local out = if hold.pull then rig.max.Z - grip.Z - hold.pull else 0
	if pose == hold.reload then
		out = math.min(out, 0) -- out of the shoulder
	end
	local at = pose.grip - Vector3.new(0, 0, math.clamp(out, -MOVE, MOVE))
	local target = sightTarget(rig, HIP_ZERO)
	local rotation = CFrame.new()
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
	return CFrame.new(at) * rotation * turn(pose.turn) * CFrame.new(-grip)
end

local CLOSEST = 0.3 -- studs from the eye to a sight

local function aimedHold(rig: Guns.Rig, hold: Holds.Hold): CFrame
	local rear, front = rig.points.RearAperture, rig.points.FrontPost
	local eyeRelief = hold.eyeRelief
	if hold.pull then
		-- Never so close that the sight is in the eye.
		eyeRelief = math.max(CLOSEST, rig.max.Z - hold.eyeRelief - rear.Z)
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

-- What the other hand holds: the underside of the gun, or the grip.
local function supportAt(rig: Guns.Rig, hold: Holds.Hold): Vector3
	local grip = rig.points.PistolGrip
	if hold.reach then
		return Grip.under(rig, math.max(rig.points.Handguard.Z, grip.Z - hold.reach))
	end
	return grip
end
GunPose.supportAt = supportAt

-- The firing hand's end, from the grip point: far enough in to close around it.
local TRIGGER_HAND = Vector3.new(-0.10, 0.02, -0.08)
local PORT_HAND = Vector3.new(-0.05, -0.07, -0.06) -- pushing a round in
-- The firing hand on a bolt handle, which is on the right.
local BOLT_HAND = Vector3.new(0.02, -0.02, 0.04)
local CHARGE_HAND = Vector3.new(-0.03, 0.02, 0.05)
-- Pulled straight out of the well before it swings away.
local MAG_OUT = Vector3.new(-0.04, -0.62, 0.06)
local POUCH = CFrame.new(-0.45, -1.75, -0.55) * CFrame.Angles(math.rad(-35), math.rad(20), math.rad(15))

-- The hand on the magazine, from the magazine's own pivot.
local function magazineHand(rig: Guns.Rig, hold: Holds.Hold): Vector3
	return (rig.grips.magazine or rig.pivots.Magazine) - rig.pivots.Magazine + hold.magazine
end

local function handPlace(
	place: string,
	gun: CFrame,
	rig: Guns.Rig,
	hold: Holds.Hold,
	charge: number,
	pull: Vector3?,
	lift: number?
): (Vector3, CFrame)
	local seated = gun * CFrame.new(rig.pivots.Magazine)
	local onMagazine = magazineHand(rig, hold)
	if place == "handguard" then
		return gun * (supportAt(rig, hold) + hold.support), seated
	elseif place == "boltCatch" then
		return gun * ((rig.pivots.BoltCatch or rig.pivots.SlideStop) + Vector3.new(-0.05, -0.08, -0.06)),
			seated
	elseif place == "charge" then
		local back = Vector3.new(0, 0, GunParts.travel(rig) * charge)
		return gun * (GunParts.bolt(0, lift or 0) * knob(rig) + CHARGE_HAND + back), seated
	elseif place == "port" or (place == "seated" and rig.grips.magazine == nil) then
		local port = rig.pivots.LoadingPort or rig.pivots.Cylinder or rig.points.Port
		return gun * (port + PORT_HAND), seated
	elseif place == "seated" then
		return seated * onMagazine, seated
	elseif place == "below" then
		local below = seated * CFrame.new(pull or MAG_OUT)
		return below * onMagazine, below
	elseif place == "pouch" then
		return POUCH * onMagazine, POUCH
	end
	error(`unknown hand place {place}`)
end

function GunPose.solve(gun: Guns.Gun, input: Input): Output
	local rig = gun.rig
	local hold = Holds[gun.hold]
	local reload = input.reload
	local timeline = if reload then Reloads[gun.reload][reload.kind] else nil

	local pose = pointedHold(rig, hold, hold.hip)
	pose = blend(rig, pose, pointedHold(rig, hold, hold.wall), Ease.smooth(input.wall))
	pose = blend(rig, pose, pointedHold(rig, hold, hold.sprint), Ease.smooth(input.sprint))
	pose = blend(rig, pose, aimedHold(rig, hold), Ease.smooth(input.aim))
	if reload and timeline then
		local p = reload.progress
		local share = (if timeline.enter == false then 1 else Ease.ramp(p, 0, timeline.poseIn))
			* (
				if timeline.leave == false
					then 1
					else 1 - Ease.ramp(p, timeline.poseOut[1], timeline.poseOut[2])
			)
		pose = blend(rig, pose, withinReach(rig, hold, pointedHold(rig, hold, hold.reload)), share)
	end
	local check = Ease.smooth(input.check or 0)
	pose = blend(rig, pose, withinReach(rig, hold, pointedHold(rig, hold, hold.reload)), check)
	if input.sway then
		pose = input.sway * pose
	end
	if input.kick then
		-- Recoil turns the gun around the shoulder, at the end of the stock.
		local shoulder = CFrame.new(0, -0.1, rig.max.Z)
		pose = pose * shoulder * input.kick * shoulder:Inverse()
	end

	local support = handPlace("handguard", pose, rig, hold, 0)
	local magazine: CFrame? = pose * CFrame.new(rig.pivots.Magazine)
	local boltCatch, charge, lift, open = 0, 0, 0, 0
	if check > 0 then
		support = support:Lerp(handPlace("seated", pose, rig, hold, 0), check)
	end
	local trigger = pose * (rig.points.PistolGrip + TRIGGER_HAND)
	local cycle = input.cycle

	if reload and timeline then
		local p = reload.progress
		local keys = timeline.hand
		local from, to = keys[#keys], keys[#keys]
		for i = 2, #keys do
			if p < keys[i].at then
				from, to = keys[i - 1], keys[i]
				break
			end
		end
		local t = if to.at > from.at then Ease.ramp(p, from.at, to.at) else 1
		local pull = timeline.charge
		if pull then
			charge = Ease.window(p, pull[1], pull[2], pull[2] + 0.01, pull[3])
		end
		if timeline.open then
			open = Ease.along(p, timeline.open)
			if gun.reload == "clip" then
				charge, lift = open, open
			end
		end
		local part = timeline.cycle
		if part then
			cycle = if p >= part[1] and p < part[2] then (p - part[1]) / (part[2] - part[1]) else nil
		end
		local handA, magA = handPlace(from.place, pose, rig, hold, charge, timeline.pull, lift)
		local handB, magB = handPlace(to.place, pose, rig, hold, charge, timeline.pull, lift)
		support = handA:Lerp(handB, t)
		if p >= timeline.carry[1] and p < timeline.carry[2] then
			magazine = magA:Lerp(magB, t)
			support = (magazine :: CFrame) * magazineHand(rig, hold)
		elseif timeline.drop and p >= timeline.drop and p < timeline.carry[1] then
			local seconds = (p - timeline.drop) * gun.reloadTime[reload.kind]
			local fall = 0.5 * GRAVITY * seconds * seconds
			magazine = if fall > 4
				then nil
				else CFrame.new(0, -fall, 0) * (magazine :: CFrame) * CFrame.Angles(
					math.rad(-60 * seconds),
					0,
					math.rad(25 * seconds)
				)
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
	end

	local action = if cycle then Cycles.get(gun.action) else nil
	if cycle and action then
		local rack, up = action.rack, action.lift
		charge = Ease.window(cycle, rack[1], rack[2], rack[3], rack[4])
		local back = Vector3.new(0, 0, GunParts.travel(rig) * charge)
		if up then
			lift = Ease.window(cycle, up[1], up[2], up[3], up[4])
			local onBolt = pose * (GunParts.bolt(charge, lift) * knob(rig) + BOLT_HAND)
			trigger = trigger:Lerp(onBolt, Ease.window(cycle, 0, up[1], up[4], 1))
		elseif reload == nil then
			support += pose:VectorToWorldSpace(back)
		end
	end

	return {
		gun = pose,
		magazine = magazine,
		support = support,
		trigger = trigger,
		boltCatch = boltCatch,
		charge = charge,
		lift = lift,
		open = open,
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
