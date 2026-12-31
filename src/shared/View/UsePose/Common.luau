--!strict
-- What all hand moves share: where the fists and the treated forearm are, bits
-- of cloth, and the beats, the moments at which something is felt and heard.
local ArmPose = require("../ArmPose")
local Ease = require("../../Core/Ease")
local HandPose = require("../HandPose")
local Using = require("../../Health/Using")

-- The item stands with its foot at 0. `pieces` are its meshes.
export type Shape = { size: Vector3, pieces: { [string]: { middle: Vector3, size: Vector3 } } }

export type Side = { shoulder: Vector3, pole: Vector3 }

-- A flat bit of what is used up, drawn as a plain block.
export type Bit = { at: CFrame, size: Vector3, kind: Using.Cloth, shade: number? }

export type Pose = {
	item: CFrame,
	right: Vector3,
	left: Vector3,
	-- Pieces that aren't where the item is: where its foot would be, or false when they're gone.
	pieces: { [string]: CFrame | false },
	-- Where the left arm comes from when it lies across the view, and the right one with it.
	from: Side?,
	fromRight: Side?,
	bits: { Bit }?,
	-- The middle of something else taken out, by its number in Using.gives.
	given: { which: number, at: CFrame }?,
	-- What the head does along with it, in radians: pitch, yaw, roll.
	head: Vector3?,
}

-- A moment at which the hands meet something. `sound` is a file in sounds/hands,
-- `kick` how the hands are jolted by it, in studs.
export type Beat = { at: number, sound: string?, kick: Vector3? }

-- The times of one move, worked out once. The pose and the sounds both go by it,
-- so they can't drift apart.
export type Plan = { beats: { Beat }, [string]: any }

export type Move = {
	plan: (use: Using.Use, till: number, shape: Shape) -> Plan,
	pose: (plan: Plan, use: Using.Use, t: number, till: number, shape: Shape, low: Vector3) -> Pose,
}

local Common = {}

Common.HALF = ArmPose.WIDTH / 2
Common.AWAY = Vector3.new(-0.95, -2, -0.7) -- a left hand with nothing to do
Common.AWAY_RIGHT = Vector3.new(0.95, -2, -0.7)
Common.MOUTH = Vector3.new(0.02, -0.5, -0.4) -- just below the view
-- What a fist holds is in front of its end.
Common.FIST = Vector3.new(-0.04, 0.12, -0.06)
Common.FIST_LEFT = Vector3.new(0.04, 0.12, -0.06)

function Common.turned(x: number, y: number, z: number): CFrame
	return CFrame.Angles(0, math.rad(y), 0)
		* CFrame.Angles(math.rad(x), 0, 0)
		* CFrame.Angles(0, 0, math.rad(z))
end

-- Something let go of `since` seconds ago.
function Common.fall(from: CFrame, since: number, push: Vector3): CFrame | false
	if since > 0.6 then
		return false
	end
	return CFrame.new(push * since - Vector3.new(0, 7 * since * since, 0))
		* from
		* CFrame.Angles(2 * since, 0, 3 * since)
end

-- Turned in its own place, `middle` in the item's space.
function Common.about(middle: Vector3, turn: CFrame): CFrame
	return CFrame.new(middle) * turn * CFrame.new(-middle)
end

-- How many equal rounds of about `pace` seconds fit in.
function Common.fit(from: number, till: number, pace: number): number
	return math.max(1, math.floor((till - from) / pace + 0.3))
end

-- How far through one of `count` equal rounds, and which one it is.
function Common.round(t: number, from: number, till: number, count: number): (number, number)
	local at = math.clamp((t - from) / (till - from), 0, 0.99999) * count
	return at % 1, math.floor(at) + 1
end

-- `count` small moves one after the other, each with its own stop. `rest` is
-- the share of each that nothing moves. 0 to `count`.
function Common.notches(t: number, from: number, till: number, count: number, rest: number): number
	local each = (till - from) / count
	local done = 0
	for i = 1, count do
		local start = from + (i - 1) * each
		if t <= start then
			break
		end
		done += Ease.land(t, start + rest * each, start + each * 0.95, 0.5)
	end
	return done
end

-- The left forearm lies across the view, to be treated.
Common.LYING = Vector3.new(0.4, -0.29, -1.27)
local ELBOW = Vector3.new(-0.72, -0.49, -1.09)
local ACROSS: Side = { shoulder = ELBOW - Vector3.new(0.6, 0.62, 0.5), pole = Vector3.new(0.6, 0.62, 0.5) }
-- The other arm comes from further right, or it would cover what it works on.
Common.CLEAR = { shoulder = Vector3.new(1.45, -1.3, -0.45), pole = Vector3.new(0.7, -1, 0.1) } :: Side

-- How it comes there, `t` 0 to 1 from the usual shoulder.
function Common.across(low: Vector3, t: number): Side
	return {
		shoulder = HandPose.LEFT.shoulder:Lerp(ACROSS.shoulder + low, t),
		pole = HandPose.LEFT.pole:Lerp(ACROSS.pole, t),
	}
end

-- A frame on the side that faces the eyes, `back` studs from the hand, with its
-- X across the arm (down in the view), and the same in the middle of the arm.
function Common.forearm(back: number, low: Vector3): (CFrame, CFrame)
	local fore = ArmPose.solve(ACROSS.shoulder, Common.LYING, ACROSS.pole).fore
	local axis = CFrame.new(low) * fore.cframe * CFrame.new(0, 0, back - fore.size.Z / 2)
	return axis * CFrame.new(0, Common.HALF, 0), axis
end

-- What a jolt does `since` seconds after it.
local function ring(since: number): number
	return if since <= 0 or since > 0.5 then 0 else 1.9 * math.sin(30 * since) * math.exp(-17 * since)
end

-- The hands and the head after all jolts so far.
function Common.jolted(beats: { Beat }, t: number): (Vector3, Vector3)
	local hands = Vector3.zero
	for _, beat in beats do
		if beat.kick then
			hands += beat.kick * ring(t - beat.at)
		end
	end
	return hands, Vector3.new(hands.Y * 0.16, -hands.X * 0.1, -hands.X * 0.16)
end

return Common
