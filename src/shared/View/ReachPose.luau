--!strict
-- What the free left hand does besides holding the gun: pushing a door,
-- turning a key, picking something up, searching, pulling something open, going on the
-- edge of a wall, to the helmet or to a switch on the gun. Pure maths in camera space.
local Ease = require("../Core/Ease")

export type Kind =
	"push"
	| "try"
	| "unlock"
	| "take"
	| "search"
	| "pull"
	| "brace"
	| "plant"
	| "down"
	| "up"
	| "cap"
	| "switch"

export type Pose = {
	hand: Vector3,
	-- Where the middle of the key or the thing picked up is, nil while the hand is empty.
	item: CFrame?,
	-- How far the shoulder has come down and forward with it, 0 to 1.
	down: number,
}

local ReachPose = {}

-- Seconds each one takes, and after how many the hand has done it.
ReachPose.TIMES = {
	push = 0.78,
	try = 0.85,
	unlock = 1.45,
	take = 0.75,
	search = 1.1,
	pull = 1.3,
	brace = 0.6,
	plant = 0.66,
	down = 0.85,
	up = 0.8,
	cap = 0.75,
	switch = 0.42,
} :: { [Kind]: number }
ReachPose.DONE = {
	push = 0.25,
	try = 0.2,
	unlock = 0.8,
	take = 0,
	search = 0,
	pull = 0,
	brace = 0,
	plant = 0,
	down = 0.3,
	up = 0.3,
	cap = 0.36,
	switch = 0.17,
} :: { [Kind]: number }

ReachPose.LIES = 0.24 -- seconds until the hand lies on the edge of a wall

ReachPose.AWAY = Vector3.new(-0.95, -2, -0.7) -- the hand when it holds nothing

local POCKET = Vector3.new(-0.4, -1.45, -0.6)
local DEEP = 1.45 -- studs in front of the eyes, as far as the arm gets
local LEANING = 2.1 -- and as far as the arm gets with the shoulder behind it
local TOP = -0.1 -- it takes hold from below, so that what opens stays in sight
local PALM = Vector3.new(0, 0.15, 0) -- how far the end of the arm is over what it holds
local FIST = Vector3.new(0.02, 0.08, -0.08) -- what it holds, from the end of the arm

-- The place at arm's length that covers `spot` on the screen.
-- `far` leans in for it, `low` and `high` are as far down and up as the hand goes.
function ReachPose.toward(spot: Vector3, far: boolean?, low: number?, high: number?): Vector3
	if spot.Z > -0.4 then
		return Vector3.new(-0.2, -0.7, -DEEP) -- beside or behind them
	end
	local scale = math.min(DEEP, -spot.Z) / -spot.Z
	if far then
		-- Leaning in, down to a drawer or a lid. The palm covers the handle, and
		-- stays in sight when that is under the edge of the view.
		local deep = math.clamp(-spot.Z, 0.8, LEANING)
		local there = (spot + PALM) * (deep / -spot.Z)
		return Vector3.new(
			math.clamp(there.X, -0.9 * deep, 0.6 * deep),
			math.clamp(there.Y, -0.55 * deep, TOP * deep),
			-deep
		)
	end
	return Vector3.new(
		math.clamp(spot.X * scale, -0.65, 0.25),
		math.clamp(spot.Y * scale, low or -0.75, high or 0.05),
		-math.clamp(-spot.Z, 0.8, DEEP)
	)
end

-- Bending over something low: the shoulder goes down ahead of the knees, so the
-- arm comes up from below and only the end of it is in the picture.
local BENT = Vector3.new(-0.55, -2, -0.95)

function ReachPose.shoulder(usual: Vector3, pose: Pose): Vector3
	return usual:Lerp(BENT, pose.down)
end

ReachPose.BENDS = 0.3 -- seconds
local OVER = 1.35 -- studs the head goes forward at most
local LOWER = 0.7 -- and down
local BESIDE = 1.7 -- closer than that it doesn't go to what it bends over

local RISES, NEARER = 0.45, 0.9 -- and up and forward, to look down into something high
local KNEELS, LEVEL = 2.5, 0.7 -- and down before an oven, until it's this much over its middle

-- Which way one looks into a thing: from above like into a drawer or a chest, or
-- from the front like into a safe.
export type Into = "above" | "front"

-- Where the head goes for a thing at `spot`, seen from the eyes of somebody who
-- stands straight: x right, y up, -z ahead. What is high enough needs none of it,
-- unless one looks into it from above, like a till on a counter: its front would
-- hide what lies in it. Before something low with a door they kneel.
function ReachPose.bend(spot: Vector3, into: Into?): Vector3
	local flat = Vector3.new(spot.X, 0, spot.Z)
	local low = Ease.ramp(-spot.Y, 2.3, 3.5)
	local high = if into == "above" then Ease.ramp(-spot.Y, 2.3, 1.5) else 0
	if flat.Magnitude < 1e-3 then
		return Vector3.zero
	elseif high > 0 then
		local nearer = math.clamp(flat.Magnitude - BESIDE, 0, NEARER)
		return flat.Unit * (nearer * high) + Vector3.new(0, RISES * high, 0)
	elseif low == 0 then
		return Vector3.zero
	end
	if into == "front" then
		local down = Ease.ramp(-spot.Y, 2.3, 2.8)
		return Vector3.new(0, -math.clamp(-spot.Y - LEVEL, 0, KNEELS) * down, 0)
	end
	local ahead = math.clamp(flat.Magnitude - BESIDE, 0, OVER)
	return flat.Unit * (ahead * low) - Vector3.new(0, LOWER * low, 0)
