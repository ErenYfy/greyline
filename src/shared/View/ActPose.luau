--!strict
-- What others see of someone's arms while they throw, swing, treat a wound or
-- change magazines. Pure maths from the middle between the shoulders, looking
-- along -Z, in studs. The body turns it to where its own chest is.
local Ease = require("../Core/Ease")

type Key = { at: number, hand: Vector3, turn: Vector3 }

-- A hand is nil when it stays where it is, on the gun or at the side.
export type Pose = {
	right: Vector3?,
	left: Vector3?,
	item: CFrame?, -- which way the item in the right hand is turned
	bag: boolean, -- the item stands on the left hand instead
	raps: number?, -- the left hand knocks on the gun: how far it is lifted off, 0 to 1
	elbows: { left: number, right: number }?, -- how far they are lifted out to the sides, in radians
}

local ActPose = {}

ActPose.PULL = 1.1 -- the same as Grenades.PULL
ActPose.THROW = 0.667 -- the same as Grenades.RELEASE / the share at which it leaves

local function along(keys: { Key }, at: number): (Vector3, CFrame)
	local from, to = keys[#keys], keys[#keys]
	for i = 2, #keys do
		if at < keys[i].at then
			from, to = keys[i - 1], keys[i]
			break
		end
	end
	local t = if to.at > from.at then Ease.ramp(at, from.at, to.at) else 1
	local turn = from.turn:Lerp(to.turn, t)
	return from.hand:Lerp(to.hand, t),
		CFrame.Angles(0, math.rad(turn.Y), 0) * CFrame.Angles(math.rad(turn.X), 0, 0) * CFrame.Angles(
			0,
			0,
			math.rad(turn.Z)
		)
end

local PULL: { Key } = {
	{ at = 0, hand = Vector3.new(0.9, -1.2, -0.6), turn = Vector3.zero },
	{ at = 0.45, hand = Vector3.new(0.3, -0.35, -1.2), turn = Vector3.zero },
	{ at = 0.7, hand = Vector3.new(0.35, -0.35, -1.2), turn = Vector3.zero },
	{ at = 1, hand = Vector3.new(1.5, 0.55, 0.35), turn = Vector3.new(30, 0, 0) },
}
local THROW: { Key } = {
	{ at = 0, hand = Vector3.new(1.5, 0.55, 0.35), turn = Vector3.new(30, 0, 0) },
	{ at = 0.16, hand = Vector3.new(1.35, 1, 0.45), turn = Vector3.new(50, 0, 0) },
	{ at = 0.36, hand = Vector3.new(0.75, 0.75, -1.5), turn = Vector3.new(-20, 0, 0) },
	{ at = 0.7, hand = Vector3.new(0.2, -0.5, -1.4), turn = Vector3.new(-60, 0, 0) },
	{ at = 1, hand = Vector3.new(0.7, -0.9, -1), turn = Vector3.new(-60, 0, 0) },
}
local TOSS: { Key } = {
	{ at = 0, hand = Vector3.new(1.5, 0.55, 0.35), turn = Vector3.zero },
	{ at = 0.16, hand = Vector3.new(1.3, -1.2, 0.5), turn = Vector3.zero },
	{ at = 0.36, hand = Vector3.new(0.9, -0.3, -1.5), turn = Vector3.zero },
	{ at = 1, hand = Vector3.new(0.8, -0.9, -1), turn = Vector3.zero },
}
-- They land at 0.42, the same as in first person.
local SWINGS: { [string]: { Key } } = {
	slash = {
		{ at = 0, hand = Vector3.new(1.2, -1, -0.5), turn = Vector3.new(20, 0, 0) },
		{ at = 0.22, hand = Vector3.new(1.7, 0.65, -0.35), turn = Vector3.new(60, -40, -30) },
		{ at = 0.42, hand = Vector3.new(0.6, 0.15, -1.6), turn = Vector3.new(15, 30, -60) },
		{ at = 0.6, hand = Vector3.new(-0.5, -0.45, -1.2), turn = Vector3.new(0, 85, -75) },
		{ at = 1, hand = Vector3.new(0.8, -1, -0.8), turn = Vector3.new(10, 20, 0) },
	},
	-- A hammer on something that rings: it jumps back.
	rap = {
		{ at = 0, hand = Vector3.new(1, -0.55, -0.9), turn = Vector3.new(35, 0, 0) },
		{ at = 0.26, hand = Vector3.new(0.95, 1.4, 0), turn = Vector3.new(110, 0, 0) },
		{ at = 0.42, hand = Vector3.new(0.5, 0.2, -1.6), turn = Vector3.new(2, 0, 0) },
		{ at = 0.54, hand = Vector3.new(0.6, 0.35, -1.45), turn = Vector3.new(26, 0, 0) },
		{ at = 0.66, hand = Vector3.new(0.65, 0.2, -1.4), turn = Vector3.new(20, 0, 0) },
		{ at = 1, hand = Vector3.new(1, -0.55, -0.9), turn = Vector3.new(35, 0, 0) },
	},
	stab = {
		{ at = 0, hand = Vector3.new(1.2, -1, -0.5), turn = Vector3.new(10, 0, 0) },
		{ at = 0.28, hand = Vector3.new(1.3, -0.2, 0.2), turn = Vector3.new(5, 0, 0) },
		{ at = 0.42, hand = Vector3.new(0.4, 0.1, -1.7), turn = Vector3.new(0, 0, 0) },
		{ at = 0.56, hand = Vector3.new(0.45, 0.05, -1.6), turn = Vector3.new(0, 0, 0) },
		{ at = 1, hand = Vector3.new(1, -1, -0.7), turn = Vector3.new(0, 0, 0) },
	},
	chop = {
		{ at = 0, hand = Vector3.new(1.2, -1, -0.5), turn = Vector3.new(30, 0, 0) },
		{ at = 0.28, hand = Vector3.new(0.95, 1.4, 0), turn = Vector3.new(110, 0, 0) },
		{ at = 0.42, hand = Vector3.new(0.5, 0.2, -1.6), turn = Vector3.new(5, 0, 0) },
		{ at = 0.6, hand = Vector3.new(0.4, -0.7, -1.3), turn = Vector3.new(-35, 0, 0) },
		{ at = 1, hand = Vector3.new(1, -1, -0.7), turn = Vector3.new(0, 0, 0) },
	},
}

-- From the pocket to behind the shoulder. Stays there until it's thrown.
function ActPose.pull(now: number): Pose
	local t = math.min(1, now / ActPose.PULL)
	local right, turn = along(PULL, t)
	local left = if t < 0.75 then along(PULL, math.min(t, 0.5)) + Vector3.new(-0.35, 0, 0) else nil
	return { right = right, left = left, item = turn, bag = false }
end

function ActPose.throw(now: number, toss: boolean): Pose
	local t = math.min(1, now / ActPose.THROW)
	local right, turn = along(if toss then TOSS else THROW, t)
	-- Out of the hand after the release.
	return { right = right, left = nil, item = if t < 0.36 then turn else nil, bag = false }
end

-- `grip` is how far ahead of the right hand the left one holds a long tool.
function ActPose.swing(move: string, progress: number, grip: number?): Pose
	local right, turn = along(SWINGS[move], math.min(1, progress))
	if grip then
		-- Closer to the middle, where both arms reach.
		right *= Vector3.new(0.5, 0.85, 1)
	end
	return {
		right = right,
		left = if grip then right + turn.LookVector * grip else nil,
		item = turn,
		bag = false,
	}
end

-- The left forearm in front of the chest while the right hand works on it.
local ARM = Vector3.new(0.45, -0.4, -1.3)
local MOUTH = Vector3.new(0.12, 0.62, -0.95)

-- What the right hand does there, by the kind of move.
local WORK: { [string]: (now: number) -> Vector3 } = {
	wrap = function(now)
		local around = now * 2 * math.pi / 1.1
		return Vector3.new(0.15, -0.35 + 0.28 * math.sin(around), -1.25 + 0.25 * math.cos(around))
	end,
	strap = function(now)
		local around = now * 2 * math.pi / 0.9
		return Vector3.new(0.12 + 0.08 * math.cos(around), -0.12, -1.25 + 0.08 * math.sin(around))
	end,
	splint = function(now)
		return Vector3.new(0.2 + 0.2 * math.sin(now * 4), -0.14 + 0.06 * math.cos(now * 8), -1.25)
	end,
	sew = function(now)
		local up = 0.5 - 0.5 * math.cos(now * 2 * math.pi / 1.15)
		return Vector3.new(0.15 + 0.1 * up, -0.14 + 0.25 * up, -1.22)
	end,
	inject = function(now)
		return Vector3.new(0.8, 0, -1.1):Lerp(Vector3.new(0.2, -0.2, -1.3), Ease.ramp(now, 0.4, 0.6))
	end,
}

function ActPose.use(move: string, now: number): Pose
	local work = WORK[move]
	if work then
		local around = if move == "wrap" then now * 2 * math.pi / 1.1 else 0
		return {
			right = work(now),
			left = ARM,
			item = CFrame.Angles(around, 0, math.rad(if move == "inject" then 60 else 90)),
			bag = false,
		}
	elseif move == "taste" then
		-- The other hand opens it first.
		local bite = Ease.window((now - 0.9) % 1.5, 0.15, 0.5, 0.9, 1.3) * Ease.ramp(now, 0.9, 1)
		local right = Vector3.new(0.4, -0.35, -1.2)
		local open = 1 - Ease.ramp(now, 0.8, 1.2)
		return {
			right = right:Lerp(MOUTH, bite),
			left = Vector3.new(-0.7, -1, -0.8):Lerp(right + Vector3.new(-0.3, 0.2, 0), open),
			item = CFrame.Angles(math.rad(8 + 60 * bite), 0, 0),
			bag = false,
		}
	elseif move == "set" then
		-- Held low in front with both hands, then worked on.
		local press = 0.06 * math.sin(now * 8) * Ease.ramp(now, 1.4, 1.7)
		local down = Vector3.new(0, 0.35 * (1 - Ease.ramp(now, 0.3, 0.9)), 0)
		return {
			right = Vector3.new(0.35, -0.85 + press, -1.15) + down,
			left = Vector3.new(-0.05, -0.95, -1.2) + down,
			item = CFrame.identity,
			bag = true,
		}
	elseif move == "photo" then
		local up = Ease.ramp(now, 0, 0.5)
		return {
			right = Vector3.new(0.5, -0.5, -1):Lerp(Vector3.new(0.22, 0.6, -1.05), up),
			left = Vector3.new(-0.5, -0.5, -1):Lerp(Vector3.new(-0.2, 0.58, -1.05), up),
			item = CFrame.identity,
			bag = false,
		}
	end
	-- Out of the bag or the pack on the left hand, and to the wound or the mouth.
	local round = if move == "share" then 1.5 else 1.3
	local reach = Ease.window(now % round, 0.1, 0.4, 0.5, 0.8)
	local eat = if move == "share" then Ease.window(now % round, 0.6, 0.95, 1.05, 1.4) else 0
	return {
		right = Vector3.new(0.9, -0.5, -1):Lerp(Vector3.new(0.05, -0.43, -1.2), reach):Lerp(MOUTH, eat),
		left = Vector3.new(0, -0.68, -1),
		item = CFrame.Angles(0, if move == "share" then 0 else math.pi, 0),
		bag = true,
	}
end

-- Hands in the air: up fast, then shaking a little.
function ActPose.yield(now: number): Pose
	local up = Ease.ramp(now, 0, 0.35)
	local shake = 0.04 * math.sin(now * 17)
	local function hand(side: number): Vector3
		return Vector3.new(0.9 * side, -0.6, -1):Lerp(Vector3.new(1.25 * side, 1.15 + shake, -0.45), up)
	end
	return { right = hand(1), left = hand(-1), item = nil, bag = false }
end

ActPose.SIGNAL = 1.8 -- seconds
ActPose.POINT = 1.1 -- the same for a hand that only points

export type Signal = "wave" | "radio" | "point" | "knock"
local LIFTS = 0.16 -- seconds the hand needs to come off the gun for the next knock

-- The free hand waves the others on, holds the radio on the shoulder, or knocks on
-- the gun at these seconds (`beats`, Cues.knocks).
function ActPose.signal(what: Signal, now: number, beats: { number }?): Pose?
	if what == "knock" then
		local list: { number } = beats or {}
		local last = list[#list]
		if last == nil or now >= last + 0.3 then
			return nil
		end
		local off = 1
		for _, beat in list do
			off = math.min(off, math.abs(now - beat) / LIFTS)
		end
		return { right = nil, left = nil, item = nil, bag = false, raps = Ease.smooth(off) }
	end
	if now >= (if what == "point" then ActPose.POINT else ActPose.SIGNAL) then
		return nil
	end
	local left = Vector3.new(-0.75, 0.05, -0.75)
	if what == "point" then
		-- At them, but high and beside the gun, or nobody could tell it from aiming.
		local jab = math.sin(math.clamp(now / 0.5, 0, 1) * math.pi) * 0.15
		left = Vector3.new(-1.45, 0.85 + jab, -1.25 - jab)
	elseif what == "wave" then
		-- From behind the head to far ahead, twice.
		local swing = 0.5 - 0.5 * math.cos(now / ActPose.SIGNAL * 4 * math.pi)
		left = Vector3.new(-1.35, 1.35, 0.1):Lerp(Vector3.new(-0.9, 0.75, -1.5), swing)
	end
	return { right = nil, left = left, item = nil, bag = false }
end

-- Where magazines come from.
ActPose.VEST = Vector3.new(-0.35, -0.75, -0.75)

-- Pulls a point in until the arm reaches it.
function ActPose.within(shoulder: Vector3, arm: number, point: Vector3): Vector3
	local away = point - shoulder
	local far = arm * 0.98
	return if away.Magnitude > far then shoulder + away.Unit * far else point
end

return ActPose
