--!strict
-- How a whole soldier looks from outside at one moment: legs that step without
-- sliding, the chest behind the gun, both arms where the hands have to be.
-- Pure maths on the one body everybody has (Wear/Soldier), in studs. The answer
-- is one turn for every joint, on top of how it is at rest. The server poses
-- its bodies with it, and every screen draws the moves in between.
local ActPose = require("./ActPose")
local CarryPose = require("./CarryPose")
local ClimbPose = require("./ClimbPose")
local KickPose = require("./KickPose")
local Ease = require("../Core/Ease")
local GunParts = require("./GunParts")
local GunPose = require("./GunPose")
local GunTypes = require("../Guns/Types")
local Movement = require("../Movement")
local WorldSounds = require("../WorldSounds")

-- How far a foot is turned from where it belongs, in radians, and how high it is.
export type Foot = { turn: number, up: number }

export type Input = {
	velocity: Vector3?, -- studs a second, seen from the body
	moving: number?, -- 0 standing to 1 on the way, while that changes
	phase: number?, -- 0 to 1 over two steps; the left foot lands at 0, the right at 0.5
	crouch: number?, -- 0 upright, 1 all the way down
	bend: number?, -- 1 just going down, -1 just getting up
	prone: number?, -- 0 to 1
	lean: number?, -- -1 to 1
	aside: number?, -- -1 to 1
	air: number?, -- 1 off the ground
	pitch: number?, -- radians up
	gun: GunTypes.Gun?,
	low: number?, -- 1 carried, 0 aimed
	armed: number?, -- 0 empty hands at the side, 1 ready for the gun
	away: number?, -- 1 hanging from its sling, or in the holster
	drawn: boolean?, -- it comes from the back, where the guns hang that nobody holds (Wear/Slung)
	reload: { kind: GunTypes.ReloadKind, progress: number }?,
	cycle: number?, -- 0 to 1 while the bolt or pump is worked
	kick: number?, -- 0 to 1 right after a shot
	act: ActPose.Pose?,
	doing: number?, -- how much of the act the arms do, 0 to 1
	breath: number?, -- seconds, for standing still
	shift: { left: Vector3, right: Vector3 }?, -- hands on their way from another gun
	push: Vector3?, -- studs a second gained each second, seen from the body
	glance: number?, -- radians the head is turned to the left of the chest's way
	nod: number?, -- radians it looks further down
	hurt: Vector3?, -- the way a hit just threw them, 0 to 1 long, seen from the body
	limp: number?, -- 0 to 1, on the right leg
	climb: ClimbPose.Climbing?, -- getting over a wall
	boot: number?, -- seconds since they began to kick a door
	planted: { [string]: Foot }?, -- feet that stay where they are while the body turns
}

export type Output = {
	joints: { [string]: CFrame },
	chest: CFrame, -- the upper torso, from the middle of the body
	gun: CFrame?, -- in the upper torso's space
	held: GunPose.Output?, -- while its parts move: where the magazine and the rest are
	left: Vector3, -- the middle of each hand, in the upper torso's space
	right: Vector3,
	look: CFrame, -- between the shoulders and facing ahead: what ActPose is made in
}

local BodyPose = {}

local SIDES: { [string]: number } = { Left = -1, Right = 1 }

