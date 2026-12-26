--!strict
-- How your soldier stands in the menus: at ease with the chest to you, breathing.
-- Both hands hold the gun across the chest, muzzle down, and stay below it, so
-- nothing hides the face or the gun. The feet are at 0, 0, 0 and they look at
-- the camera, south.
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

local TURN = math.rad(180 + 13) -- a little to their right, so the gun is seen from its side
-- Where the grip is, seen from the upper torso, and which way the gun points. A long
-- gun lies across the chest in both hands, a pistol hangs in one.
local LONG = CFrame.new(0.5, -0.05, -1.1)
	* CFrame.Angles(0, math.rad(70), 0)
	* CFrame.Angles(math.rad(-22), 0, 0)
local PISTOL = CFrame.new(1.1, -1.24, -0.95)
	* CFrame.Angles(0, math.rad(50), 0)
	* CFrame.Angles(math.rad(-58), 0, 0)
local HAND = Vector3.new(1.08, -0.99, -0.5) -- low at the side; its end closes round the grip
-- The hands are as wide as the arms, so they close round a long gun from below: the
-- grip is inside the right one and the handguard lies in the left one. From the grip
-- and from under the handguard, in the gun's own space.
local GRIP = Vector3.new(0.08, -0.42, 0.2)
local UNDER = Vector3.new(-0.21, -0.3, 0)
local FORWARD = 0.4 -- how far ahead the left hand wants to be, as a share of the handguard

-- The left hand is as far ahead as it likes to be, or as the arm reaches.
local function support(rig: GunTypes.Rig, hold: CFrame): Vector3
	local line = rig.grips.under
	local front, back = line[1].Z, line[#line].Z
	local at = Vector3.zero
	for share = 1 - FORWARD, 0.99, 0.05 do
		at = hold * (Grip.under(rig, front + (back - front) * share) * Stand.GUN + UNDER)
		if (at - BodyPose.BODY.leftShoulder).Magnitude <= BodyPose.BODY.arm * 0.98 then
			break
		end
	end
	return at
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
		}
		hold, act = at, hands
	end
	local pose = BodyPose.solve({ act = act, doing = 1, breath = seconds })
	local at = CFrame.new(0, BodyPose.HEIGHT, 0) * CFrame.Angles(0, TURN, 0)
	local parts = {}
	for name, part in BodyPose.parts(pose) do
		parts[name] = at * part
	end
	return { parts = parts, gun = if hold then at * pose.chest * hold else nil }
end

return Stand