end

-- How far the view turns up, in radians, so that the thing stays where it was in the
-- picture when the head has moved by `head`.
function ReachPose.tilt(spot: Vector3, head: Vector3): number
	local function up(at: Vector3): number
		return math.atan2(at.Y, math.max(0.5, math.sqrt(at.X * at.X + at.Z * at.Z)))
	end
	return up(spot - head) - up(spot)
end

-- A key's model lies flat with its ring behind it and to the right.
local KEY = CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(0, math.rad(-52), 0)

-- Puts the middle of an item of this size at 0, a key pointing ahead.
function ReachPose.held(kind: Kind, size: Vector3): CFrame
	return (if kind == "unlock" then KEY else CFrame.identity) * CFrame.new(0, -size.Y / 2, 0)
end

local function path(t: number, points: { { any } }): Vector3
	local last = points[1]
	for _, point in points do
		if t < point[1] then
			return last[2]:Lerp(point[2], Ease.ramp(t, last[1], point[1]))
		end
		last = point
	end
	return last[2]
end

-- On the edge of a wall: over the head to pull up. A low one is under the picture
-- by the time a hand gets there, so the hand stays at the bottom of the picture
-- as long as the edge is ahead, and goes down out of sight as the body passes it.
local BOTTOM = 0.6 -- studs down for every stud ahead
local REACHES = 0.12 -- seconds; a runner is past the wall a moment later
local PACE = 0.075 -- seconds for every stud, for a hand that comes from further away

local function edge(spot: Vector3): Vector3
	local ahead = math.max(0.41, -spot.Z)
	local seen = -BOTTOM * math.clamp(ahead, 0.8, DEEP)
	local low = seen + (-1.15 - seen) * Ease.ramp(-spot.Z, 0.9, 0.2)
	return ReachPose.toward(Vector3.new(spot.X, spot.Y, -ahead), false, low, 0.7)
end

-- Flat on the ground ahead of somebody who gets down to it or crawls. It stays in
-- the picture while the weight is on it, and slides out under it.
local GROUND = 0.5 -- studs down for every stud ahead

local function ground(spot: Vector3): Vector3
	local ahead = math.max(0.5, -spot.Z)
	local deep = math.clamp(ahead, 0.7, DEEP)
	local passing = Ease.ramp(-spot.Z, 1.3, 0.3)
	return Vector3.new(
		math.clamp(spot.X * deep / ahead, -0.72, -0.3),
		math.clamp((spot.Y + PALM.Y) * deep / ahead, -GROUND * deep, -0.35) - 0.75 * passing,
		-deep
	)
end

-- On the helmet, just over the picture, and where what hangs on it is once it's
-- in front of the eyes.
local BROW = Vector3.new(-0.2, 0.62, -0.62)
local EYES = Vector3.new(-0.18, 0.02, -0.72)
local TAP = Vector3.new(0, 0.035, 0.02)
local STRETCH = 0.3 -- studs at most from where the hand holds the gun to the switch

