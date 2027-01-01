--!strict
-- First-person moves with something other than a gun: throwing a grenade and
-- swinging a blade. Pure maths in camera space, like GunPose: +X right, +Y up,
-- -Z forward, in studs.
local ArmPose = require("./ArmPose")
local Contact = require("./Contact")
local Ease = require("../Core/Ease")
local Grenades = require("../Grenades")
local Points = require("../Melee/Points")

-- Where the fist is and how it's turned: pitch, yaw, roll in degrees.
type Key = { at: number, hand: Vector3, turn: Vector3 }

export type Pose = {
	item: CFrame,
	right: Vector3, -- end of the right arm
	left: Vector3?, -- end of the left arm, nil when it isn't in view
	head: Vector3?, -- how the view goes along, in radians: up, unused, roll to the left
	-- Pieces that came off the item: where their middle is, or false when they are gone.
	loose: { [string]: CFrame | false }?,
}

local HandPose = {}

-- How many times as large a grenade or a light is in the own hands as where it
-- lies. Our fists are a bit wider than real ones, and it looked like a toy.
HandPose.LARGER = 1.2

HandPose.RIGHT = { shoulder = Vector3.new(0.95, -1.35, 0.35), pole = Vector3.new(0.7, -1, 0.2) }
HandPose.LEFT = { shoulder = Vector3.new(-0.75, -1.55, -0.1), pole = Vector3.new(-0.5, -1, 0.1) }

local function frame(hand: Vector3, turn: Vector3): CFrame
	return CFrame.new(hand)
		* CFrame.Angles(0, math.rad(turn.Y), 0)
		* CFrame.Angles(math.rad(turn.X), 0, 0)
		* CFrame.Angles(0, 0, math.rad(turn.Z))
end

-- Through the keys without stopping at them, as fast as the ones before and
-- after ask for, so a blow or a throw goes on through.
local function flowing(keys: { Key }, at: number): (Vector3, Vector3)
	local i = 1
	while i < #keys - 1 and at >= keys[i + 1].at do
		i += 1
	end
	local from, to = keys[i], keys[i + 1]
	local long = to.at - from.at
	local before, after = keys[i - 1], keys[i + 2]
	local function curve(what: (Key) -> Vector3): Vector3
		local a, b = what(from), what(to)
		local leaves = if before then (b - what(before)) / (to.at - before.at) * long else Vector3.zero
		local comes = if after then (what(after) - a) / (after.at - from.at) * long else Vector3.zero
		return Ease.hermite(a, leaves, b, comes, (at - from.at) / long)
	end
	return curve(function(key)
		return key.hand
	end), curve(function(key)
		return key.turn
	end)
end

local function through(keys: { Key }, at: number): CFrame
	return frame(flowing(keys, math.clamp(at, 0, 1)))
end