-- Where the parts meet: in the part above, and in the part below.
BodyPose.JOINTS = {
	Root = { "HumanoidRootPart", "LowerTorso", Vector3.new(0, -1, 0), Vector3.new(0, -0.2, 0) },
	Waist = { "LowerTorso", "UpperTorso", Vector3.new(0, 0.2, 0), Vector3.new(0, -0.8, 0) },
	Neck = { "UpperTorso", "Head", Vector3.new(0, 0.8, 0), Vector3.new(0, -0.6, 0) },
	LeftShoulder = { "UpperTorso", "LeftUpperArm", Vector3.new(-1, 0.563, 0), Vector3.new(0.5, 0.394, 0) },
	LeftElbow = { "LeftUpperArm", "LeftLowerArm", Vector3.new(0, -0.334, 0), Vector3.new(0, 0.259, 0) },
	LeftWrist = { "LeftLowerArm", "LeftHand", Vector3.new(0, -0.501, 0), Vector3.new(0, 0.125, 0) },
	RightShoulder = { "UpperTorso", "RightUpperArm", Vector3.new(1, 0.563, 0), Vector3.new(-0.5, 0.394, 0) },
	RightElbow = { "RightUpperArm", "RightLowerArm", Vector3.new(0, -0.334, 0), Vector3.new(0, 0.259, 0) },
	RightWrist = { "RightLowerArm", "RightHand", Vector3.new(0, -0.501, 0), Vector3.new(0, 0.125, 0) },
	LeftHip = { "LowerTorso", "LeftUpperLeg", Vector3.new(-0.5, -0.2, 0), Vector3.new(0, 0.421, 0) },
	LeftKnee = { "LeftUpperLeg", "LeftLowerLeg", Vector3.new(0, -0.401, 0), Vector3.new(0, 0.379, 0) },
	LeftAnkle = { "LeftLowerLeg", "LeftFoot", Vector3.new(0, -0.547, 0), Vector3.new(0, 0.102, 0) },
	RightHip = { "LowerTorso", "RightUpperLeg", Vector3.new(0.5, -0.2, 0), Vector3.new(0, 0.421, 0) },
	RightKnee = { "RightUpperLeg", "RightLowerLeg", Vector3.new(0, -0.401, 0), Vector3.new(0, 0.379, 0) },
	RightAnkle = { "RightLowerLeg", "RightFoot", Vector3.new(0, -0.547, 0), Vector3.new(0, 0.102, 0) },
} :: { [string]: { any } }

-- From the top down, so a part's place is known before the next one's.
BodyPose.ORDER = {
	"Root",
	"Waist",
	"Neck",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
	"RightHip",
	"RightKnee",
	"RightAnkle",
}

BodyPose.HEIGHT = 3 -- from the ground to the middle of the body
local THIGH, SHIN = 0.822, 0.926
local LEG = THIGH + SHIN
local SOLE = 0.252 -- from the ankle down
BodyPose.LEG, BodyPose.SOLE = LEG, SOLE

-- Sitting on the ground: how far the hips go down, where the feet stand from the
-- middle of the body, and how far the back is bent, awake and asleep.
BodyPose.SEAT = {
	down = 1.86,
	ankle = Vector3.new(0.5, SOLE - BodyPose.HEIGHT, -1.28),
	awake = 0.12,
	asleep = 0.62,
	idles = { sit = true, eat = true, sleep = true } :: { [string]: boolean },
}
-- Going to bed: first down on its edge with the feet on the floor, then over onto
-- the back. `lies` is where the body ends up, as the middle of a standing one that
-- has been laid down; `much` goes from 0, standing beside it, to 1. Everything is
-- seen from the body that stands there with its back to the bed. Gives the hips,
-- both ankles (left, right) and how the feet are turned.
local EDGE = 0.45 -- the share of the way at which they sit
local KNEE, AHEAD = 1.05, 0.95 -- from the hips to the ankles of somebody who sits
function BodyPose.bed(
	lies: CFrame,
	much: number,
	hips: CFrame
): (CFrame, Vector3, Vector3, CFrame, number, number)
	local sits = Ease.smooth(math.clamp(much / EDGE, 0, 1))
	local down = Ease.smooth(math.clamp((much - EDGE) / (1 - EDGE), 0, 1))
	local laid = lies * CFrame.new(0, -0.8, 0)
	local edge = Vector3.new(laid.X, laid.Y + 0.1, laid.Z - 0.95)
	local deep = math.min(KNEE, edge.Y + BodyPose.HEIGHT - SOLE) -- down to the floor at most
	local far = AHEAD + 0.6 * (KNEE - deep)
	local at = hips:Lerp(CFrame.new(edge), sits):Lerp(laid, down)
	local lift = Vector3.new(0, 0.6 * math.sin(math.pi * down), 0) -- over the edge
	local function ankle(side: number): Vector3
		local stands = Vector3.new(0.5 * side, SOLE - BodyPose.HEIGHT, 0)
		local seated = edge + Vector3.new(0.5 * side, -deep, -far)
		local out = lies * Vector3.new(0.42 * side, SOLE - BodyPose.HEIGHT + 0.05, 0.05)
		return stands:Lerp(seated, sits):Lerp(out, down) + lift
	end
	return at, ankle(-1), ankle(1), CFrame.new():Lerp(lies.Rotation, down), sits, down
end

