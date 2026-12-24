--!strict
-- First-person moves with everything the hands use up or set down: bandages,
-- tins, bottles, bags, quest tools. Pure maths in camera space like HandPose. A
-- move belongs to a kind of thing; where its lid, roll or rod is comes from the
-- model itself, so a new item needs only its line in Health/Using.
local ArmPose = require("./ArmPose")
local Ease = require("../Core/Ease")
local HandPose = require("./HandPose")
local Using = require("../Health/Using")

-- The item stands with its foot at 0. `pieces` are its meshes.
export type Shape = { size: Vector3, pieces: { [string]: { middle: Vector3, size: Vector3 } } }

export type Pose = {
	item: CFrame,
	right: Vector3,
	left: Vector3,
	-- Pieces that aren't where the item is: where its foot would be, or false when they're gone.
	pieces: { [string]: CFrame | false },
	-- Where the left arm comes from when it lies across the view.
	from: Side?,
}

export type Side = { shoulder: Vector3, pole: Vector3 }

local UsePose = {}

UsePose.UP = 0.35 -- seconds until the hands are in view
UsePose.DOWN = 0.3 -- and out of it again

local HALF = ArmPose.WIDTH / 2
local AWAY = Vector3.new(-0.95, -2, -0.7) -- a left hand with nothing to do
local AWAY_RIGHT = Vector3.new(0.95, -2, -0.7)
local MOUTH = Vector3.new(0.02, -0.5, -0.4) -- just below the view
-- What a fist holds is in front of its end.
local FIST = Vector3.new(-0.04, 0.12, -0.06)
local FIST_LEFT = Vector3.new(0.04, 0.12, -0.06)

local function turned(x: number, y: number, z: number): CFrame
	return CFrame.Angles(0, math.rad(y), 0)
		* CFrame.Angles(math.rad(x), 0, 0)
		* CFrame.Angles(0, 0, math.rad(z))
end

-- Something let go of `since` seconds ago.
local function fall(from: CFrame, since: number, push: Vector3): CFrame | false
	if since > 0.6 then
		return false
	end
	return CFrame.new(push * since - Vector3.new(0, 7 * since * since, 0)) * from
end

-- Turned in its own place, `middle` in the item's space.
local function about(middle: Vector3, turn: CFrame): CFrame
	return CFrame.new(middle) * turn * CFrame.new(-middle)
end

-- How far through the `n`th of equal rounds, and which one it is.
local function rounds(t: number, from: number, till: number, pace: number): (number, number, number)
	local count = math.max(1, math.floor((till - from) / pace + 0.3))
	local at = math.clamp((t - from) / (till - from), 0, 0.99999) * count
	return at % 1, math.floor(at) + 1, count
end

-- The left forearm lies across the view, to be treated.
local LYING = Vector3.new(0.4, -0.38, -1.25)
local ELBOW = Vector3.new(-0.72, -0.58, -1.07)
local ACROSS: Side = { shoulder = ELBOW - Vector3.new(0.6, 0.62, 0.5), pole = Vector3.new(0.6, 0.62, 0.5) }

-- How it comes there, `t` 0 to 1 from the usual shoulder.
local function across(low: Vector3, t: number): Side
	return {
		shoulder = HandPose.LEFT.shoulder:Lerp(ACROSS.shoulder + low, t),
		pole = HandPose.LEFT.pole:Lerp(ACROSS.pole, t),
	}
end

-- A frame on the side that faces the eyes, `back` studs from the hand, with its
-- X across the arm, and the same in the middle of the arm.
local function forearm(back: number, low: Vector3): (CFrame, CFrame)
	local fore = ArmPose.solve(ACROSS.shoulder, LYING, ACROSS.pole).fore
	local axis = CFrame.new(low) * fore.cframe * CFrame.new(0, 0, back - fore.size.Z / 2)
	return axis * CFrame.new(0, HALF, 0), axis
end

type Move = (use: Using.Use, t: number, till: number, shape: Shape, low: Vector3) -> Pose

-- To the mouth ---------------------------------------------------------------

