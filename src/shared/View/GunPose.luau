--!strict
-- Works out the whole first-person picture for one frame: where the gun, its
-- magazine and both hands are. Pure maths in camera space, so tests and the
-- offline preview pictures use exactly what the game shows.
local Ease = require("../Core/Ease")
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

-- Gun placed by its grip and turned so its sights meet the middle of the screen.
local function pointedHold(rig: Guns.Rig, pose: Holds.Pose): CFrame
	local grip = rig.points.PistolGrip
	local target = sightTarget(rig, HIP_ZERO)
	local rotation = CFrame.new()
	for _ = 1, 4 do
		local origin = pose.grip - rotation * grip
		local want = (Vector3.new(0, 0, -HIP_ZERO) - origin).Unit
		local have = (rotation * target).Unit
		local axis = have:Cross(want)
		if axis.Magnitude > 1e-7 then
			local angle = math.asin(math.clamp(axis.Magnitude, 0, 1))
			rotation = CFrame.fromAxisAngle(axis.Unit, angle) * rotation
		end
	end
	return CFrame.new(pose.grip) * rotation * turn(pose.turn) * CFrame.new(-grip)
end

local function aimedHold(rig: Guns.Rig, eyeRelief: number): CFrame
	local rear, front = rig.points.RearAperture, rig.points.FrontPost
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

-- The firing hand's end, from the grip point: far enough in to close around it.
local TRIGGER_HAND = Vector3.new(-0.10, 0.02, -0.08)
-- Where the hand holds the magazine, measured from the magazine's own pivot.
local MAG_HAND = Vector3.new(-0.10, -0.36, 0.02)
local CHARGE_HAND = Vector3.new(-0.12, 0.02, 0.05)
local MAG_OUT = 0.62 -- studs pulled straight out of the well before it swings away
local POUCH = CFrame.new(-0.45, -1.75, -0.55) * CFrame.Angles(math.rad(-35), math.rad(20), math.rad(15))

local function handPlace(
	place: string,
	gun: CFrame,
	rig: Guns.Rig,
	hold: Holds.Hold,
	charge: number
): (Vector3, CFrame)
	local seated = gun * CFrame.new(rig.pivots.Magazine)
	if place == "handguard" then
		return gun * (rig.points.Handguard + hold.support), seated
	elseif place == "boltCatch" then
		return gun * (rig.pivots.BoltCatch + Vector3.new(-0.08, -0.13, 0.02)), seated
	elseif place == "charge" then
		local handle = rig.pivots.ChargingHandle or rig.pivots.Bolt
		return gun * (handle + CHARGE_HAND + Vector3.new(0, 0, GunParts.BOLT_TRAVEL * charge)), seated
	elseif place == "seated" then
		return seated * MAG_HAND, seated
	elseif place == "below" then
		local below = seated * CFrame.new(-0.04, -MAG_OUT, 0.06)
		return below * MAG_HAND, below
	elseif place == "pouch" then
		return POUCH * MAG_HAND, POUCH
	end
	error(`unknown hand place {place}`)
end

function GunPose.solve(gun: Guns.Gun, input: Input): Output
	local rig = gun.rig
	local hold = Holds[gun.hold]
	local reload = input.reload
	local timeline = if reload then Reloads[gun.reload][reload.kind] else nil

	local pose = pointedHold(rig, hold.hip)
	pose = blend(rig, pose, pointedHold(rig, hold.wall), Ease.smooth(input.wall))
	pose = blend(rig, pose, pointedHold(rig, hold.sprint), Ease.smooth(input.sprint))
	pose = blend(rig, pose, aimedHold(rig, hold.eyeRelief), Ease.smooth(input.aim))
	if reload and timeline then
		local p = reload.progress
		local share = Ease.ramp(p, 0, timeline.poseIn)
			* (1 - Ease.ramp(p, timeline.poseOut[1], timeline.poseOut[2]))
		pose = blend(rig, pose, pointedHold(rig, hold.reload), share)
	end
	local check = Ease.smooth(input.check or 0)
	pose = blend(rig, pose, pointedHold(rig, hold.reload), check)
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
	local boltCatch, charge = 0, 0
	if check > 0 then
		support = support:Lerp(handPlace("seated", pose, rig, hold, 0), check)
	end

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
		local handA, magA = handPlace(from.place, pose, rig, hold, charge)
		local handB, magB = handPlace(to.place, pose, rig, hold, charge)
		support = handA:Lerp(handB, t)
		if p >= timeline.carry[1] and p < timeline.carry[2] then
			magazine = magA:Lerp(magB, t)
			support = (magazine :: CFrame) * MAG_HAND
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

	return {
		gun = pose,
		magazine = magazine,
		support = support,
		trigger = pose * (rig.points.PistolGrip + TRIGGER_HAND),
		boltCatch = boltCatch,
		charge = charge,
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