local TOE = 0.42 -- from the ankle to where the foot rolls off
local HEEL = math.rad(52) -- how far the heel is up when the foot leaves
local STEEP = math.rad(62) -- up or down; more would fold a body in half
local SQUAT = 0.35 -- the chest sinks between the thighs this far in a full crouch
local SHORT, DRAG = 0.5, 0.65 -- how much shorter and lower a bad leg steps
local BEHIND = 0.2 -- a step reaches this share further back than ahead
local BESIDE = 0.5 -- the arm hangs this far beside its shoulder joint
local UPPER = 0.728 -- shoulder to elbow
local FORE = 0.76 + 0.125 -- elbow to the middle of the hand
local HAND = 0.17 -- and from there to its end
-- A hand that knocks on the gun: where, and how it comes off.
local RAP, RAISED = Vector3.new(-0.3, 0.05, -0.35), Vector3.new(-0.5, 0.3, 0.1)

BodyPose.BODY = {
	leftShoulder = Vector3.new(-1, 0.563, 0),
	rightShoulder = Vector3.new(1, 0.563, 0),
	arm = math.sqrt((UPPER + FORE) ^ 2 + BESIDE ^ 2), -- shoulder to the middle of the hand
} :: CarryPose.Body

local SHAKEN = 0.55 -- how far down the gun comes to shake a case out

local HIP_TURN = math.rad(42) -- how far the hips turn to where the feet go
local SIDE_ON = math.rad(14) -- how far they are turned along with the chest

local PUSH = 0.0075 -- radians they lean into each stud of gained speed
local MOST_PUSH = 0.2
local RUN_SWING = math.rad(13) -- how far the shoulders turn against the hips in a run
local BEHIND_LEGS = 0.4 -- radians of two steps the arms and shoulders come after the legs
local STAY = 0.6 -- how much of a turn the hips leave to the chest while the feet still stand the old way
local HIP_STEP, HIP_DROP = math.rad(6), math.rad(3.5) -- the hip goes ahead with its leg, and sinks when that is lifted

-- Walking -------------------------------------------------------------------

-- Half of how far a foot goes back while it is on the ground, and for which share
-- of two steps it is there. At more than a walk both feet leave the ground.
local function reaching(speed: number, share: number?): (number, number)
	local reach = math.min(0.45 + speed * 0.055, 1.2) * (share or 1)
	local stride = WorldSounds.stride(speed)
	local down = math.min(0.64, reach / stride)
	return down * stride, down
end

-- How a foot moves in one cycle of two steps: how far ahead of the hip it is
-- along the way, how high, and how far the heel is up. On the ground it goes
-- back exactly as fast as the body goes ahead, so it stays where it was put. A
-- leg that hurts is let off sooner: `share` of the usual way.
function BodyPose.foot(phase: number, speed: number, share: number?): (number, number, number)
	local reach, down = reaching(speed, share)
	local p = phase % 1
	local middle = -BEHIND * reach
	if p < down then
		local t = p / down
		return middle + reach * (1 - 2 * t), 0, Ease.ramp(t, 0.45, 1) * HEEL
	end
	local t = (p - down) / (1 - down)
	-- It leaves and lands nearly at the speed of the ground.
	local slope = -0.9 * reach / down * (1 - down)
	local ahead = middle + reach * (-4 * t ^ 3 + 6 * t ^ 2 - 1) + slope * (2 * t ^ 3 - 3 * t ^ 2 + t)
	local quick = Ease.clamp01(speed / Movement.SPRINT)
	local high = (0.12 + 0.5 * quick) * math.sin(math.pi * t) ^ 1.4
	return ahead, high, HEEL * (1 - Ease.smooth(t * 1.5))
end

-- Limbs ---------------------------------------------------------------------

-- Turns -Y to `along`, keeping X as close to `side` as it can be.
local function hanging(along: Vector3, side: Vector3): CFrame
	local y = -along.Unit
	local x = (side - y * side:Dot(y)).Unit
	return CFrame.fromMatrix(Vector3.zero, x, y, x:Cross(y))
end

-- Two bones from a joint to a point. The knee goes to the front.
function BodyPose.leg(hip: Vector3, ankle: Vector3, side: Vector3): (CFrame, CFrame)
	local away = ankle - hip
	local far = math.clamp(away.Magnitude, math.abs(THIGH - SHIN) + 0.05, LEG * 0.999)
	local above = math.acos(math.clamp((THIGH ^ 2 + far ^ 2 - SHIN ^ 2) / (2 * THIGH * far), -1, 1))
	local below = math.acos(math.clamp((SHIN ^ 2 + far ^ 2 - THIGH ^ 2) / (2 * SHIN * far), -1, 1))
	local line = hanging(away, side)
	return line * CFrame.Angles(above, 0, 0), line * CFrame.Angles(-below, 0, 0)
