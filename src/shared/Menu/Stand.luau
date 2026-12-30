--!strict
-- How your soldier stands in the menus: at ease with the chest to you, breathing.
-- A long gun lies high across the chest in both hands, the stock at the right shoulder
-- and the muzzle down to the left, close to the body. The right elbow is out, so that
-- arm crosses the body and doesn't point at you; the left one hangs below the gun. The feet are at 0, 0, 0 and they look at the camera, south.
local ActPose = require("../View/ActPose")
local BodyPose = require("../View/BodyPose")
local Grip = require("../View/Grip")
local GunTypes = require("../Guns/Types")

export type Pose = {
	parts: { [string]: CFrame }, -- the middle of every part of the body
	gun: CFrame?,
}

local Stand = {}

-- How much bigger than true to scale the gun is. The arms are a stud wide, about
-- three times a real one, and a gun in its real size looks like a toy in them.
Stand.GUN = 1.2

Stand.place = CFrame.identity -- where the feet are; in a raid that is far from the map

local SIDES: { [string]: number } = { Left = -1, Right = 1 }
local TURN = math.rad(180 + 13) -- a little to their right, so the gun is seen from its side
local APART = math.rad(7) -- how far each leg goes out to its side
-- A long gun: where its grip is, seen from the upper torso, and which way it points.
local LONG = CFrame.new(0.68, 0.02, -1.15)
	* CFrame.Angles(0, math.rad(90), 0)
	* CFrame.Angles(math.rad(-30), 0, 0)
local ELBOWS = { left = math.rad(-5), right = math.rad(35) }
-- The middle of the hands, from the grip and from under the handguard, in the gun's own
-- space. They are as wide as the arms, so the grip goes into the right one and the
-- handguard lies on the left one.
local GRIP = Vector3.new(-0.12, -0.4, -0.1)
local UNDER = Vector3.new(-0.1, -0.42, 0)
local BEHIND = 0.25 -- how far the left hand goes behind the gun, at most
-- A pistol: the grip again, and which way it points.
local PISTOL = CFrame.new(1.1, -1.24, -0.95)
	* CFrame.Angles(0, math.rad(50), 0)
	* CFrame.Angles(math.rad(-58), 0, 0)
local HAND = Vector3.new(1.08, -0.99, -0.5) -- low at the side; its end closes round the grip

-- The left hand is under the handguard where that is closest to the shoulder, and as far
-- behind the gun as it takes to reach.
local function support(rig: GunTypes.Rig, hold: CFrame): Vector3
	local line = rig.grips.under
	local front, back = line[1].Z, line[#line].Z
	local shoulder = BodyPose.BODY.leftShoulder
	local at, far = Vector3.zero, math.huge
	for share = 0.2, 0.8, 0.1 do
		local under = hold * (Grip.under(rig, front + (back - front) * share) * Stand.GUN + UNDER)
		local away = (under - shoulder).Magnitude
		if away < far then
			at, far = under, away
		end
	end
	for _ = 1, BEHIND / 0.05 do
		if (at - shoulder).Magnitude <= BodyPose.BODY.arm then
			break
		end
		at -= hold.RightVector * 0.05
	end
	return at
end

-- Both legs straight, so no gap opens above the knees. They lean along when the body
-- shifts its weight, and only the chest breathes.
local function straighten(pose: BodyPose.Output, seconds: number)
	local root = pose.joints.Root
	local up = (BodyPose.LEG * math.cos(APART) + BodyPose.SOLE + 1 - BodyPose.HEIGHT) - root.Y
	local breath = 0.012 * math.sin(seconds * 1.7)
	pose.joints.Root = CFrame.new(0, up, 0) * root
	pose.joints.Waist = CFrame.new(0, breath, 0) * pose.joints.Waist
	pose.chest = CFrame.new(0, up + breath, 0) * pose.chest
	local along = math.asin(root.X / BodyPose.LEG)
	for name, side in SIDES do
		local out = CFrame.Angles(0, 0, APART * side - along)
		pose.joints[`{name}Hip`] = out
		pose.joints[`{name}Knee`] = CFrame.identity
		pose.joints[`{name}Ankle`] = out:Inverse() -- the soles stay flat
	end
end

function Stand.pose(gun: GunTypes.Gun?, seconds: number): Pose
	local hold: CFrame? = nil
	local act: ActPose.Pose? = nil
	if gun then
		local pistol = gun.hold == "pistol"
		local grip = gun.rig.points.PistolGrip * Stand.GUN
		local breath = Vector3.new(0, 0.012 * math.sin(seconds * 1.7), 0)
		local at = (if pistol then PISTOL else LONG) * CFrame.new(-grip) + breath
		-- The hands of an act are seen from between the shoulders.
		local between = Vector3.new(0, BodyPose.BODY.rightShoulder.Y, 0)
		local hands: ActPose.Pose = {
			bag = false,
			right = (if pistol then HAND + breath else at * (grip + GRIP)) - between,
			left = if pistol then nil else support(gun.rig, at) - between,
			elbows = if pistol then nil else ELBOWS,
		}
		hold, act = at, hands
	end
	local pose = BodyPose.solve({ act = act, doing = 1, breath = seconds })
	straighten(pose, seconds)
	local at = Stand.place * CFrame.new(0, BodyPose.HEIGHT, 0) * CFrame.Angles(0, TURN, 0)
	local parts = {}
	for name, part in BodyPose.parts(pose) do
		parts[name] = at * part
	end
	return { parts = parts, gun = if hold then at * pose.chest * hold else nil }
end

local STEP = 0.55 -- how much closer to the table than the soldier they stand

-- A trader behind their table (Menu/Set), arms down. Now and then they look at
-- what lies there. The camera is on their right.
function Stand.trade(seconds: number): Pose
	local down = math.max(0, math.sin(seconds * 0.37)) ^ 6
	local pose = BodyPose.solve({
		breath = seconds,
		glance = 0.14 * math.sin(seconds * 0.23) - 0.12,
	})
	local at = Stand.place * CFrame.new(0, BodyPose.HEIGHT, STEP) * CFrame.Angles(0, math.pi - 0.16, 0)
	local parts = {}
	for name, part in BodyPose.parts(pose) do
		parts[name] = at * part
	end
	local neck = CFrame.new(0, -0.6, 0)
	parts.Head = parts.Head * neck * CFrame.Angles(-0.3 * down, 0, 0) * neck:Inverse()
	return { parts = parts, gun = nil }
end

return Stand
