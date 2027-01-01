--!strict
-- First-person moves with everything the hands use up or set down: bandages,
-- tins, bottles, bags, quest tools. Pure maths in camera space like HandPose. A
-- move belongs to a kind of thing; where its lid, roll or rod is comes from the
-- model itself, so a new item needs only its line in Health/Using.
--
-- A move first plans its times, then gives the pose at any moment. The sounds
-- are part of the plan, so each one sits exactly on what the hand does.
local Common = require("@self/Common")
local Ease = require("../Core/Ease")
local Forearm = require("@self/Forearm")
local HandPose = require("./HandPose")
local Mouth = require("@self/Mouth")
local Things = require("@self/Things")
local Using = require("../Health/Using")
local Zones = require("../Health/Zones")

export type Shape = Common.Shape
export type Pose = Common.Pose
export type Beat = Common.Beat
export type Bit = Common.Bit
export type Side = Common.Side
export type Limb = Common.Limb

local UsePose = {}

UsePose.UP = 0.35 -- seconds until the hands are in view
UsePose.DOWN = 0.3 -- and out of it again
UsePose.CLICKS = Things.CLICKS

local START = UsePose.UP * 0.7 -- the move begins before they're all the way up
local LOW = 1.7

local moves: { [string]: Common.Move } = {
	taste = Mouth.taste,
	share = Mouth.share,
	wrap = Forearm.wrap,
	strap = Forearm.strap,
	splint = Forearm.splint,
	inject = Forearm.inject,
	sew = Forearm.sew,
	kit = Things.kit,
	set = Things.set,
	photo = Things.photo,
}

-- Moves that go to where the wound is.
local ON_LIMB: { [string]: boolean } = { wrap = true, strap = true, splint = true, sew = true, kit = true }

local BAG: Using.Use = { move = "kit", sound = "kit" }

-- What can be shown of it: a bag as long as the model it needs isn't there.
local function shown(use: Using.Use, shape: Shape): Using.Use
	for _, name in { use.piece or "", use.pouch or "" } do
		if name ~= "" and shape.pieces[name] == nil then
			return BAG
		end
	end
	return use
end

-- Everything that's felt and heard while it's used, in seconds from the start.
function UsePose.beats(use: Using.Use, length: number, shape: Shape): { Beat }
	use = shown(use, shape)
	local list: { Beat } = {
		{ at = 0.05, sound = "sleeve" },
		{ at = length - UsePose.DOWN - 0.02, sound = "stow" },
	}
	for _, beat in moves[use.move].plan(use, length - START - UsePose.DOWN, shape).beats do
		table.insert(
			list,
			{ at = math.clamp(beat.at + START, 0, length), sound = beat.sound, kick = beat.kick }
		)
	end
	table.sort(list, function(a: Beat, b: Beat): boolean
		return a.at < b.at
	end)
	return list
end

-- Which limb lies there for a wound at `zone`, and whether the arms swap: with a
-- wounded right arm the left hand does the work. Any other wound is treated on
-- the left forearm.
function UsePose.limb(zone: Zones.Zone?): (Limb, boolean)
	if zone == "leftLeg" or zone == "rightLeg" then
		return "leg", zone == "rightLeg"
	end
	return "arm", zone == "rightArm"
end

local ACROSS = Vector3.new(-1, 1, 1)

local function flip(at: CFrame): CFrame
	local x, y, z, a, b, c, d, e, f, g, h, i = at:GetComponents()
	return CFrame.new(-x, y, z, a, -b, -c, -d, e, f, -g, h, i)
end

local function flipSide(side: Side): Side
	return { shoulder = side.shoulder * ACROSS, pole = side.pole * ACROSS }
end

-- The same move with left and right swapped.
local function mirrored(pose: Pose): Pose
	local pieces: { [string]: CFrame | false } = {}
	for name, at in pose.pieces do
		pieces[name] = if at then flip(at) else false
	end
	local bits: { Bit } = {}
	for _, bit in pose.bits or {} do
		local other = table.clone(bit)
		other.at = flip(bit.at)
		table.insert(bits, other)
	end
	return {
		item = flip(pose.item),
		right = pose.left * ACROSS,
		left = pose.right * ACROSS,
		pieces = pieces,
		from = flipSide(pose.fromRight or HandPose.RIGHT),
		fromRight = flipSide(pose.from or HandPose.LEFT),
		leg = if pose.leg then { cframe = flip(pose.leg.cframe), size = pose.leg.size } else nil,
		kneel = pose.kneel,
		bits = bits,
		given = if pose.given then { which = pose.given.which, at = flip(pose.given.at) } else nil,
		head = if pose.head then pose.head * Vector3.new(1, -1, -1) else nil,
	}
end

-- `now` seconds into something that takes `length`, for a wound at `zone`.
function UsePose.solve(use: Using.Use, now: number, length: number, shape: Shape, zone: Zones.Zone?): Pose
	now = math.clamp(now, 0, length)
	use = shown(use, shape)
	local move = moves[use.move]
	local till = length - START - UsePose.DOWN
	local plan = move.plan(use, till, shape)
	local limb, swapped = UsePose.limb(zone)
	plan.limb = limb
	local t = now - START
	-- Up with a bit too much swing, down with all the weight.
	local hidden = 1 - Ease.land(now, 0, UsePose.UP, 0.18) + Ease.ramp(now, length - UsePose.DOWN, length)
	local hands, head = Common.jolted(plan.beats, t)
	local pose = move.pose(plan, use, t, till, shape, hands - Vector3.new(0, LOW * hidden, 0))
	pose.head = (pose.head or Vector3.zero) * (1 - math.clamp(hidden, 0, 1)) + head
	if pose.kneel then
		pose.kneel *= 1 - math.clamp(hidden, 0, 1)
	end
	if swapped and ON_LIMB[use.move] then
		return mirrored(pose)
	end
	return pose
end

return UsePose