end

-- The arm to a hand. An elbow is a hinge, so the whole arm works in one plane,
-- which starts beside the shoulder joint and holds the hand. Which way the upper
-- arm and the lower arm are turned, in the upper torso's space. `lifted` turns that
-- plane, so the elbow goes out to the side: 0 is down, a quarter turn is level.
function BodyPose.arm(right: boolean, hand: Vector3, lifted: number?): (CFrame, CFrame)
	local out = if right then BESIDE else -BESIDE
	local shoulder = if right then BodyPose.BODY.rightShoulder else BodyPose.BODY.leftShoulder
	local reach = ActPose.within(shoulder, BodyPose.BODY.arm, hand) - shoulder
	local long = math.max(reach.Magnitude, BESIDE + 0.2)
	local way = reach.Unit
	local side = (Vector3.new(1, 0, 0) - way * way.X).Unit
	local turn = if right then lifted or 0 else -(lifted or 0)
	side = side * math.cos(turn) + side:Cross(way) * math.sin(turn)
	local share = out / long
	local hinge = way * share + side * math.sqrt(1 - share * share)
	local along = way * long - hinge * out
	local far = math.clamp(along.Magnitude, FORE - UPPER + 0.05, (UPPER + FORE) * 0.999)
	local above = math.acos(math.clamp((UPPER ^ 2 + far ^ 2 - FORE ^ 2) / (2 * UPPER * far), -1, 1))
	local below = math.acos(math.clamp((FORE ^ 2 + far ^ 2 - UPPER ^ 2) / (2 * FORE * far), -1, 1))
	local line = hanging(along, hinge)
	return line * CFrame.Angles(-above, 0, 0), line * CFrame.Angles(below, 0, 0)
end

-- Where the elbow is and which way the lower arm hangs from it.
function BodyPose.fore(right: boolean, hand: Vector3): CFrame
	local upper, lower = BodyPose.arm(right, hand)
	local shoulder = if right then BodyPose.BODY.rightShoulder else BodyPose.BODY.leftShoulder
	local elbow = shoulder + upper * Vector3.new(if right then BESIDE else -BESIDE, -UPPER, 0)
	return CFrame.new(elbow) * lower
end

-- The gun -------------------------------------------------------------------

local SLUNG = CFrame.new(0.05, -0.2, -0.78)
	* CFrame.Angles(0, 0, math.rad(38))
	* CFrame.Angles(math.rad(-90), 0, 0)
	* CFrame.Angles(0, 0, math.rad(90))
local HOLSTER = CFrame.new(1.12, -1.35, 0.1) * CFrame.Angles(math.rad(-90), 0, 0)

-- The grip beside the right shoulder blade, the muzzle down.
local BEHIND_BACK = CFrame.new(1.2, -0.05, 0.6) * CFrame.Angles(math.rad(-105), 0, 0)

local function stored(gun: GunTypes.Gun, drawn: boolean?): CFrame
	if gun.hold == "pistol" then
		return HOLSTER * CFrame.new(-gun.rig.points.PistolGrip)
	end
	local rig = gun.rig
	if drawn then
		return BEHIND_BACK * CFrame.new(-rig.points.PistolGrip)
	end
	return SLUNG * CFrame.new(-(rig.min + rig.max) / 2)
end

-- Around the grip, so it swings in the hand.
local function between(gun: GunTypes.Gun, a: CFrame, b: CFrame, t: number): CFrame
	local grip = CFrame.new(gun.rig.points.PistolGrip)
	return (a * grip):Lerp(b * grip, t) * grip:Inverse()
end