-- Coming to rest at every key.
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
	{ at = 0.4, hand = Vector3.new(0.3, -0.52, -1.12), turn = Vector3.new(8, 14, 8) },
	{ at = 0.8, hand = Vector3.new(0.34, -0.5, -1.08), turn = Vector3.new(8, 14, 6) },
	{ at = 1, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
}
local THROW: { Key } = {
	{ at = 0, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
	{ at = 0.2, hand = Vector3.new(0.92, 0.02, -0.42), turn = Vector3.new(62, -6, -20) },
	{ at = 0.36, hand = Vector3.new(0.4, 0.08, -1.62), turn = Vector3.new(-10, 8, 0) },
	{ at = 0.56, hand = Vector3.new(-0.06, -0.72, -1.62), turn = Vector3.new(-58, 24, 0) },
	{ at = 0.76, hand = Vector3.new(-0.1, -1.2, -1.2), turn = Vector3.new(-70, 26, 0) },
	{ at = 1, hand = Vector3.new(0.2, -2, -0.8), turn = Vector3.new(-60, 20, 0) },
}
local TOSS: { Key } = {
	{ at = 0, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
	{ at = 0.2, hand = Vector3.new(0.6, -1.2, -0.6), turn = Vector3.new(-30, 0, 0) },
	{ at = 0.36, hand = Vector3.new(0.38, -0.66, -1.5), turn = Vector3.new(30, 4, 0) },
	{ at = 0.52, hand = Vector3.new(0.34, -0.36, -1.7), turn = Vector3.new(48, 4, 0) },
	{ at = 0.72, hand = Vector3.new(0.36, -0.8, -1.4), turn = Vector3.new(30, 4, 0) },
	{ at = 1, hand = Vector3.new(0.4, -2, -0.8), turn = Vector3.new(0, 0, 0) },
}

-- What the head does meanwhile: back with the arm, then along with it. Degrees.
type Nod = { at: number, up: number, roll: number }
local NODS: { [string]: { Nod } } = {
	throw = { { at = 0.2, up = 2.2, roll = -1.8 }, { at = 0.44, up = -3, roll = 2 } },
	toss = { { at = 0.16, up = -1, roll = -0.6 }, { at = 0.4, up = 0.7, roll = 0.5 } },
	slash = { { at = 0.2, up = 0.7, roll = -1.3 }, { at = 0.48, up = -0.9, roll = 1.7 } },
	back = { { at = 0.2, up = 0.5, roll = 1.3 }, { at = 0.48, up = -0.7, roll = -1.6 } },
	stab = { { at = 0.28, up = 0.8, roll = -0.8 }, { at = 0.46, up = -1.5, roll = 0.5 } },
	chop = { { at = 0.28, up = 2, roll = -0.6 }, { at = 0.48, up = -3.2, roll = 0.6 } },
}
local HEAVY = 1.4 -- times as much with both hands on it

local function nod(move: string, at: number): Vector3
	local back, along = NODS[move][1], NODS[move][2]
	local first = Ease.ramp(at, 0, back.at)
	local second = Ease.ramp(at, back.at, along.at)
	local rest = 1 - Ease.ramp(at, along.at, 1)
	local function mix(from: number, to: number): number
		return math.rad((from + (to - from) * second) * first * rest)
	end
	return Vector3.new(mix(back.up, along.up), 0, mix(back.roll, along.roll))
end

-- Shares of the pull when the thumb flicks the safety clip off, and when the pin
-- comes out with its ring.
local CLIP_OFF = 0.36
HandPose.RING_OFF = 0.62
-- Of a throw, when the hand opens.
HandPose.RELEASE = 0.36
-- The grenade sits deep in the front of the fist with its lever against the
-- palm, so the fuse looks out on top and the ring points to the other hand.
local OUT = 0.07 -- studs its middle is past the end of the arm
local TURNED = CFrame.Angles(0, math.rad(125), 0)
-- The same fuse is on every grenade: its pieces from the top of the body.
local CLIP, RING, LEVER =
	Vector3.new(-0.107, 0, 0), Vector3.new(-0.03, 0.03, -0.028), Vector3.new(-0.033, -0.06, 0)
-- Where the end of the left arm is when it has the ring hooked on.
local HOOKED = Vector3.new(-0.13, -0.02, 0.01)

local function sit(fist: CFrame, middle: number): CFrame
	local arm = ArmPose.solve(HandPose.RIGHT.shoulder, fist.Position, HandPose.RIGHT.pole).fore.cframe
	return CFrame.new(fist.Position + arm.LookVector * OUT)
		* fist.Rotation
		* TURNED
		* CFrame.new(0, -middle * HandPose.LARGER, 0)
end

local function piece(item: CFrame, middle: number, spot: Vector3): CFrame
	return item * CFrame.new((spot + Vector3.new(0, middle * 2, 0)) * HandPose.LARGER)
end

-- Flies off with a push, turning and falling, `since` seconds ago.
local function flick(from: CFrame, since: number, push: Vector3): CFrame
	return CFrame.new(from.Position + push * since - Vector3.new(0, 14 * since * since, 0))
		* from.Rotation
		* CFrame.Angles(9 * since, 5 * since, 14 * since)
end

-- From the pocket to pin out, `progress` 0 to 1. Stays at 1, with the
-- lever held down, until it's thrown.
function HandPose.pull(progress: number, middle: number): Pose
	local fist = along(PULL, progress)
	local item = sit(fist, middle)
	local loose: { [string]: CFrame | false } = {}
	if progress >= CLIP_OFF then
		local since = (progress - CLIP_OFF) * Grenades.PULL
		local from = piece(sit(along(PULL, CLIP_OFF), middle), middle, CLIP)
		loose.Item_Clip = if since < 0.5 then flick(from, since, Vector3.new(0.9, 1.6, 0.2)) else false
	end
	-- The left hand comes up, hooks the ring and pulls the pin out to the side.
	local ring = piece(item, middle, RING)
	local reach = Ease.ramp(progress, 0.2, 0.5)
	local left = Vector3.new(-0.7, -2, -0.6):Lerp(ring.Position + HOOKED, reach)
	if progress >= HandPose.RING_OFF then
		local held = piece(sit(along(PULL, HandPose.RING_OFF), middle), middle, RING)
		local out = Ease.ramp(progress, HandPose.RING_OFF, 0.8)
		local away = Ease.ramp(progress, 0.8, 1)
		left = (held.Position + HOOKED)
			:Lerp(Vector3.new(-0.34, -0.56, -1.02), out)
			:Lerp(Vector3.new(-0.95, -1.9, -0.7), away)
		loose.Item_Ring = if progress < 1 then CFrame.new(left - HOOKED) * held.Rotation else false
	end
	return {
		item = item,
		right = fist.Position,
		left = if progress < 1 then left else nil,
		loose = loose,
		-- The pin sits tight: the pull goes through to the head.
		head = Vector3.new(-0.012, 0, 0.02)
			* Ease.window(progress, HandPose.RING_OFF - 0.05, HandPose.RING_OFF, HandPose.RING_OFF, 0.86),
	}
end

-- A flare: the left hand twists the cap off, and strikes it over the top.
local STRIKE: { Key } = {
	{ at = 0, hand = Vector3.new(0.5, -1.95, -0.7), turn = Vector3.new(-20, 0, 0) },
	{ at = 0.26, hand = Vector3.new(0.3, -0.68, -1.14), turn = Vector3.new(4, 14, 14) },
	{ at = 0.66, hand = Vector3.new(0.3, -0.66, -1.14), turn = Vector3.new(4, 14, 12) },
	{ at = 0.74, hand = Vector3.new(0.35, -0.6, -1.2), turn = Vector3.new(-2, 10, 2) },
	{ at = 1, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
}
local UNCAP = { 0.3, 0.44 } -- turning it, then it's off
local STROKE = { 0.6, 0.72 } -- the cap goes over the top, and it burns

-- A light stick: held flat in both hands and bent until the glass in it breaks,
-- then shaken.
local BEND: { Key } = {
	{ at = 0, hand = Vector3.new(0.5, -1.95, -0.7), turn = Vector3.new(-20, 0, 60) },
	{ at = 0.4, hand = Vector3.new(0.2, -0.56, -1.12), turn = Vector3.new(6, 6, 84) },
	{ at = 0.54, hand = Vector3.new(0.2, -0.54, -1.12), turn = Vector3.new(6, 6, 86) },
	{ at = 0.62, hand = Vector3.new(0.18, -0.62, -1.1), turn = Vector3.new(6, 6, 66) },
	{ at = 0.72, hand = Vector3.new(0.24, -0.55, -1.1), turn = Vector3.new(6, 6, 40) },
	{ at = 1, hand = Vector3.new(0.68, -0.38, -0.95), turn = Vector3.new(20, 6, -12) },
}
local SHAKES = 3
local REST = Vector3.new(-0.7, -2, -0.6) -- the left arm, out of view

local function strike(progress: number, middle: number): Pose
	local fist = along(STRIKE, progress)
	local item = sit(fist, middle)
	local top = item * Vector3.new(0, (middle * 2 - 0.06) * HandPose.LARGER, 0)
	local reach = Ease.ramp(progress, 0.08, UNCAP[1])
	local left = REST:Lerp(top + HOOKED, reach)
	local loose: { [string]: CFrame | false } = {}
	if progress >= UNCAP[1] then
		-- Off upwards, back over the top from the right to the left, and gone.
		local off = Ease.ramp(progress, UNCAP[1], UNCAP[2])
		local near = Ease.ramp(progress, UNCAP[2], STROKE[1])
		local stroke = Ease.ramp(progress, STROKE[1], STROKE[2])
		local away = Ease.ramp(progress, STROKE[2], 0.95)
		left += Vector3.new(-0.1, 0.16, 0.02) * off
		left += Vector3.new(0.26, -0.06, 0) * near
		left += Vector3.new(-0.44, 0.04, 0.06) * stroke
		left = left:Lerp(Vector3.new(-0.95, -1.9, -0.7), away)
		local twist = item.Rotation * CFrame.Angles(0, -1.6 * off, 0) * CFrame.Angles(0, 0, 1.2 * near)
		loose.Item_Cap = if progress < 0.95 then CFrame.new(left - HOOKED) * twist else false
	end
	return {
		item = item,
		right = fist.Position,
		left = if progress < 0.95 then left else nil,
		loose = loose,
	}
end

local function bend(progress: number, middle: number): Pose
	local fist = along(BEND, progress)
	local shaken = math.clamp((progress - 0.7) / 0.24, 0, 1)
	local shake = math.sin(shaken * SHAKES * 2 * math.pi) * math.sin(shaken * math.pi)
	fist = CFrame.new(0, 0.09 * shake, 0) * fist * CFrame.Angles(0, 0, 0.25 * shake)
	local item = sit(fist, middle * 0.55)
	local far = item * Vector3.new(0, middle * 1.7 * HandPose.LARGER, 0) + Vector3.new(-0.05, 0, 0.03)
	local left = REST:Lerp(far, Ease.ramp(progress, 0.12, 0.4))
		:Lerp(Vector3.new(-0.95, -1.9, -0.7), Ease.ramp(progress, 0.62, 0.82))
	return { item = item, right = fist.Position, left = if progress < 0.82 then left else nil }
end

-- From the pocket until it can be thrown, `progress` 0 to 1.
function HandPose.ready(kind: Grenades.Grenade, progress: number): Pose
	if kind.kind == "flare" then
		return strike(progress, kind.middle)
	elseif kind.kind == "stick" then
		return bend(progress, kind.middle)
	end
	return HandPose.pull(progress, kind.middle)
end

function HandPose.throw(progress: number, middle: number, toss: boolean): Pose
	local keys = if toss then TOSS else THROW
	local fist = through(keys, progress)
	local loose: { [string]: CFrame | false } = { Item_Clip = false, Item_Ring = false, Item_Cap = false }
	if progress >= HandPose.RELEASE then
		-- Nothing holds the lever down any more: its spring throws it off.
		local from = piece(sit(through(keys, HandPose.RELEASE), middle), middle, LEVER)
		loose.Item_Lever =
			flick(from, (progress / HandPose.RELEASE - 1) * Grenades.RELEASE, Vector3.new(2.6, 3.2, -1.5))
	end
	return {
		item = sit(fist, middle),
		right = fist.Position,
		left = nil,
		head = nod(if toss then "toss" else "throw", progress),
		loose = loose,
	}
end

-- Every move lands at 0.42 of its time, the same as Melee.IMPACT. The blade
-- crosses the middle of the view then, clear of the arm behind it.
local SWINGS: { [string]: { Key } } = {
	slash = {
		{ at = 0, hand = Vector3.new(0.85, -1.7, -0.7), turn = Vector3.new(30, -16, -10) },
		{ at = 0.22, hand = Vector3.new(0.86, -0.22, -0.92), turn = Vector3.new(64, -34, -34) },
		{ at = 0.42, hand = Vector3.new(0.34, -0.46, -1.56), turn = Vector3.new(40, 58, -58) },
		{ at = 0.56, hand = Vector3.new(-0.3, -0.62, -1.42), turn = Vector3.new(16, 98, -72) },
		{ at = 0.76, hand = Vector3.new(-0.42, -0.98, -1.15), turn = Vector3.new(4, 112, -80) },
		{ at = 1, hand = Vector3.new(-0.1, -2, -0.8), turn = Vector3.new(-20, 90, -70) },
	},
	-- The way back after a slash, when the next one follows right away.
	back = {
		{ at = 0, hand = Vector3.new(-0.2, -1.6, -0.9), turn = Vector3.new(-10, 90, 20) },
		{ at = 0.22, hand = Vector3.new(-0.5, -0.36, -1.1), turn = Vector3.new(26, 84, 58) },
		{ at = 0.42, hand = Vector3.new(0.02, -0.5, -1.56), turn = Vector3.new(44, -22, 60) },
		{ at = 0.56, hand = Vector3.new(0.7, -0.5, -1.36), turn = Vector3.new(36, -52, 60) },
		{ at = 0.76, hand = Vector3.new(1, -0.85, -0.95), turn = Vector3.new(20, -56, 52) },
		{ at = 1, hand = Vector3.new(0.95, -2, -0.7), turn = Vector3.new(10, -30, 30) },
	},
	-- From the hip, drawn right back, then with the whole arm.
	stab = {
		{ at = 0, hand = Vector3.new(0.75, -1.6, -0.6), turn = Vector3.new(24, 4, 0) },
		{ at = 0.28, hand = Vector3.new(0.7, -0.52, -0.66), turn = Vector3.new(22, 20, -16) },
		{ at = 0.42, hand = Vector3.new(0.46, -0.58, -1.72), turn = Vector3.new(24, 34, -30) },
		{ at = 0.52, hand = Vector3.new(0.45, -0.59, -1.7), turn = Vector3.new(23, 34, -32) },
		{ at = 0.76, hand = Vector3.new(0.5, -0.7, -1.05), turn = Vector3.new(24, 14, -16) },
		{ at = 1, hand = Vector3.new(0.6, -2, -0.8), turn = Vector3.new(10, 0, 0) },
	},
	chop = {
		{ at = 0, hand = Vector3.new(0.75, -1.7, -0.7), turn = Vector3.new(40, 0, 0) },
		{ at = 0.3, hand = Vector3.new(0.46, 0.06, -0.86), turn = Vector3.new(112, 6, -4) },
		-- Seen from the side where it lands: straight on, the axe is only a dot behind the fist.
		{ at = 0.42, hand = Vector3.new(0.42, -0.5, -1.5), turn = Vector3.new(44, 38, 14) },
		{ at = 0.47, hand = Vector3.new(0.36, -0.56, -1.56), turn = Vector3.new(36, 38, 12) },
		{ at = 0.58, hand = Vector3.new(0.1, -0.92, -1.5), turn = Vector3.new(-26, 16, 0) },
		{ at = 0.76, hand = Vector3.new(0.14, -1.2, -1.2), turn = Vector3.new(-34, 14, 0) },
		{ at = 1, hand = Vector3.new(0.3, -2.1, -0.8), turn = Vector3.new(-30, 10, 0) },
	},
}
-- The handle sits at the front edge of the fist, so the arm doesn't cover it.
local FRONT = Vector3.new(0, 0.07, -0.06)
-- A long tool is held lower and further out, or it fills the view.
local LONG = Vector3.new(0.08, -0.32, -0.2)

-- `hit` is what became of the blow (View/Contact), once it has landed.
function HandPose.swing(
	move: string,
	progress: number,
	points: Points.Points,
	twoHands: boolean,
	hit: Contact.Contact?
): Pose
	local fist = through(SWINGS[move], progress)
	if hit then
		fist = CFrame.new(hit.by) * fist * CFrame.Angles(hit.turn.X, hit.turn.Y, hit.turn.Z)
	end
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
		head = nod(move, progress) * (if twoHands then HEAVY else 1),
	}
end

return HandPose
