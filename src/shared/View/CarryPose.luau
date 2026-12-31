--!strict
-- How someone looks from outside with a gun: side on, stock at the shoulder,
-- both hands on it. Measured from the body's own joints and the gun's own
-- points, so it works for any gun. Everything is in upper torso space.
local Grip = require("./Grip")
local GunTypes = require("../Guns/Types")

export type Body = {
	leftShoulder: Vector3,
	rightShoulder: Vector3,
	arm: number, -- shoulder joint to the middle of the hand
}

local CarryPose = {}

CarryPose.PRONE_TURN = 26 -- the same lying down
local BACK = math.rad(18) -- how far up the chest is propped lying down
CarryPose.TURN = 20 -- degrees the chest is turned away from where the gun points
-- Carried, not aimed: in front of the belly in both hands, the muzzle to the left
-- and a bit down. The arms' ends are as wide as the arms, so the gun lies on the
-- outer edge of both, or they would hide it. The elbows stay low.
local LOW_WAY, LOW_UP = Vector3.new(-1, -0.27, -0.32).Unit, Vector3.new(-0.2, 1, -0.14)
local LOW = CFrame.fromMatrix(
	Vector3.zero,
	LOW_WAY:Cross(LOW_UP).Unit,
	LOW_WAY:Cross(LOW_UP):Cross(LOW_WAY).Unit,
	-LOW_WAY
)
local LOW_GRIP = Vector3.new(-0.48, -1.02, -1.12) -- the pistol grip, from the right shoulder joint
local LOW_HAND, LOW_UNDER = Vector3.new(-0.24, -0.3, 0.12), Vector3.new(-0.15, -0.35, 0)
local SHORT_LOW = CFrame.Angles(math.rad(-38), 0, 0) -- a pistol, muzzle to the ground
-- Running: across the chest, the muzzle up to the left. The arms carry the weight.
local RUN = CFrame.Angles(0, math.rad(50), 0)
	* CFrame.Angles(math.rad(24), 0, 0)
	* CFrame.Angles(0, 0, math.rad(-14))
local RUN_BUTT = Vector3.new(0.2, -1, -0.1)
local RELOAD = CFrame.Angles(math.rad(16), math.rad(-8), math.rad(-22))
local RELOAD_BUTT = Vector3.new(-0.1, -0.28, 0.1) -- further down, where the left hand can load it
local PRONE_BUTT = Vector3.new(-0.5, -0.15, 0.05)
local BUTT = Vector3.new(-0.36, 0.48, -0.46) -- end of the stock, from the right shoulder joint

-- The arm's end is a big block, so it goes under the gun, which lies on top.
local UNDER = Vector3.new(0, -0.45, 0)
local PALM = Vector3.new(0, -0.18, 0) -- a hand on something small
local MAGAZINE_HAND = Vector3.new(0, -0.04, 0) -- from the foot of the magazine
local BEHIND = Vector3.new(0.12, -0.22, 0.16)
-- A pistol would vanish in fists as wide as the arms: it stands on both of them,
-- the grip between, the slide above.
local FIST, OTHER_FIST = Vector3.new(0.28, -0.46, -0.12), Vector3.new(-0.2, -0.44, -0.3)

-- How much of a look up or down each part takes. A back bends only so far, so for
-- a target straight above the arms and the neck do the rest, up to a limit.
local BEND, NOD, MOST = math.rad(20), math.rad(38), math.rad(62)
local function bent(pitch: number): number
	return math.clamp(pitch / 2, -BEND, BEND)
end
local function raised(pitch: number): number
	return math.clamp(pitch, -MOST, MOST) - bent(pitch)
end

-- Where someone lying down looks, seen from their chest. The arms and the neck
-- can only go so far up and down.
local function lying(pitch: number): CFrame
	local chest = (CarryPose.hips(0) * CarryPose.waist(0, 0, true)).Rotation
	return chest:Inverse() * CFrame.Angles(math.clamp(pitch, math.rad(-12), math.rad(30)), 0, 0)
end

-- Chest and head for looking up or down by `pitch` radians, and leaning to the
-- right by `lean` radians.
function CarryPose.waist(pitch: number, lean: number?, prone: boolean?): CFrame
	if prone then
		return CFrame.Angles(BACK, 0, 0)
	end
	return CFrame.Angles(0, 0, -(lean or 0))
		* CFrame.Angles(bent(pitch), 0, 0)
		* CFrame.Angles(0, -math.rad(CarryPose.TURN), 0)
end

-- No stock: held out in front with both hands.
local function short(rig: GunTypes.Rig): boolean
	return rig.max.Z - rig.points.PistolGrip.Z < 0.4
end

function CarryPose.neck(pitch: number, lean: number?, prone: boolean?): CFrame
	if prone then
		return lying(pitch)
	end
	return CFrame.Angles(0, math.rad(CarryPose.TURN), 0)
		* CFrame.Angles(math.clamp(pitch - bent(pitch), -NOD, NOD), 0, 0)
		* CFrame.Angles(0, 0, (lean or 0) * 0.6)
end

-- The hips of someone lying down, seen from the middle of a standing body that
-- is `height` above the ground. The head ends up about where it was.
function CarryPose.hips(height: number): CFrame
	local turn = CFrame.Angles(0, -math.rad(CarryPose.PRONE_TURN), 0)
	return CFrame.new(0, 0.55 - height, 0) * turn * CFrame.new(0, 0, 2) * CFrame.Angles(-math.pi / 2, 0, 0)
end

-- Where the left hand is while loading: at the magazine, or where the rounds go in.
local function loading(rig: GunTypes.Rig): Vector3
	local magazine = rig.grips.magazine
	if magazine then
		return Vector3.new(0, magazine.Y, magazine.Z) + MAGAZINE_HAND
	end
	return (rig.pivots.LoadingPort or rig.pivots.Cylinder or rig.pivots.Magazine) + PALM