-- The whole body --------------------------------------------------------------

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function solve(input: Input, prone: boolean): Output
	local joints: { [string]: CFrame } = {}
	local pitch = math.clamp(input.pitch or 0, -STEEP, STEEP)
	local lean = math.rad(Movement.LEAN) * (input.lean or 0)
	local gun, away = input.gun, input.away or 0
	local armed = if gun then Ease.smooth(input.armed or 1) else 0
	local velocity = flat(input.velocity or Vector3.zero)
	local speed, phase = velocity.Magnitude, input.phase or 0
	local moving = Ease.smooth(input.moving or 1) * Ease.smooth(speed / 2.5)
	local fast = Ease.clamp01((speed - Movement.WALK) / (Movement.SPRINT - Movement.WALK))
	local crouch, air = Ease.clamp01(input.crouch or 0), Ease.smooth(input.air or 0)
	local climb = if input.climb and not prone then ClimbPose.solve(input.climb) else nil
	if climb then
		crouch = math.max(crouch, climb.down)
	end
	local boot = if input.boot and not prone then KickPose.body(input.boot) else nil
	local still = 1 - moving
	local breath = math.sin((input.breath or 0) * 1.7) * still
	-- A run with the gun held for running; nobody runs like that while aiming.
	local run = Ease.smooth((speed - Movement.WALK) / 4) * moving * Ease.smooth(input.low or 0) * armed
	local push, hurt = input.push or Vector3.zero, input.hurt or Vector3.zero
	local limp = (input.limp or 0) * moving -- below 0 it's the left leg
	local cycle = phase * 2 * math.pi
	local against = math.cos(cycle - BEHIND_LEGS) -- 1 the left foot and the right hand ahead
	local dips = math.max(0, -limp * math.cos(cycle - 0.6)) -- just after the bad foot lands

	-- Long guns go up with a turn of the chest.
	local low = if prone then 0 else Ease.smooth(input.low or 0)
	local loads = if gun and input.reload
		then GunPose.tipped(gun, input.reload.kind, input.reload.progress)
		else 0
	local turn = if gun then CarryPose.turned(gun.rig, math.max(1 - low, loads)) else CarryPose.TURN

	-- Chest and head, seen from the middle of the body.
	local bareWaist = if prone
		then CarryPose.waist(pitch, 0, true)
		else CFrame.Angles(0, 0, -lean) * CFrame.Angles(pitch * 0.35, 0, 0)
	local waist = bareWaist:Lerp(CarryPose.waist(pitch, lean, prone, turn), armed)
	local bareNeck = if prone then CarryPose.neck(pitch, 0, true) else CFrame.Angles(pitch * 0.65, 0, 0)
	local neck = bareNeck:Lerp(CarryPose.neck(pitch, lean, prone, turn), armed)

	local hips: CFrame
	if prone then
		local root = CFrame.new(0, -1, 0):Inverse() * CarryPose.hips(BodyPose.HEIGHT)
		local crawl = math.sin(phase * 2 * math.pi) * moving
		root *= CFrame.Angles(0, 0, math.rad(4) * crawl)
		joints.Root = root
		hips = CFrame.new(0, -1, 0) * root * CFrame.new(0, 0.2, 0)
		for name, side in SIDES do
			local pull = Ease.smooth(Ease.clamp01(0.5 - 0.5 * side * crawl)) * moving
			joints[`{name}Hip`] = CFrame.Angles(0, 0, math.rad(9 + 32 * pull) * side)
				* CFrame.Angles(0, side * -0.4 * pull, 0)
			joints[`{name}Knee`] = CFrame.Angles(0, 0, math.rad(-38 * pull) * side)
			joints[`{name}Ankle`] = CFrame.Angles(math.rad(-65), 0, 0)
		end
	else
		-- The hips turn to where the feet go; straight sideways they stay.
		local angle = math.atan2(velocity.X, -velocity.Z)
		local base = -SIDE_ON * math.max(armed, math.abs(math.sin(angle)) * moving)
		local yaw = base - HIP_TURN * math.sin(2 * (angle + base)) * moving
		-- Into the speed they gain, back from the speed they lose.
		local tilt = CFrame.Angles(
			-0.05 * moving - 0.2 * fast + math.clamp(push.Z * PUSH, -MOST_PUSH, MOST_PUSH),
			0,
			-math.clamp(push.X * PUSH, -MOST_PUSH, MOST_PUSH)
		)
		local feetTurn = 0
		for _, foot in input.planted or {} do
			feetTurn += foot.turn / 2
		end
		local behind = STAY * feetTurn * still
		-- Only going ahead: sideways and back the feet cross on other lines.
		local onward = moving * Ease.clamp01(math.cos(angle)) * (1 - 0.5 * fast)
		local turn = tilt
			* CFrame.Angles(
				0,
				yaw + behind - HIP_STEP * math.cos(cycle) * onward,
				-HIP_DROP * math.sin(cycle) * onward
			)
		local reach, down = reaching(speed)
		reach *= moving * (1 - BEHIND)
		-- Low enough for the leg that is furthest out, and up and down with the steps.
		local need = LEG - math.sqrt((LEG * 0.985) ^ 2 - reach ^ 2)
		local bob = (0.045 + 0.035 * fast) * math.cos((phase - down / 2) * 4 * math.pi) * -moving
		local drop = math.max((-Movement.CROUCH_EYE - SQUAT) * crouch, need + 0.05 * moving)
			- bob
			+ 0.012 * breath
			+ 0.015
			+ 0.05 * armed * still -- nobody stands behind a gun with stiff knees
			+ 0.08 * hurt.Magnitude
			+ 0.26 * dips -- drops onto the bad leg
		-- From one leg to the other now and then, and over the foot that carries.
		local rest = math.sin((input.breath or 0) * 0.43) + 0.5 * math.sin((input.breath or 0) * 0.29 + 1)
		local sway = -math.sin(cycle) * 0.07 * moving + 0.05 * rest * still * (1 - crouch)
		local middle = Vector3.new(Movement.ASIDE * (input.aside or 0) + sway, -1 - drop, 0)
		if climb then
			turn *= CFrame.Angles(-0.35 * climb.tip, 0, climb.roll)
			waist *= CFrame.Angles(-0.65 * climb.tip, 0, 0)
			neck *= CFrame.Angles(0.7 * climb.tip, 0, 0) -- the eyes stay on the way
		end
		if boot then
			turn *= CFrame.Angles(0.5 * boot.tip, 0, 0)
			waist *= CFrame.Angles(0.7 * boot.tip, 0, 0)
			neck *= CFrame.Angles(-boot.tip, 0, 0)
		end
		joints.Root = CFrame.new(middle - Vector3.new(0, -1, 0)) * turn
		hips = CFrame.new(middle) * turn * CFrame.new(0, 0.2, 0)
		local way = if speed > 0.05 then velocity.Unit else Vector3.new(0, 0, -1)
		local ahead = CFrame.Angles(0, yaw, 0)
		local backward = Ease.smooth(0.5 - 2.5 * way:Dot(ahead.LookVector))
		-- One foot ahead while standing behind a gun or crouching.
		local apart = (0.2 * armed + 0.12 * crouch) * still
		for name, side in SIDES do
			local planted = input.planted and input.planted[name]
			local feet = ahead * CFrame.Angles(0, if planted then planted.turn * still else 0, 0)
			local own = phase + (if side == 1 then 0.5 else 0)
			local bad = math.max(0, limp * side)
			local share = 1 - SHORT * bad
			local far, high, heel = BodyPose.foot(own, speed, share)
			if backward > 0 then
				-- The same steps the other way round.
				local a, h, up = BodyPose.foot(down - own, speed, share)
				far += (-a - far) * backward
				high += (h - high) * backward
				heel += (up - heel) * backward
			end
			far, high, heel = far * moving, high * moving, heel * moving
			high *= (1 - 0.4 * crouch) * (1 - DRAG * bad)
			heel *= 1 - DRAG * bad
			high += if planted then planted.up * still else 0
			heel += math.rad(24) * crouch * still * (if side == 1 then 1 else 0)
			local stand = feet * Vector3.new((0.5 + 0.06 * still + 0.32 * crouch) * side, 0, apart * side)
			local sole = Vector3.new(0, -BodyPose.HEIGHT, 0) + stand + way * far + Vector3.new(0, high, 0)
			-- Off the ground the legs hang, one a bit higher.
			local hang = Vector3.new(
				0.5 * side,
				middle.Y - LEG * (if side == 1 then 0.8 else 0.93) - SOLE,
				0.25 * side
			)
			sole = sole:Lerp(hang, air)
			heel += math.rad(20) * air
			if climb then
				sole = sole:Lerp(if side == 1 then climb.right else climb.left, climb.much)
				heel += ((if side == 1 then 0 else climb.heel) - heel) * climb.much
			end
			if boot and side == -1 then
				sole = sole:Lerp(boot.sole, boot.much)
				heel += (-boot.toes - heel) * boot.much
			end
			-- The heel comes up around the toes.
			local foot = feet * CFrame.Angles(-heel, 0, 0)
			local toe = feet * Vector3.new(0, 0, -TOE)
			local ankle = sole + toe + foot * Vector3.new(0, SOLE, TOE)
			local hip = hips * Vector3.new(0.5 * side, -0.2, 0)
			local thigh, shin = BodyPose.leg(hip, ankle, feet.RightVector)
			joints[`{name}Hip`] = hips.Rotation:Inverse() * thigh
			joints[`{name}Knee`] = thigh:Inverse() * shin
			joints[`{name}Ankle`] = shin:Inverse() * foot
		end
		-- Nobody goes down like a lift: the chest folds over the knees, the eyes stay up.
		local bend = input.bend or 0
		local folds = if bend > 0 then 0.42 * bend else -0.24 * bend
		waist = CFrame.Angles(
			-0.03 * moving - 0.1 * fast + 0.3 * hurt.Z - folds,
			0,
			-0.3 * hurt.X - (0.05 + 0.16 * dips) * limp
		) * waist
		-- The chest stays behind a gun that is aimed, or swings against the hips.
		local free = 1 - armed * (1 - 0.7 * Ease.smooth(input.low or 0))
		local swing = against * (math.rad(7) * moving * free + RUN_SWING * run)
		waist = hips.Rotation:Inverse() * CFrame.Angles(0, swing, 0) * waist
		-- The head keeps to the way they go while the shoulders swing.
		local nod = 0.2 * fast + 0.25 * hurt.Z + 0.75 * folds - (input.nod or 0)
		neck = CFrame.Angles(nod, -swing * 0.8 + (input.glance or 0), 0) * neck
	end
	if not prone then
		waist = CFrame.new(0, -SQUAT * crouch, 0) * waist
	end
	joints.Waist, joints.Neck = waist, neck
	local chest = hips * CFrame.new(0, 0.2, 0) * waist * CFrame.new(0, 0.8, 0)

	-- Arms at the side, swinging against the legs.
	local look = CFrame.new(0, 0.563, 0)
		* CFrame.Angles(0, math.rad(if prone then CarryPose.PRONE_TURN else turn) * armed, 0)
	local function loose(side: number): Vector3
		local swing = against * side * (0.35 + 0.55 * fast) * moving
		local bent = 0.08 + 0.55 * fast + 0.12 * moving
		local at = Vector3.new(1.54 * side, -1.06 + bent, -0.1 - bent)
		if prone then
			at = Vector3.new(0.75 * side, 0.75 + 0.25 * swing, -0.95)
		end
		return at + Vector3.new(-0.1 * side * fast, math.abs(swing) * 0.25, -swing)
	end
	local right: Vector3, left: Vector3 = loose(1), loose(-1)

	local held: GunPose.Output? = nil
	local frame: CFrame?, side: Vector3? = nil, nil
	if gun then
		local rig, body = gun.rig, BodyPose.BODY
		local at = CarryPose.gun(rig, body, pitch, "aimed", prone, turn)
		at = between(gun, at, CarryPose.gun(rig, body, pitch, "low", prone, turn, crouch), low)
		if run > 0 then
			at = between(gun, at, CarryPose.gun(rig, body, pitch, "run", prone, turn), run)
			-- Both arms pump with the shoulders.
			at = CFrame.new(
				math.sin(cycle) * 0.13 * run,
				math.cos(cycle * 2) * 0.07 * run,
				-math.abs(math.sin(cycle)) * 0.08 * run
			) * at * CFrame.Angles(math.sin(cycle) * 0.1 * run, 0, 0)
		end
		local reload = input.reload
		if reload then
			-- Thrown over to shake a case out, it would dip into the vest down there.
			local down = loads * (if reload.kind == "case" then SHAKEN else 1)
			at = between(gun, at, CarryPose.gun(rig, body, pitch, "reload", prone, turn), down)
		end
		-- It moves a little with every step, and back with every shot.
		local step, kick = phase * 2 * math.pi, input.kick or 0
		at = CFrame.new(math.sin(step) * 0.05 * moving, math.cos(step * 2) * 0.03 * moving + 0.01 * breath, 0)
			* at
			* CFrame.new(0, 0, 0.13 * kick)
			* CFrame.Angles(0.05 * kick, 0, 0)
		if reload or input.cycle then
			local moves = GunPose.solve(gun, {
				aim = 0,
				sprint = 0,
				wall = 0,
				reload = reload,
				cycle = input.cycle,
				at = at,
				pouch = look * CFrame.new(ActPose.VEST) * CFrame.Angles(math.rad(-20), 0, 0),
			})
			held, at = moves, moves.gun
		end
		-- Where the hands are on it changes with how it's held.
		local function on(place: (how: string) -> Vector3): Vector3
			local point = place("aimed"):Lerp(place("low"), low)
			return at * (if run > 0 then point:Lerp(place("run"), run) else point)
		end
		local trigger = on(function(how)
			return CarryPose.trigger(rig, how)
		end)
		local support = on(function(how)
			return CarryPose.support(rig, body, at, how)
		end)
		if held then
			-- There the ends of the arms are meant, here the middles of the hands.
			local function inside(shoulder: Vector3, point: Vector3): Vector3
				return point - (point - shoulder).Unit * HAND
			end
			if gun.action == "pump" then
				support += -at.LookVector * GunParts.travel(gun) * held.charge
			end
			support = support:Lerp(inside(body.leftShoulder, held.support), held.leftOff)
			trigger = trigger:Lerp(inside(body.rightShoulder, held.trigger), held.rightOff)
		end
		-- Flat against its side, just ahead of the magazine.
		side = at
			* (RAP + Vector3.new(0, 0, rig.pivots.Magazine.Z) + RAISED * (input.act and input.act.raps or 0))
		if away > 0 then
			at = between(gun, at, stored(gun, input.drawn), Ease.smooth(away))
		end
		frame = at
		right, left = right:Lerp(trigger, armed), left:Lerp(support, armed)
	end

	if input.shift then
		right, left = right + input.shift.right, left + input.shift.left
	end
	local act, doing = input.act, Ease.smooth(input.doing or 0)
	if act then
		local toRight, toLeft = act.right, act.left
		if toRight then
			right = right:Lerp(look * toRight, doing)
		end
		if act.raps and side then
			left = left:Lerp(side, doing * armed)
		elseif toLeft then
			left = left:Lerp(look * toLeft, doing)
		end
	end
	if climb then
		local inside = chest:Inverse()
		right = right:Lerp(inside * climb.rightHand, climb.rightHolds)
		left = left:Lerp(inside * climb.leftHand, climb.leftHolds)
	end
	right = ActPose.within(BodyPose.BODY.rightShoulder, BodyPose.BODY.arm, right)
	left = ActPose.within(BodyPose.BODY.leftShoulder, BodyPose.BODY.arm, left)
	local elbows = act and act.elbows or { left = 0, right = 0 }
	for name, side in SIDES do
		local upper, lower = BodyPose.arm(
			side == 1,
			if side == 1 then right else left,
			(if side == 1 then elbows.right else elbows.left) * doing
		)
		joints[`{name}Shoulder`], joints[`{name}Elbow`] = upper, upper:Inverse() * lower
		joints[`{name}Wrist`] = CFrame.new()
	end
	return {
		joints = joints,
		chest = chest,
		gun = frame,
		held = held,
		left = left,
		right = right,
		look = look,
	}
