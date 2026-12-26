--!strict
-- How your soldier stands in the menus: at ease with the chest to you, the gun
-- across it with the muzzle down, breathing. Nothing hides the face, the vest or
-- the gun. The feet are at 0, 0, 0 and they look at the camera, south.
local ActPose = require("../View/ActPose")
local BodyPose = require("../View/BodyPose")
local CarryPose = require("../View/CarryPose")
local GunTypes = require("../Guns/Types")

export type Pose = {
	parts: { [string]: CFrame }, -- the middle of every part of the body
	gun: CFrame?,
}

local Stand = {}

local TURN = math.rad(180 + 13) -- a little to their right, so the gun is seen from its side
local ACROSS = CFrame.Angles(0, math.rad(86), 0) * CFrame.Angles(math.rad(-34), 0, 0)
local GRIP = Vector3.new(0.5, -0.55, -1.5) -- in front of the vest, seen from the upper torso
local PISTOL = CFrame.Angles(0, math.rad(48), 0) * CFrame.Angles(math.rad(-48), 0, 0)
local PISTOL_GRIP = Vector3.new(0.3, -0.85, -1.25)
local BESIDE = Vector3.new(0.52, 0, 0) -- the hands are on the side of the gun that is to the vest

function Stand.pose(gun: GunTypes.Gun?, seconds: number): Pose
	local hold: CFrame? = nil
	local act: ActPose.Pose? = nil
	if gun then
		local rig, body = gun.rig, BodyPose.BODY
		local pistol = gun.hold == "pistol"
		local at = CFrame.new(if pistol then PISTOL_GRIP else GRIP)
			* (if pistol then PISTOL else ACROSS)
			* CFrame.new(-rig.points.PistolGrip)
		at += Vector3.new(0, 0.012 * math.sin(seconds * 1.7), 0)
		-- The hands of an act are seen from between the shoulders.
		local between = Vector3.new(0, body.rightShoulder.Y, 0)
		local hands: ActPose.Pose = {
			bag = false,
			right = at * (CarryPose.trigger(rig) + BESIDE) - between,
			left = at * (CarryPose.support(rig, body, at, "low") + BESIDE) - between,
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
