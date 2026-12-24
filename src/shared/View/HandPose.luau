--!strict
-- First-person moves with something other than a gun: throwing a grenade and
-- swinging a blade. Pure maths in camera space, like GunPose: +X right, +Y up,
-- -Z forward, in studs.
local Ease = require("../Core/Ease")
local Points = require("../Melee/Points")

-- Where the fist is and how it's turned: pitch, yaw, roll in degrees.
type Key = { at: number, hand: Vector3, turn: Vector3 }

export type Pose = {
	item: CFrame,
	right: Vector3, -- end of the right arm
	left: Vector3?, -- end of the left arm, nil when it isn't in view
	ring: boolean, -- the pin's ring still sits on the grenade
	leftRing: CFrame?, -- where the ring hangs once the left hand has it
}

local HandPose = {}

HandPose.RIGHT = { shoulder = Vector3.new(0.95, -1.35, 0.35), pole = Vector3.new(0.7, -1, 0.2) }
HandPose.LEFT = { shoulder = Vector3.new(-0.75, -1.55, -0.1), pole = Vector3.new(-0.5, -1, 0.1) }

local function frame(hand: Vector3, turn: Vector3): CFrame
	return CFrame.new(hand)
		* CFrame.Angles(0, math.rad(turn.Y), 0)
		* CFrame.Angles(math.rad(turn.X), 0, 0)
		* CFrame.Angles(0, 0, math.rad(turn.Z))
end

