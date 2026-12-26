--!strict
-- How your soldier stands in the menus: relaxed, the gun carried low in both
-- hands, breathing. The feet are at 0, 0, 0 and they look at the camera, south.
local BodyPose = require("../View/BodyPose")
local GunTypes = require("../Guns/Types")

export type Pose = {
	parts: { [string]: CFrame }, -- the middle of every part of the body
	gun: CFrame?,
}

local Stand = {}

local TURN = math.rad(180 - 14) -- a little to the side, or the gun points at you

function Stand.pose(gun: GunTypes.Gun?, seconds: number): Pose
	local pose = BodyPose.solve({ gun = gun, low = 1, breath = seconds })
	local at = CFrame.new(0, BodyPose.HEIGHT, 0) * CFrame.Angles(0, TURN, 0)
	local parts = {}
	for name, part in BodyPose.parts(pose) do
		parts[name] = at * part
	end
	return { parts = parts, gun = if pose.gun then at * pose.chest * pose.gun else nil }
end

return Stand