end

-- Along the underside: 0 is the front of the handguard, 1 the magazine well.
local function below(rig: GunTypes.Rig, share: number, how: string): Vector3
	local line = rig.grips.under
	local front, back = line[1].Z, line[#line].Z
	return Grip.under(rig, front + (back - front) * share) + (if how == "low" then LOW_UNDER else UNDER)
end

-- A big gun comes closer, or the left hand wouldn't reach it.
local function near(rig: GunTypes.Rig, body: Body, gun: CFrame, how: string): CFrame
	local places = if how == "reload" then { loading(rig) } else { below(rig, 0, how), below(rig, 1, how) }
	local at, least = places[1], math.huge
	for _, place in places do
		local away = (gun * place - body.leftShoulder).Magnitude
		if away < least then
			at, least = place, away
		end
	end
	-- And not so close to the left hand that the right one has to let go.
	for _ = 1, 6 do
		local away = gun * at - body.leftShoulder
		local left = away.Unit * math.max(0, away.Magnitude - body.arm * 0.97)
		gun -= left
		away = gun * (rig.points.PistolGrip + (if short(rig) then FIST else BEHIND)) - body.rightShoulder
		local right = away.Unit * math.max(0, away.Magnitude - body.arm * 0.97)
		gun -= right
		if right.Magnitude < 1e-3 then
			break
		end
	end
	return gun
end

function CarryPose.gun(
	rig: GunTypes.Rig,
	body: Body,
	pitch: number,
	how: "aimed" | "low" | "run" | "reload",
	prone: boolean?
): CFrame
	if prone then
		-- Low doesn't exist down here: the gun rests in front.
		local up = lying(pitch)
		if short(rig) then
			-- Out in front on both forearms, not under the chin. Looking up lifts it less
			-- than the arms would, or it would stand above what hides them.
			local high = 0.1 - 0.8 * math.max(0, math.sin(pitch))
			local grip = body.rightShoulder + up * Vector3.new(-0.95, high, -body.arm * 0.8)
			return near(rig, body, CFrame.new(grip) * up * CFrame.new(-rig.points.PistolGrip), how)
		end
		if how == "reload" then
			up *= CFrame.Angles(0, 0, math.rad(-25))
		end
		return near(
			rig,
			body,
			CFrame.new(body.rightShoulder + PRONE_BUTT) * up * CFrame.new(0, 0, -rig.max.Z),
			how
		)
	end
	-- A gun that isn't aimed hardly follows the eyes.
	local up = raised(pitch) * (if how == "low" or how == "run" then 0.4 else 1)
	local turn = CFrame.Angles(0, math.rad(CarryPose.TURN), 0) * CFrame.Angles(up, 0, 0)
	if how == "low" and not short(rig) then
		turn *= LOW
	elseif how == "run" then
		turn *= RUN
	elseif how == "reload" then
		turn *= RELOAD
	end
	if short(rig) then
		local out = turn * Vector3.new(-0.95, if how == "reload" then -0.05 else 0.42, -body.arm * 0.8)
		if how == "run" then
			-- Up beside the chest, or it would point at the others.
			turn *= RUN:Inverse() * CFrame.Angles(math.rad(48), 0, 0)
			out = Vector3.new(-0.75, -0.5, -body.arm * 0.55)
		elseif how == "low" then
			-- Down in front of the belly, both arms nearly straight. Held across like a long
			-- gun it would vanish behind the hands.
			out = turn * Vector3.new(-0.85, -body.arm * 0.45, -body.arm * 0.65)
			turn *= SHORT_LOW
		end
		local gun = CFrame.new(body.rightShoulder + out) * turn * CFrame.new(-rig.points.PistolGrip)
		return if how == "reload" then near(rig, body, gun, how) else gun
	end
	if how == "low" then
		local grip = CFrame.new(body.rightShoulder + LOW_GRIP) * turn
		return near(rig, body, grip * CFrame.new(-rig.points.PistolGrip), how)
	end
	local off = if how == "run" then RUN_BUTT elseif how == "reload" then RELOAD_BUTT else Vector3.zero
	local butt = body.rightShoulder + BUTT + off
	return near(rig, body, CFrame.new(butt) * turn * CFrame.new(0, 0, -rig.max.Z), how)
end

function CarryPose.trigger(rig: GunTypes.Rig, how: string): Vector3
	if short(rig) then
		return rig.points.PistolGrip + FIST
	end
	return rig.points.PistolGrip + (if how == "low" then LOW_HAND else BEHIND)
end

-- Where the left hand goes, in the gun's own space: on the handguard, as far
-- forward as the arm reaches unless it aims, or where it loads the gun.
function CarryPose.support(rig: GunTypes.Rig, body: Body, gun: CFrame, how: string): Vector3
	if how == "reload" then
		return loading(rig)
	end
	if short(rig) then
		return rig.points.PistolGrip + OTHER_FIST
	end
	-- Aimed, the hand stays halfway back: seen from the front its block would hide
	-- the whole gun.
	local function reaches(share: number): boolean
		return (gun * below(rig, share, how) - body.leftShoulder).Magnitude <= body.arm * 0.98
	end
	local far = if how == "aimed" then 0.6 else 0
	local close = far
	while close < 1 and not reaches(close) do
		far = close
		close = math.min(close + 0.1, 1)
	end
	-- Closer to where the reach really ends, or the hand would hop along a moving gun.
	for _ = 1, if close > far then 4 else 0 do
		local middle = (far + close) / 2
		if reaches(middle) then
			close = middle
		else
			far = middle
		end
	end
	return below(rig, close, how)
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