-- Opened with one hand, eaten or drunk from with the other.
local function taste(use: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local pieces: { [string]: CFrame | false } = {}
	local high = shape.size.Y
	local bar = use.opens == "wrap"
	-- A tin opener is worked by the right hand, so the left one has the tin.
	local side = if use.opens == "opener" then -1 else 1
	local fist = if side == 1 then FIST else FIST_LEFT
	-- A bar is held by one end and stands up from the fist.
	local stand = if bar
		then CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(
			shape.size.X / 2,
			0,
			0
		)
		else CFrame.new()
	high = if bar then shape.size.X else high
	local spot = Vector3.new(0, high * (if bar then 0.32 else 0.35), 0)

	local opened = 0.95
	local loose = use.piece and shape.pieces[use.piece]
	if use.opens == "opener" then
		opened = math.min(2.4, till * 0.5)
	end
	-- Sips or bites, each a bit further back than the last.
	local bite, count, all = rounds(t, opened + 0.1, till, if use.opens == "cap" then 1.5 else 1.2)
	local up = Ease.window(bite, 0, 0.35, 0.65, 1)
	local steep = if bar then 80 elseif shape.size.Y < 0.15 then 42 else 72 + 26 * count / all
	local tip = turned(6, 8 * side, 0):Lerp(turned(steep, 0, 0), up)
	local rest = Vector3.new(0.24 * side, -0.52, -1) + fist
	local lips = CFrame.new(MOUTH) * turned(steep, 0, 0) * CFrame.new(0, -high, 0) * spot
	local at = rest:Lerp(lips, up) + low
	local upright = CFrame.new(at) * tip * CFrame.new(-spot)
	local spin = 0

	-- The other hand opens it first.
	local top = upright * Vector3.new(0, high, 0)
	local away = if side == 1 then AWAY else AWAY_RIGHT
	-- The corner of the hand is enough, or it would cover what it does.
	local beside = Vector3.new(-0.15 * side, -0.07, 0.03)
	local reach = Ease.ramp(t, -0.15, 0.25)
	local other = away:Lerp(top + beside, reach)
	if use.piece and loose then
		local lid = loose.middle
		local touch = upright * stand * lid + beside
		other = away:Lerp(touch, reach)
		if use.opens == "cap" then
			local off = Ease.ramp(t, 0.68, 0.95)
			local turn = about(lid, CFrame.Angles(0, -5 * math.pi * Ease.ramp(t, 0.22, 0.7), 0))
			local gone = Ease.ramp(t, 0.8, 1.25)
			local push = Vector3.new(-0.04 * off, 0.1 * off, 0):Lerp(AWAY - touch, gone)
			pieces[use.piece] = if gone < 1 then CFrame.new(push) * upright * turn else false
			other = touch + push
		elseif use.opens == "tab" then
			-- It hinges at its front, up and back down.
			local hinge = lid - Vector3.new(0, 0, loose.size.Z / 2)
			local pull = Ease.ramp(t, 0.35, 0.6) - 0.85 * Ease.ramp(t, 0.68, 0.85)
			pieces[use.piece] = upright * about(hinge, CFrame.Angles(math.rad(65 * pull), 0, 0))
			other = (touch + Vector3.new(0, 0.1 * pull, 0.05 * pull)):Lerp(away, Ease.ramp(t, 0.72, 1.05))
		elseif use.opens == "wrap" then
			local off = Ease.ramp(t, 0.35, 0.75)
			local push = Vector3.new(-0.2, 0.26, 0.05) * off
			local base = upright * stand
			pieces[use.piece] = if t < 0.75
				then CFrame.new(push) * base
				else fall(CFrame.new(push) * base, t - 0.75, Vector3.new(-0.9, 0.2, 0))
			other = (touch + push):Lerp(away, Ease.ramp(t, 0.75, 1.05))
		elseif use.opens == "opener" then
			-- It bites round the rim while the tin turns under it.
			local work = Ease.window(t, 0.05, 0.3, opened - 0.3, opened)
			local bob = math.sin(t * 13) * work
			spin = 1.15 * 2 * math.pi * math.clamp((t - 0.3) / (opened - 0.6), 0, 1)
			local rim = upright * Vector3.new(shape.pieces.Item_Body.size.X / 2 - 0.02, high + 0.01, 0.04)
			local grab = rim + Vector3.new(0.06, 0.02 + 0.015 * bob, 0)
			other = away:Lerp(grab + Vector3.new(0.13, 0.03, 0.05), work)
			pieces[use.piece] = if t < opened
				then CFrame.new(other - Vector3.new(0.13, 0.03, 0.05)) * turned(-70, 60, 14 * bob) * CFrame.new(
					-lid
				)
				else false
		end
	else
		-- Only torn open.
		other = (top + beside + Vector3.new(-0.22, 0.12, 0) * Ease.ramp(t, 0.35, 0.6)):Lerp(
			away,
			Ease.ramp(t, 0.6, 1)
		)
		other = away:Lerp(other, reach)
	end
	local hand = at - fist
	return {
		item = upright * CFrame.Angles(0, spin, 0) * stand,
		right = if side == 1 then hand else other,
		left = if side == 1 then other else hand,
		pieces = pieces,
	}
end

-- One hand has the pack, the other keeps taking something out: pills, crackers.
local function share(use: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local pieces: { [string]: CFrame | false } = {}
	local flat = shape.size.Y < 0.2
	local left = Vector3.new(-0.22, -0.7, -1.22) + low
	local spot = if flat then shape.size * Vector3.new(0, 0.5, 0) else Vector3.new(0, shape.size.Y * 0.35, 0)
	-- What lies flat is turned up to the eyes.
	local item = CFrame.new(left + FIST_LEFT)
		* (if flat then turned(52, -14, 0) else turned(8, -12, 0))
		* CFrame.new(-spot)
	local taken = use.piece and shape.pieces[use.piece]
	local from = item * (if taken then taken.middle else Vector3.new(0, shape.size.Y, 0))
	local bite, count, all = rounds(t, 0, till, 1.5)
	local dip = Ease.window(bite, 0, 0.22, 0.3, 0.55)
	local eat = Ease.window(bite, 0.32, 0.58, 0.72, 0.98)
	-- Pills are pressed through the foil.
	local press = Ease.window(bite, 0.2, 0.25, 0.25, 0.3)
	local ready = Vector3.new(0.5, -0.8, -1.05) + low
	local over = from + Vector3.new(0.13, if taken then 0.02 else 0.08, 0.05)
	local right = ready
		:Lerp(over + Vector3.new(-0.02, -0.03, -0.03) * press, dip)
		:Lerp(MOUTH + Vector3.new(0.1, -0.08, 0.02), eat)
	if use.piece and taken and use.takes then
		if bite > 0.26 then
			local held = CFrame.new(right - over) * item
			local turn = about(taken.middle, turned(-25 * eat, 0, 0))
			pieces[use.piece] = if bite < 0.68 then held * turn else false
		elseif count > 1 then
			pieces[use.piece] = if bite > 0.2 then item else false
		end
		if count == all and bite >= 0.68 then
			pieces[use.piece] = false
		end
	end
	return { item = item, right = right, left = left, pieces = pieces }
end

-- On the left forearm --------------------------------------------------------

-- Out of its pouch, then round and round the arm.
local function wrap(use: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local pieces: { [string]: CFrame | false } = {}
	local roll = if use.piece then shape.pieces[use.piece] else nil
	local middle = if roll then roll.middle else Vector3.new(0, shape.size.Y / 2, 0)
	local size = if roll then roll.size else shape.size
	-- A roll turns around its longest side, which lies along the arm.
	local along = if size.X >= size.Y and size.X >= size.Z
		then CFrame.Angles(0, math.rad(90), 0)
		elseif size.Y >= size.Z then CFrame.Angles(math.rad(90), 0, 0)
		else CFrame.new()
	local thick = (size.X + size.Y + size.Z - math.max(size.X, size.Y, size.Z)) / 4

	local opened = if use.pouch then 0.75 else 0.1
	local _, axis = forearm(0.5, low)
	local turns = math.max(2, math.floor((till - opened - 0.5) / 0.8 + 0.5))
	local round = math.clamp((t - opened) / (till - opened - 0.4), 0, 1)
	local angle = math.rad(35) + round * turns * 2 * math.pi
	-- Up the arm a little with every turn, and pressed down at the end.
	local out = Vector3.new(math.cos(angle), math.sin(angle), 0)
	local slide = Vector3.new(0, 0, -0.12 + 0.24 * round)
	local wide = 1.18 - 0.16 * Ease.ramp(t, till - 0.35, till - 0.1)
	-- Around a square arm the way round is nearly square too.
	local far = (HALF / math.max(math.abs(out.X), math.abs(out.Y))) * 0.6 + HALF * 1.2 * 0.4
	local centre = axis * (out * (far * wide + thick) + slide)
	local rolled = (axis.Rotation * CFrame.Angles(0, 0, angle * 2.5) * along) + centre
	local item = rolled * CFrame.new(-middle)
	local right = axis * (out * (far * wide + thick * 2 + 0.06) + slide) + Vector3.new(0.05, 0, 0.04)
	local left = LYING + low
	local over = 1

	if use.pouch then
		-- Both hands in the middle: one keeps the pouch, the other pulls.
		local before = Vector3.new(-0.16, -0.66, -1.18) + low
		local packed = CFrame.new(before + FIST_LEFT)
			* turned(48, -20, 0)
			* CFrame.new(-shape.pieces[use.pouch].middle)
		local pull = Ease.ramp(t, 0.12, 0.42)
		local slip = Vector3.new(0.34, 0.1, 0.04) * pull
		local first = CFrame.new(slip) * packed
		local go = Ease.ramp(t, 0.42, opened)
		item = first:Lerp(item, go)
		right = (first * middle + Vector3.new(0.12, -0.04, 0.06)):Lerp(right, go)
		over = Ease.ramp(t, 0.4, opened)
		left = before:Lerp(left, over)
		pieces[use.pouch] = if t < 0.42 then packed else fall(packed, t - 0.42, Vector3.new(-0.7, 0.3, 0.2))
	end
	return { item = item, right = right, left = left, pieces = pieces, from = across(low, over) }
end

-- Round the arm in one go, then tightened with its rod or its ratchet.
local function strap(use: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local pieces: { [string]: CFrame | false } = {}
	local on = forearm(0.62, low)
	local lay = Ease.ramp(t, -0.1, 0.4)
	local item = (CFrame.new(0.35, 0.25, 0.25) * on * CFrame.Angles(0, math.rad(35), math.rad(-25))):Lerp(
		on,
		lay
	)
	local tool = shape.pieces[use.piece :: string]
	local top = item * (tool.middle + Vector3.new(0, tool.size.Y / 2, 0))
	local up = item.UpVector
	-- The loose end is pulled through first.
	local tug = Ease.window(t, 0.4, 0.62, 0.68, 0.9)
	local right = top + up * 0.03 + Vector3.new(0.08, 0, 0.05) + item.RightVector * 0.3 * tug
	local work = math.clamp((t - 0.95) / math.max(0.3, till - 1.1), 0, 1)
	if use.opens == "rod" then
		local turn = -work * 2.5 * 2 * math.pi
		pieces[use.piece :: string] = item * about(tool.middle, CFrame.Angles(0, turn, 0))
		local swing = Ease.window(t, 0.8, 1, till - 0.12, till)
		right += item:VectorToWorldSpace(Vector3.new(math.cos(turn), 0, -math.sin(turn))) * 0.09 * swing
	else
		-- Up and down, a click tighter each time.
		local pump = 0.5 - 0.5 * math.cos(work * math.max(2, math.floor((till - 1) / 0.3)) * 2 * math.pi)
		local hinge = tool.middle - Vector3.new(tool.size.X / 2, 0, 0)
		local lever = item * about(hinge, CFrame.Angles(0, 0, math.rad(48 * pump)))
		pieces[use.piece :: string] = lever
		right += lever * (tool.middle + Vector3.new(tool.size.X / 2, 0, 0)) - item * (tool.middle + Vector3.new(
			tool.size.X / 2,
			0,
			0
		))
	end
	return { item = item, right = right, left = LYING + low, pieces = pieces, from = across(low, 1) }
end

-- Laid along the arm and pressed into shape, place by place.
local function splint(_: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local on = forearm(0.52, low)
	local lay = Ease.ramp(t, -0.1, 0.45)
	local item = (CFrame.new(0.3, 0.3, 0.2) * on * CFrame.Angles(math.rad(-30), 0, 0)):Lerp(on, lay)
	local press, count = rounds(t, 0.55, till, 0.75)
	local spots = { -0.3, 0.28, 0 }
	local half = shape.size.Z / 2 * 0.8
	local here = spots[(count - 1) % 3 + 1] / 0.3 * half
	local before = if count == 1 then 0 else spots[(count - 2) % 3 + 1] / 0.3 * half
	local go = Ease.ramp(press, 0, 0.45)
	local lift = 0.16 * math.sin(math.pi * go) - 0.02 * Ease.window(press, 0.5, 0.65, 0.8, 1)
	local along = before + (here - before) * go
	local right = item * Vector3.new(0.04, shape.size.Y + 0.02 + (if t > 0.55 then lift else 0), along)
	return {
		item = item,
		right = right + Vector3.new(0.05, 0, 0.04),
		left = LYING + low,
		pieces = {},
		from = across(low, 1),
	}
end

-- Pressed into the arm, held there, pulled out and dropped.
local function inject(_: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local on = forearm(0.5, low)
	local half = shape.size.X / 2
	local middle = Vector3.new(0, shape.size.Y / 2, 0)
	local into = on * CFrame.Angles(0, math.rad(-20), 0) * CFrame.Angles(0, 0, math.rad(-105))
	local jab = Ease.ramp(t, 0.12, 0.26)
	local out = Ease.ramp(t, till - 0.35, till - 0.2)
	local off = 0.34 * (1 - jab) + 0.25 * out
	local way = into.RightVector -- of the needle
	local centre = into.Position - way * (half + off)
	local item = into.Rotation + centre
	return {
		item = item * CFrame.new(-middle),
		right = centre - way * 0.08 + Vector3.new(0.1, 0, 0.06),
		left = LYING + low,
		pieces = {},
		from = across(low, 1),
	}
end

-- Bags and cases -------------------------------------------------------------

-- A bag in the left hand; the right one opens it, takes something out and
-- presses it on the body, again and again.
local WOUND = Vector3.new(0.34, -0.66, -0.85)

local function kit(_: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local left = Vector3.new(-0.2, -0.85, -1.35) + low
	local round = rounds(t, 0.55, till, 1.45)
	local dip = Ease.window(round, 0, 0.22, 0.34, 0.5)
	local wound = Ease.window(round, 0.38, 0.6, 0.8, 1)
	local zip = Ease.window(t, -0.2, 0, 0.42, 0.6)
	-- The bag gives way a little while a hand is in it.
	local item = CFrame.new(left + Vector3.new(0.02, 0.06 - 0.025 * dip, 0))
		* CFrame.Angles(math.rad(-8), math.pi, 0)
	local top = item * Vector3.new(0, shape.size.Y, 0)
	local inside = top + Vector3.new(0.12, if shape.size.Y > 0.3 then -0.12 else -0.02, 0.06)
	-- Opening it goes along the top, end to end.
	local slide = Ease.ramp(t, 0.02, 0.42) - 0.5
	local zipping = top + Vector3.new(shape.size.X * 0.75 * slide + 0.08, 0.04, 0.06)
	local pressing = WOUND + low + Vector3.new(0.04 * math.sin(t * 9), 0.02 * math.cos(t * 9), 0)
	local ready = Vector3.new(0.6, -0.85, -1) + low * 0.5
	return {
		item = item,
		right = ready:Lerp(zipping, zip):Lerp(inside, dip):Lerp(pressing, wound),
		left = left,
		pieces = {},
	}
end

-- The open case lies in front and the left forearm is stitched up.
local function sew(use: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local pieces: { [string]: CFrame | false } = {}
	local item = CFrame.new(Vector3.new(0.5, -0.86, -1.32) + low) * turned(40, -12, 0)
	local on = forearm(0.56, low)
	local round, count = rounds(t, 0, till, 4.5)
	-- A new needle, then through, up until it's tight, and again a bit further.
	local fetch = if count == 1
		then 1 - Ease.ramp(round, 0.09, 0.18)
		else Ease.window(round, 0, 0.08, 0.11, 0.2)
	local stitch = t / 1.15
	local along = -0.16 * math.cos((math.floor(stitch) + Ease.ramp(stitch % 1, 0.7, 1)) * 0.6)
	local pull = Ease.window(stitch % 1, 0.25, 0.6, 0.7, 1)
	local push = 0.08 * math.cos(Ease.ramp(stitch % 1, 0, 0.3) * math.pi)
	local sewing = on * Vector3.new(push + 0.12 * pull, 0.02 + 0.24 * pull, along)
		+ Vector3.new(0.06, 0, 0.05)
	local inside = item * Vector3.new(0, shape.size.Y, 0) + Vector3.new(0.04, 0.04, 0.05)
	if use.piece and (count > 1 or round > 0.07) then
		pieces[use.piece] = false -- used up
	end
	return {
		item = item,
		right = sewing:Lerp(inside, fetch),
		left = LYING + low,
		pieces = pieces,
		from = across(low, 1),
	}
end

-- Quest tools ----------------------------------------------------------------

-- Set down in front, turned to its place and switched on.
local function set(_: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local down = Ease.ramp(t, 0.15, 0.75)
	local foot = Vector3.new(0, -0.55, -1.05):Lerp(Vector3.new(0.02, -0.92, -1.4), down) + low
	local shift = Ease.window(t, 0.8, 1.1, 1.3, 1.6)
	local item = CFrame.new(foot) * turned(12 * (1 - down) + 4, 14 * (1 - down) + 9 * shift, 0)
	local wide = shape.size.X / 2 + 0.05
	local left = item * Vector3.new(-wide, shape.size.Y * 0.35, 0.06)
	local right = item * Vector3.new(wide, shape.size.Y * 0.35, 0.06)
	-- One hand steadies it, the other presses here and there.
	local press, count = rounds(t, 1.6, till, 0.8)
	local work = Ease.ramp(t, 1.6, 1.9) * (1 - Ease.ramp(t, till - 0.3, till))
	local spot = item
		* Vector3.new(
			if count % 2 == 0 then 0.08 else 0.02,
			shape.size.Y * (if count % 3 == 0 then 0.7 else 1),
			0.05
		)
	local tap = 0.08 * (1 - Ease.window(press, 0.2, 0.45, 0.6, 0.85))
	right = right:Lerp(spot + Vector3.new(0.12, 0.05 + tap, 0.08), work)
	return { item = item, right = right, left = left, pieces = {} }
end

UsePose.CLICKS = { 0.45, 0.8 } -- shares of the time at which a picture is taken

-- Up to the eyes with both hands, two pictures.
local function photo(_: Using.Use, t: number, till: number, shape: Shape, low: Vector3): Pose
	local up = Ease.window(t, 0, 0.5, till - 0.25, till)
	local dip = 0
	for _, at in UsePose.CLICKS do
		dip += Ease.window(t, at * till - 0.08, at * till, at * till + 0.03, at * till + 0.14)
	end
	local foot = Vector3.new(0.02, -0.72, -1):Lerp(Vector3.new(0, -0.34, -0.82), up) + low
	local item = CFrame.new(foot - Vector3.new(0, 0.012 * dip, 0)) * turned(8 * (1 - up) - 1.2 * dip, 0, 0)
	local wide = shape.size.X / 2 + 0.07
	return {
		item = item,
		right = item * Vector3.new(wide, shape.size.Y * 0.45 - 0.02 * dip, 0.05),
		left = item * Vector3.new(-wide, shape.size.Y * 0.35, 0.05),
		pieces = {},
	}
end

local moves: { [string]: Move } = {
	taste = taste,
	share = share,
	wrap = wrap,
	strap = strap,
	splint = splint,
	inject = inject,
	kit = kit,
	sew = sew,
	set = set,
	photo = photo,
}

-- `now` seconds into something that takes `length`.
function UsePose.solve(use: Using.Use, now: number, length: number, shape: Shape): Pose
	now = math.clamp(now, 0, length)
	for _, name in { use.piece or "", use.pouch or "" } do
		if name ~= "" and shape.pieces[name] == nil then
			use = { move = "kit", sound = use.sound } :: Using.Use -- no model of it yet
		end
	end
	local hidden = 1 - Ease.ramp(now, 0, UsePose.UP) + Ease.ramp(now, length - UsePose.DOWN, length)
	local low = Vector3.new(0, -1.7 * hidden, 0)
	return moves[use.move](use, now - UsePose.UP * 0.7, length - UsePose.UP * 0.7 - UsePose.DOWN, shape, low)
end

return UsePose
