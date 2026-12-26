--!strict
-- How your soldier stands in the menus: at ease with the chest to you, breathing.
-- One hand holds the gun, which hangs across with the muzzle down, so nothing
-- hides the face, the vest or the gun. The feet are at 0, 0, 0 and they look at
-- the camera, south.
local ActPose = require("../View/ActPose")
local BodyPose = require("../View/BodyPose")
local GunTypes = require("../Guns/Types")

export type Pose = {
	parts: { [string]: CFrame }, -- the middle of every part of the body
	gun: CFrame?,
}

local Stand = {}

Stand.place = CFrame.identity -- where the feet are; in a raid that is far from the map

local TURN = math.rad(180 + 13) -- a little to their right, so the gun is seen from its side
-- Where the grip is, seen from the upper torso, and which way the gun points.
local LONG = CFrame.new(1.3, -0.98, -1.22)
	* CFrame.Angles(0, math.rad(88), 0)
	* CFrame.Angles(math.rad(-46), 0, 0)
local PISTOL = CFrame.new(1.1, -1.24, -0.95)
	* CFrame.Angles(0, math.rad(50), 0)
	* CFrame.Angles(math.rad(-58), 0, 0)
local HAND = Vector3.new(1.08, -0.99, -0.5) -- low at the side; its end closes round the grip

function Stand.pose(gun: GunTypes.Gun?, seconds: number): Pose
	local hold: CFrame? = nil
	local act: ActPose.Pose? = nil
	if gun then
		local at = (if gun.hold == "pistol" then PISTOL else LONG) * CFrame.new(-gun.rig.points.PistolGrip)
		local breath = Vector3.new(0, 0.012 * math.sin(seconds * 1.7), 0)
		at += breath
		-- The hands of an act are seen from between the shoulders.
		local between = Vector3.new(0, BodyPose.BODY.rightShoulder.Y, 0)
		local hands: ActPose.Pose = {
			bag = false,
			right = HAND + breath - between,
		}
		hold, act = at, hands
	end
	local pose = BodyPose.solve({ act = act, doing = 1, breath = seconds })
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
