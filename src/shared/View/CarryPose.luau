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

CarryPose.PRONE_TURN = 36 -- the same lying down
local BACK = math.rad(18) -- how far up the chest is propped lying down
CarryPose.TURN = 20 -- degrees the chest is turned away from where the gun points
local SIDE = 42 -- the same with a long gun at the shoulder: the head beside it, both hands on it
-- Carried, not aimed: in front of the belly in both hands, the muzzle to the left
-- and a bit down. The arms' ends are as wide as the arms, so the gun lies on the
-- outer edge of both, or they would hide it. The elbows stay low.
local function across(way: Vector3): CFrame
	way = way.Unit
	local right = way:Cross(Vector3.new(-0.2, 1, -0.14))
	return CFrame.fromMatrix(Vector3.zero, right.Unit, right:Cross(way).Unit, -way)
end
local LOW = across(Vector3.new(-1, -0.27, -0.32))
-- Squatting, the knees are where the gun was and the ground is close: over them it
-- goes, and level.
local SQUAT, SQUAT_UP = across(Vector3.new(-1, 0.16, -0.5)), Vector3.new(0.02, 0.5, -0.12)
local LOW_GRIP = Vector3.new(-0.48, -1.02, -1.12) -- the pistol grip, from the right shoulder joint
local LOW_HAND, LOW_UNDER = Vector3.new(-0.24, -0.3, 0.12), Vector3.new(-0.15, -0.35, 0)
local SHORT_LOW = CFrame.Angles(math.rad(-38), 0, 0) -- a pistol, muzzle to the ground
-- Running: the same, but the muzzle up to the left. Pointing ahead, the left fist
-- would hide it from the front and the barrel would cross the face.
local RUN = across(Vector3.new(-1, 0.35, -0.45))
local RUN_GRIP = Vector3.new(-0.38, -0.9, -1.18) -- in front of a thick vest
-- Loading: as low as the chest, or the arms would hide the face and the gun. A
-- pistol turns its side to the front.
local RELOAD = CFrame.Angles(math.rad(30), math.rad(14), math.rad(-15))
local SHORT_RELOAD = CFrame.Angles(math.rad(10), math.rad(25), math.rad(-25))
-- End of the stock, from the right shoulder joint and as the gun points: in the
-- shoulder beside the face. Further left the gun would come out of the head.
local BUTT = Vector3.new(0, 0.3, -0.5)
local RELOAD_BUTT = Vector3.new(0.4, -0.3, -0.9) -- lower, and beside the vest
local PRONE_BUTT = Vector3.new(0, 0.42, -0.4)
local MOST_BACK = 1.1 -- studs further back over the shoulder a long gun goes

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
-- `turn` is how far the chest is turned away, see turned().
function CarryPose.waist(pitch: number, lean: number?, prone: boolean?, turn: number?): CFrame
	if prone then
		return CFrame.Angles(BACK, 0, 0)
	end
	return CFrame.Angles(0, 0, -(lean or 0))
		* CFrame.Angles(bent(pitch), 0, 0)
		* CFrame.Angles(0, -math.rad(turn or CarryPose.TURN), 0)
end

-- No stock: held out in front with both hands.
local function short(rig: GunTypes.Rig): boolean
	return rig.max.Z - rig.points.PistolGrip.Z < 0.4
end

-- Degrees the chest is turned away, 0 while the gun is carried, 1 with it up. A
-- pistol is held out in front of a chest that faces ahead.
function CarryPose.turned(rig: GunTypes.Rig, up: number): number
	return CarryPose.TURN + (if short(rig) then 0 else (SIDE - CarryPose.TURN) * up)
end

