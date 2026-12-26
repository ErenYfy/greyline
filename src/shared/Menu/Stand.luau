--!strict
-- How your soldier stands in the menus: at ease with the chest to you, breathing.
-- A long gun is held upright beside the head in the right hand, a pistol hangs in it,
-- so nothing hides the face, the gear or the gun. The feet are at 0, 0, 0 and they
-- look at the camera, south.
local ActPose = require("../View/ActPose")
local BodyPose = require("../View/BodyPose")
local GunTypes = require("../Guns/Types")

export type Pose = {
	parts: { [string]: CFrame }, -- the middle of every part of the body
	gun: CFrame?,
}

local Stand = {}

-- How much bigger than true to scale the gun is. The arms are a stud wide, about
-- three times a real one, and a gun in its real size looks like a toy in them.
Stand.GUN = 1.2

local TURN = math.rad(180 + 20) -- a little to their right, so the gun is seen from its side
-- A long gun: where its grip is, seen from the upper torso, the lean of the muzzle to
-- the outside and to the front, and the turn that shows its side to the camera.
local UP = Vector3.new(1.7, 0.45, -0.75)
local OUTWARDS, AHEAD = math.rad(22), math.rad(8)
local SIDE = CFrame.Angles(0, math.rad(-82), 0) * CFrame.Angles(math.rad(90), 0, 0)
-- The hand is as wide as the arm, so the grip is inside it, in the gun's own space.
local GRIP = Vector3.new(-0.05, -0.15, 0.05)
-- The muzzle has to stay on the screen, this high above the middle of the upper
-- torso. A longer gun is held lower by up to LOWER, then leans further out.
local TOP, LOWER = 2.75, 0.9
-- A pistol: the grip again, and which way it points.
local PISTOL = CFrame.new(1.1, -1.24, -0.95)
	* CFrame.Angles(0, math.rad(50), 0)
	* CFrame.Angles(math.rad(-58), 0, 0)
local HAND = Vector3.new(1.08, -0.99, -0.5) -- low at the side; its end closes round the grip

-- Where a long gun is, seen from the upper torso.
local function upright(rig: GunTypes.Rig): CFrame
	local grip = rig.points.PistolGrip
	local length = (grip.Z - rig.min.Z) * Stand.GUN * math.cos(AHEAD)
	local lower = math.clamp(UP.Y + length * math.cos(OUTWARDS) - TOP, 0, LOWER)
	local at = UP - Vector3.new(0, lower, 0)
	local lean = math.max(OUTWARDS, math.acos(math.min(1, (TOP - at.Y) / length)))
	return CFrame.new(at) * CFrame.Angles(-AHEAD, 0, -lean) * SIDE
end

function Stand.pose(gun: GunTypes.Gun?, seconds: number): Pose
	local hold: CFrame? = nil
	local act: ActPose.Pose? = nil
	if gun then
		local pistol = gun.hold == "pistol"
		local grip = gun.rig.points.PistolGrip * Stand.GUN
		local breath = Vector3.new(0, 0.012 * math.sin(seconds * 1.7), 0)
		local at = (if pistol then PISTOL else upright(gun.rig)) * CFrame.new(-grip) + breath
		-- The hand of an act is seen from between the shoulders.
		local between = Vector3.new(0, BodyPose.BODY.rightShoulder.Y, 0)
		local hands: ActPose.Pose = {
			bag = false,
			right = (if pistol then HAND + breath else at * (grip + GRIP)) - between,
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