local function solve(kind: Kind, t: number, from: Vector3, spot: Vector3, lets: number): Pose
	local at = if kind == "brace" then edge(spot) else ReachPose.toward(spot, kind == "pull")
	local ahead = Vector3.new(0, 0, -0.22)
	if kind == "push" then
		-- Onto the handle, down with it, then the weight of the arm against the door.
		local down = Vector3.new(0, -0.05, 0) * Ease.land(t, 0.18, 0.25, 0.3)
		local lean = ahead * 1.3 * Ease.land(t, 0.26, 0.42, 0.3)
		local back = Ease.ramp(t, 0.5, 0.78)
		local hand = from:Lerp(at, Ease.land(t, 0, 0.2, 0.25)) + down + lean
		return { hand = hand:Lerp(from, back), item = nil, down = 0 }
	elseif kind == "try" then
		-- The handle goes down, but it doesn't give: a push, and a harder one.
		local first = Ease.window(t, 0.22, 0.27, 0.27, 0.36)
		local second = Ease.window(t, 0.38, 0.43, 0.43, 0.54)
		local hand = path(t, { { 0, from }, { 0.2, at }, { 0.58, at }, { 0.85, from } })
		local down = Vector3.new(0, -0.05, 0) * Ease.window(t, 0.18, 0.25, 0.5, 0.6)
		return { hand = hand + down + ahead * (0.3 * first + 0.5 * second), item = nil, down = 0 }
	elseif kind == "brace" then
		-- Flat on the edge, and it takes the weight.
		local weight = Vector3.new(0, -0.05, 0) * Ease.window(t, 0.16, ReachPose.LIES, ReachPose.LIES, 0.4)
		local there = math.max(REACHES, PACE * (at - from).Magnitude)
		local hand = from:Lerp(at, Ease.land(t, 0, there, 0.2)) + weight
		return { hand = hand:Lerp(from, Ease.ramp(t, 0.3, 0.6)), item = nil, down = 0 }
	elseif kind == "plant" then
		-- Over what lies there, down on it, and the arm gives a little under the weight.
		local down = ground(spot)
		local lifted = Vector3.new(0, 0.16, 0) * Ease.window(t, 0, 0.12, 0.12, 0.24)
		local weight = Vector3.new(0, -0.06, 0.03) * Ease.window(t, 0.2, 0.3, 0.3, 0.5)
		local hand = from:Lerp(down, Ease.land(t, 0, 0.24, 0.35)) + lifted + weight
		return { hand = hand:Lerp(from, Ease.ramp(t, 0.36, 0.66)), item = nil, down = 0 }
	elseif kind == "down" or kind == "up" then
		-- Takes hold of it, swings it, lets go.
		local first, last = BROW, EYES
		if kind == "up" then
			first, last = EYES, BROW
		end
		local hand = path(t, {
			{ 0, from },
			{ 0.26, first },
			{ 0.32, first },
			{ 0.5, last },
			{ if kind == "up" then 0.8 else 0.85, from },
		})
		return { hand = hand, item = nil, down = 0 }
	elseif kind == "cap" then
		local press = Vector3.new(0, -0.04, 0.04) * Ease.window(t, 0.3, 0.36, 0.36, 0.44)
		return {
			hand = path(t, { { 0, from }, { 0.28, BROW }, { 0.46, BROW }, { 0.75, from } }) - press,
			item = nil,
			down = 0,
		}
	elseif kind == "switch" then
		-- It never lets go of the gun: it slides over and a finger presses.
		local way = spot - from
		local over = from + way * math.min(1, STRETCH / math.max(way.Magnitude, 1e-3))
		local press = TAP * Ease.window(t, 0.11, 0.17, 0.17, 0.24)
		return {
			hand = path(t, { { 0, from }, { 0.13, over }, { 0.22, over }, { 0.42, from } }) - press,
			item = nil,
			down = 0,
		}
	elseif kind == "take" then
		local hand = path(t, { { 0, from }, { 0.22, at }, { 0.28, at }, { 0.52, POCKET }, { 0.75, from } })
		return { hand = hand, item = if t > 0.22 and t < 0.52 then CFrame.new(hand + FIST) else nil, down = 0 }
	elseif kind == "pull" then
		-- It holds on to `spot`, which moves, and lets go of it.
		local gone = math.min(lets + 0.35, ReachPose.TIMES.pull)
		return {
			hand = path(t, { { 0, from }, { 0.25, at }, { lets, at }, { gone, from } }),
			item = nil,
			down = 0,
		}
	elseif kind == "search" then
		local work = Ease.window(t, 0.2, 0.3, 0.75, 0.88)
		local about = Vector3.new(0.1 * math.sin(t * 15), 0.05 * math.sin(t * 23), 0) * work
		return {
			hand = path(t, { { 0, from }, { 0.22, at }, { 0.85, at }, { 1.1, from } }) + about,
			item = nil,
			down = 0,
		}
	end
	-- Out of the pocket, into the lock, a quarter turn, and the door gives.
	local hand = path(t, {
		{ 0, from },
		{ 0.2, POCKET },
		{ 0.5, at },
		{ 0.8, at },
		{ 0.95, at + ahead * 0.7 },
		{ 1.2, POCKET },
		{ 1.45, from },
	})
	local turn = Ease.window(t, 0.55, 0.75, 0.95, 1.1)
	return {
		hand = hand,
		item = if t > 0.2 and t < 1.2
			then CFrame.new(hand + FIST) * CFrame.Angles(0, 0, math.rad(-90 * turn))
			else nil,
		down = 0,
	}
end

local BOWS: { [Kind]: boolean } = { pull = true, search = true, take = true }

-- `t` seconds in. `from` is where the hand would be anyway, `spot` what it reaches
-- for. A pull lets go after `lets` seconds.
function ReachPose.solve(kind: Kind, t: number, from: Vector3, spot: Vector3, lets: number?): Pose
	local let = math.clamp(lets or 1, 0.3, 1)
	local pose = solve(kind, t, from, spot, let)
	if BOWS[kind] then
		local ends = if kind == "pull"
			then math.min(let + 0.35, ReachPose.TIMES.pull)
			else ReachPose.TIMES[kind]
		pose.down = Ease.window(t, 0, 0.2, ends - 0.3, ends)
	end
	return pose
end

return ReachPose