function CarryPose.neck(pitch: number, lean: number?, prone: boolean?, turn: number?): CFrame
	if prone then
		return lying(pitch)
	end
	return CFrame.Angles(0, math.rad(turn or CarryPose.TURN), 0)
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
local function near(rig: GunTypes.Rig, body: Body, gun: CFrame, how: string, most: number): CFrame
	local places = if how == "reload" then { loading(rig) } else { below(rig, 0, how), below(rig, 1, how) }
	local at, least = places[1], math.huge
	for _, place in places do
		local away = (gun * place - body.leftShoulder).Magnitude
		if away < least then
			at, least = place, away
		end
	end
	if how == "aimed" or how == "reload" then
		-- Straight back along the cheek first: sideways it would end up in the head.
		local back, away = gun.ZVector, gun * at - body.leftShoulder
		local along = away:Dot(back)
		local aside = away.Magnitude ^ 2 - along * along
		local reach = (body.arm * 0.97) ^ 2 - aside
		gun += back * math.clamp(-along - math.sqrt(math.max(0, reach)), 0, most)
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
	prone: boolean?,
	turned: number?,
	squat: number? -- 0 to 1, how far down they are
): CFrame
	local down = squat or 0
	if prone then
		-- Low doesn't exist down here: the gun rests in front.
		local up = lying(pitch)
		if short(rig) then
			-- Out in front on both forearms, not under the chin. Looking up lifts it less
			-- than the arms would, or it would stand above what hides them.
			local high = 0.1 - 0.8 * math.max(0, math.sin(pitch))
			local grip = body.rightShoulder + up * Vector3.new(-0.9, high, -body.arm * 0.9)
			return near(rig, body, CFrame.new(grip) * up * CFrame.new(-rig.points.PistolGrip), how, 0)
		end
		local butt = body.rightShoulder + up * PRONE_BUTT
		if how == "reload" then
			up *= CFrame.Angles(0, 0, math.rad(-25))
			-- Legs and long magazines stay off the ground.
			butt += Vector3.new(0, 0, math.clamp(-rig.min.Y - 0.9, 0, 0.6))
		end
		return near(rig, body, CFrame.new(butt) * up * CFrame.new(0, 0, -rig.max.Z), how, MOST_BACK)
	end
	-- A gun that isn't aimed hardly follows the eyes.
	local up = raised(pitch) * (if how == "low" or how == "run" then 0.4 else 1)
	local away = turned or CarryPose.turned(rig, if how == "low" or how == "run" then 0 else 1)
	local ahead = CFrame.Angles(0, math.rad(away), 0)
	local turn = ahead * CFrame.Angles(up, 0, 0)
	if how == "low" and not short(rig) then
		turn *= LOW:Lerp(SQUAT, down)
	elseif how == "run" and not short(rig) then
		turn *= RUN
	elseif how == "reload" and not short(rig) then
		turn *= RELOAD
	end
	if short(rig) then
		local out = turn * Vector3.new(-0.95, 0.42, -body.arm * 0.8)
		if how == "reload" then
			out = ahead * Vector3.new(-1.05, -0.65, -body.arm)
			turn *= SHORT_RELOAD
		elseif how == "run" then
			-- Close to the chest on both fists. Upright it would vanish between them.
			turn *= CFrame.Angles(math.rad(8), math.rad(25), 0)
			out = Vector3.new(-0.85, -0.25, -body.arm * 0.7)
		elseif how == "low" then
			-- Down in front of the belly, both arms nearly straight. Held across like a long
			-- gun it would vanish behind the hands.
			out = turn * Vector3.new(-0.85, -body.arm * 0.42, -body.arm * 0.72)
			turn *= SHORT_LOW:Lerp(CFrame.identity, down * 0.6)
			out += SQUAT_UP * down * 0.7
		end
		local gun = CFrame.new(body.rightShoulder + out) * turn * CFrame.new(-rig.points.PistolGrip)
		return if how == "reload" then near(rig, body, gun, how, 0) else gun
	end
	if how == "low" or how == "run" then
		-- What is behind the grip comes back towards the chest.
		local behind = rig.max.Z - rig.points.PistolGrip.Z
		local out = Vector3.new(0, 0, -0.35 * math.max(0, behind - 1.1))
		local at = if how == "run" then RUN_GRIP else LOW_GRIP + SQUAT_UP * down
		local grip = CFrame.new(body.rightShoulder + at + out) * turn
		return near(rig, body, grip * CFrame.new(-rig.points.PistolGrip), how, 0)
	end
	local butt = body.rightShoulder + ahead * (if how == "reload" then RELOAD_BUTT else BUTT)
	return near(rig, body, CFrame.new(butt) * turn * CFrame.new(0, 0, -rig.max.Z), how, MOST_BACK)
end

function CarryPose.trigger(rig: GunTypes.Rig, how: string): Vector3
	if short(rig) then
		return rig.points.PistolGrip + FIST
	end
	return rig.points.PistolGrip + (if how == "low" then LOW_HAND else BEHIND)
end

-- Where the left hand goes, in the gun's own space: on the handguard, as far
-- forward as the arm reaches unless it aims or runs, or where it loads the gun.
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
	local far = if how == "aimed" then 0.6 elseif how == "run" then 0.5 else 0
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