local function along(keys: { Key }, at: number): CFrame
	local from, to = keys[#keys], keys[#keys]
	for i = 2, #keys do
		if at < keys[i].at then
			from, to = keys[i - 1], keys[i]
			break
		end
	end
	local t = if to.at > from.at then Ease.ramp(at, from.at, to.at) else 1
	return frame(from.hand:Lerp(to.hand, t), from.turn:Lerp(to.turn, t))
end

local PULL: { Key } = {
	{ at = 0, hand = Vector3.new(0.5, -1.95, -0.7), turn = Vector3.new(-20, 0, 0) },
	{ at = 0.45, hand = Vector3.new(0.3, -0.62, -1.2), turn = Vector3.new(8, 14, 8) },
	{ at = 0.8, hand = Vector3.new(0.34, -0.6, -1.15), turn = Vector3.new(8, 14, 6) },
	{ at = 1, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
}
local THROW: { Key } = {
	{ at = 0, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
	{ at = 0.16, hand = Vector3.new(0.74, -0.08, -0.72), turn = Vector3.new(45, 0, -14) },
	{ at = 0.36, hand = Vector3.new(0.3, -0.1, -1.6), turn = Vector3.new(-25, 8, 0) },
	{ at = 0.62, hand = Vector3.new(0.02, -0.95, -1.35), turn = Vector3.new(-60, 20, 0) },
	{ at = 1, hand = Vector3.new(0.2, -2, -0.8), turn = Vector3.new(-60, 20, 0) },
}
local TOSS: { Key } = {
	{ at = 0, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
	{ at = 0.16, hand = Vector3.new(0.6, -1.15, -0.7), turn = Vector3.new(-25, 0, 0) },
	{ at = 0.36, hand = Vector3.new(0.38, -0.65, -1.5), turn = Vector3.new(30, 4, 0) },
	{ at = 0.62, hand = Vector3.new(0.38, -0.8, -1.35), turn = Vector3.new(30, 4, 0) },
	{ at = 1, hand = Vector3.new(0.4, -2, -0.8), turn = Vector3.new(0, 0, 0) },
}

-- Share of the pull when the ring comes off.
local RING_OFF = 0.62
-- The fist closes around the lower half; the fuse looks out on top.
local STANDS = Vector3.new(-0.03, 0.09, -0.03)

-- From the pocket to pin out, `progress` 0 to 1. Stays at 1 until it's thrown.
function HandPose.pull(progress: number, middle: number): Pose
	local fist = along(PULL, progress)
	local item = fist * CFrame.new(STANDS - Vector3.new(0, middle, 0))
	-- The left hand comes up to the ring and pulls it away to the side.
	local ring = item * Vector3.new(-0.05, middle * 2 + 0.03, 0)
	local reach = Ease.ramp(progress, 0.15, 0.5)
	local away = Ease.ramp(progress, RING_OFF - 0.04, 1.05)
	local left = Vector3.new(-0.7, -2, -0.6):Lerp(ring + Vector3.new(-0.09, 0.02, -0.06), reach)
	left = left:Lerp(Vector3.new(-0.95, -1.9, -0.7), away)
	local off = progress >= RING_OFF
	return {
		item = item,
		right = fist.Position,
		left = if progress < 1 then left else nil,
		ring = not off,
		leftRing = if off and progress < 1 then CFrame.new(left + Vector3.new(0.09, 0.02, -0.04)) else nil,
	}
end

function HandPose.throw(progress: number, middle: number, toss: boolean): Pose
	local fist = along(if toss then TOSS else THROW, progress)
	return {
		item = fist * CFrame.new(STANDS - Vector3.new(0, middle, 0)),
		right = fist.Position,
		left = nil,
		ring = false,
		leftRing = nil,
	}
end

-- Every move lands at 0.42 of its time, the same as Melee.IMPACT. The blade
-- crosses the middle of the view then, clear of the arm behind it.
local SWINGS: { [string]: { Key } } = {
	slash = {
		{ at = 0, hand = Vector3.new(0.9, -1.9, -0.7), turn = Vector3.new(20, -10, 0) },
		{ at = 0.2, hand = Vector3.new(0.82, -0.42, -1.1), turn = Vector3.new(52, -22, -30) },
		{ at = 0.42, hand = Vector3.new(0.3, -0.42, -1.5), turn = Vector3.new(30, 42, -62) },
		{ at = 0.58, hand = Vector3.new(-0.25, -0.66, -1.35), turn = Vector3.new(4, 80, -75) },
		{ at = 1, hand = Vector3.new(0, -2.05, -0.8), turn = Vector3.new(-20, 70, -70) },
	},
	stab = {
		{ at = 0, hand = Vector3.new(0.8, -1.9, -0.7), turn = Vector3.new(20, 0, 0) },
		{ at = 0.28, hand = Vector3.new(0.58, -0.5, -0.95), turn = Vector3.new(24, 26, -20) },
		{ at = 0.42, hand = Vector3.new(0.26, -0.44, -1.75), turn = Vector3.new(20, 14, -20) },
		{ at = 0.56, hand = Vector3.new(0.28, -0.47, -1.65), turn = Vector3.new(20, 14, -20) },
		{ at = 1, hand = Vector3.new(0.6, -2, -0.8), turn = Vector3.new(10, 0, 0) },
	},
	chop = {
		{ at = 0, hand = Vector3.new(0.75, -1.9, -0.7), turn = Vector3.new(30, 0, 0) },
		{ at = 0.28, hand = Vector3.new(0.52, -0.2, -1.05), turn = Vector3.new(88, 10, 0) },
		{ at = 0.42, hand = Vector3.new(0.28, -0.44, -1.5), turn = Vector3.new(24, 16, 0) },
		{ at = 0.58, hand = Vector3.new(0.14, -0.9, -1.4), turn = Vector3.new(-14, 18, 0) },
		{ at = 1, hand = Vector3.new(0.3, -2.1, -0.8), turn = Vector3.new(-30, 10, 0) },
	},
}
-- The handle sits at the front edge of the fist, so the arm doesn't cover it.
local FRONT = Vector3.new(0, 0.07, -0.06)
-- A long tool is held lower and further out, or it fills the view.
local LONG = Vector3.new(0.08, -0.32, -0.2)

function HandPose.swing(move: string, progress: number, points: Points.Points, twoHands: boolean): Pose
	local fist = along(SWINGS[move], progress)
	if twoHands then
		fist = CFrame.new(LONG) * fist
	end
	local item = fist * CFrame.new(FRONT - points.grip)
	return {
		item = item,
		right = fist.Position,
		left = if twoHands
			then item * points.grip:Lerp(points.front, 0.5) - Vector3.new(0.05, 0.1, 0)
			else nil,
		ring = false,
		leftRing = nil,
	}
end

-- Using medicine or food for `now` seconds. `size` is the item's, which stands
-- with its foot at 0 in its own space.
function HandPose.use(move: string, now: number, size: Vector3): Pose
	local up = Ease.smooth(now / 0.35) -- both hands come into view
	local low = Vector3.new(0, -1.5 * (1 - up), 0)
	local lift = CFrame.new(0, -size.Y / 2, 0)
	if move == "wrap" then
		-- The left forearm lies across the view and the right hand goes round it.
		local around = now * 2 * math.pi / 1.1
		local left = Vector3.new(0.2, -0.62, -1.3) + low
		local ring = Vector3.new(-0.22, -0.72, -1.22) + low
		local right = ring + Vector3.new(0.2, 0.26 * math.sin(around), 0.24 * math.cos(around))
		local item = CFrame.new(right + Vector3.new(-0.08, 0.1, -0.06))
			* CFrame.Angles(around, 0, math.rad(90))
		return { item = item * lift, right = right, left = left, ring = false, leftRing = nil }
	elseif move == "swallow" then
		-- To the mouth just below the view, and back to look at it.
		local bite = Ease.window(now % 1.5, 0.45, 0.8, 1, 1.35)
		local right = Vector3.new(0.45, -0.62, -1.15):Lerp(Vector3.new(0.12, -0.62, -0.42), bite) + low
		local item = CFrame.new(right + Vector3.new(-0.04, 0.12, -0.06))
			* CFrame.Angles(math.rad(12 + 55 * bite), 0, 0)
		return {
			item = item * CFrame.new(0, -size.Y * 0.3, 0),
			right = right,
			left = nil,
			ring = false,
			leftRing = nil,
		}
	elseif move == "inject" then
		local press = Ease.ramp(now, 0.4, 0.6)
		local left = Vector3.new(0.05, -0.75, -1.3) + low
		local right = Vector3.new(0.5, -0.3, -1.05):Lerp(Vector3.new(0.1, -0.45, -1.12), press) + low
		local item = CFrame.new(right + Vector3.new(-0.12, -0.02, -0.06)) * CFrame.Angles(0, 0, math.rad(60))
		return { item = item * lift, right = right, left = left, ring = false, leftRing = nil }
	end
	-- The bag stands on the left hand while the right one keeps reaching in.
	local reach = Ease.window(now % 1.3, 0.1, 0.4, 0.65, 1)
	local left = Vector3.new(-0.2, -0.85, -1.35) + low
	local bag = left + Vector3.new(0.02, 0.06, 0)
	local right = Vector3.new(0.75, -0.8, -1):Lerp(bag + Vector3.new(0.16, 0.08 + size.Y * 0.4, 0.06), reach)
		+ low * 0.5
	return {
		item = CFrame.new(bag) * CFrame.Angles(math.rad(-8), math.rad(180), 0),
		right = right,
		left = left,
		ring = false,
		leftRing = nil,
	}
end

return HandPose