end

-- On the way to the ground legs go by here, or a folded one could turn either way.
local KNEELING: { [string]: CFrame } = {
	LeftHip = CFrame.Angles(math.rad(55), 0, 0),
	RightHip = CFrame.Angles(math.rad(55), 0, 0),
	LeftKnee = CFrame.Angles(math.rad(-95), 0, 0),
	RightKnee = CFrame.Angles(math.rad(-95), 0, 0),
}

function BodyPose.solve(input: Input): Output
	local prone = Ease.smooth(input.prone or 0)
	if prone <= 0 then
		return solve(input, false)
	end
	local lying = solve(input, true)
	if prone >= 1 then
		return lying
	end
	-- Going down or getting up: every joint on its way at once.
	local up = solve(input, false)
	for name, turn in up.joints do
		local down, knees = lying.joints[name], KNEELING[name]
		lying.joints[name] = if knees
			then turn:Lerp(knees, prone):Lerp(knees:Lerp(down, prone), prone)
			else turn:Lerp(down, prone)
	end
	lying.chest = up.chest:Lerp(lying.chest, prone)
	lying.look = up.look:Lerp(lying.look, prone)
	lying.left, lying.right = up.left:Lerp(lying.left, prone), up.right:Lerp(lying.right, prone)
	if up.gun and lying.gun then
		lying.gun = up.gun:Lerp(lying.gun, prone)
	end
	return lying
end

-- Where every part is, seen from the middle of the body.
function BodyPose.parts(pose: Output): { [string]: CFrame }
	local parts: { [string]: CFrame } = { HumanoidRootPart = CFrame.new() }
	for _, name in BodyPose.ORDER do
		local joint = BodyPose.JOINTS[name]
		parts[joint[2]] = parts[joint[1]] * CFrame.new(joint[3]) * pose.joints[name] * CFrame.new(-joint[4])
	end
	return parts
end

return BodyPose
