--!strict
-- How someone looks from outside with a gun: side on, stock at the shoulder,
-- both hands on it. Measured from the body's own joints and the gun's own
-- points, so it works for any gun. Everything is in upper torso space.
local GunTypes = require("../Guns/Types")

export type Body = {
	leftShoulder: Vector3,
	rightShoulder: Vector3,
	arm: number, -- shoulder joint to the middle of the hand
}

local CarryPose = {}

CarryPose.TURN = 42 -- degrees the chest is turned away from where the gun points
local LOW = CFrame.Angles(math.rad(-34), math.rad(22), 0) -- carried, not aimed
local RELOAD = CFrame.Angles(math.rad(16), math.rad(-8), math.rad(-22))
local BUTT = Vector3.new(-0.2, 0.32, -0.12) -- end of the stock, from the right shoulder joint

-- The arm's end is a big block, so it goes under the gun, which lies on top.
local UNDER = Vector3.new(0, -0.38, 0)
local BEHIND = Vector3.new(0.12, -0.22, 0.16)

-- Chest and head for looking up or down by `pitch` radians.
function CarryPose.waist(pitch: number): CFrame
	return CFrame.Angles(pitch / 2, 0, 0) * CFrame.Angles(0, -math.rad(CarryPose.TURN), 0)
end

function CarryPose.neck(pitch: number): CFrame
	return CFrame.Angles(0, math.rad(CarryPose.TURN), 0) * CFrame.Angles(pitch / 2, 0, 0)
end

function CarryPose.gun(rig: GunTypes.Rig, body: Body, pitch: number, how: "aimed" | "low" | "reload"): CFrame
	local turn = CFrame.Angles(0, math.rad(CarryPose.TURN), 0) * CFrame.Angles(pitch / 2, 0, 0)
	if how == "low" then
		turn *= LOW
	elseif how == "reload" then
		turn *= RELOAD
	end
	return CFrame.new(body.rightShoulder + BUTT) * turn * CFrame.new(0, 0, -rig.max.Z)
end

function CarryPose.trigger(rig: GunTypes.Rig): Vector3
	return rig.points.PistolGrip + BEHIND
end

-- Where the left hand goes, in the gun's own space: as far forward on the
-- handguard as the arm reaches, or on the magazine while reloading.
function CarryPose.support(rig: GunTypes.Rig, body: Body, gun: CFrame, how: string): Vector3
	if how == "reload" then
		return rig.pivots.Magazine + Vector3.new(0, -0.45, 0)
	end
	local front, back = rig.points.Handguard + UNDER, rig.points.MagWell + UNDER
	for step = 0, 10 do
		local point = front:Lerp(back, step / 10)
		if (gun * point - body.leftShoulder).Magnitude <= body.arm * 0.98 then
			return point
		end
	end
	return back
end

-- Leg angles in radians that lower the hips by `drop` with the feet flat.
function CarryPose.crouch(thigh: number, shin: number, drop: number): (number, number, number)
	-- The foot stays under the hip: a triangle with sides thigh, shin and what's left.
	local left = math.clamp(thigh + shin - drop, math.abs(thigh - shin) + 0.05, thigh + shin)
	local hip = math.acos(math.clamp((thigh * thigh + left * left - shin * shin) / (2 * thigh * left), -1, 1))
	local ankle =
		math.acos(math.clamp((shin * shin + left * left - thigh * thigh) / (2 * shin * left), -1, 1))
	return hip, -(hip + ankle), ankle
end

return CarryPose
