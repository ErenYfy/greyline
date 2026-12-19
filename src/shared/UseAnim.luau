--!strict
-- Item-use animations (meds, food, drink): which animation and hand prop an
-- item uses, the timing curves that stretch every animation over exactly the
-- server-approved use time, the cancel rules, and the hand and joint poses.
-- Pure module (no Roblox API): poses are plain numbers that the clients turn
-- into CFrames (UseAnims.luau), so Lune tests cover all of it.
--
-- Timeline of one use lasting `duration` seconds:
--   [0, raise)                  the gun drops away and the hands come up with the item
--   [raise, duration - lower)   the working motion (wraps, pulls, bites...), a whole
--                               number of cycles so it ends where it started
--   [duration - lower, duration] the hands go down and the gun comes back
-- A cancel drops the hands from wherever they are over CANCEL_DROP seconds.

local Types = require("./Types")

export type Kind =
	"bandage"
	| "tourniquet"
	| "splint"
	| "injector"
	| "pills"
	| "medkit"
	| "surgery"
	| "eat"
	| "drink"

export type Prop =
	"bandageRoll"
	| "tourniquetStrap"
	| "splintBoard"
	| "injectorPen"
	| "pillBottle"
	| "medkitBox"
	| "surgeryKit"
	| "can"
	| "bottle"
	| "carton"
	| "ration"
	| "bar"

-- Camera-space hand target (studs: +x right, +y up, -z forward) plus a roll
-- of the hand about the forearm and a tilt of the hand up/down (radians).
export type Hand = { x: number, y: number, z: number, roll: number, tilt: number }

-- `presence` 0-1: how far the hands are up (0 = out of view, gun in hands).
export type Pose = { presence: number, right: Hand, left: Hand }

-- Third person: Motor6D.Transform angles (radians about X, Y, Z) per joint.
export type Angles = { x: number, y: number, z: number }
export type BodyPose = {
	rightShoulder: Angles,
	rightElbow: Angles,
	leftShoulder: Angles,
	leftElbow: Angles,
}

-- Things the player can do while using an item.
export type CancelEvent = "cancelKey" | "sameQuickKey" | "fire" | "sprint" | "aim" | "walk" | "crouch"

local UseAnim = {}

UseAnim.KINDS = table.freeze({
	"bandage",
	"tourniquet",
	"splint",
	"injector",
	"pills",
	"medkit",
	"surgery",
	"eat",
	"drink",
} :: { Kind })

UseAnim.PROPS = table.freeze({
	"bandageRoll",
	"tourniquetStrap",
	"splintBoard",
	"injectorPen",
	"pillBottle",
	"medkitBox",
	"surgeryKit",
	"can",
	"bottle",
	"carton",
	"ration",
	"bar",
} :: { Prop })

UseAnim.RAISE = 0.3 -- seconds to bring the item up (at most)
UseAnim.LOWER = 0.3 -- seconds to put it away at the end (at most)
UseAnim.CANCEL_DROP = 0.25 -- seconds for the hands to drop after a cancel
-- How early the server may run the finishing callback (timer jitter).
UseAnim.FINISH_TOLERANCE = 0.05

-- Firing or sprinting stops the use (design breakdown, section 15), as do the
-- cancel key and pressing the quick slot that started it again. Walking
-- (slowed), aiming and changing stance don't.
local CANCELS: { [CancelEvent]: boolean } = {
	cancelKey = true,
	sameQuickKey = true,
	fire = true,
	sprint = true,
	aim = false,
	walk = false,
	crouch = false,
}

-- Items whose med kind doesn't say how they're applied.
local ANIM_BY_ID: { [string]: Kind } = {
	gauze_clotweave = "bandage", -- haemostatic gauze is packed and wrapped, not tightened
	painkiller_numbra = "injector",
}

local ANIM_BY_MED: { [Types.MedKind]: Kind } = {
	bandage = "bandage",
	tourniquet = "tourniquet",
	splint = "splint",
	painkiller = "pills",
	medkit = "medkit",
	surgery = "surgery",
}

local PROP_BY_ID: { [string]: Prop } = {
	ration_can = "can",
	stew_can = "can",
	sprats_tin = "can",
	crackers = "ration",
	ration_frp2 = "ration",
	energy_bar = "bar",
	chocolate_bar = "bar",
	water_bottle = "bottle",
	juice_carton = "carton",
	energy_voltra = "can",
	coffee_can = "can",
}

local PROP_BY_KIND: { [Kind]: Prop } = {
	bandage = "bandageRoll",
	tourniquet = "tourniquetStrap",
	splint = "splintBoard",
	injector = "injectorPen",
	pills = "pillBottle",
	medkit = "medkitBox",
	surgery = "surgeryKit",
	eat = "ration",
	drink = "bottle",
}

-- Which hand holds the prop.
UseAnim.PROP_HAND = table.freeze({
	bandage = "right",
	tourniquet = "left",
	splint = "left",
	injector = "right",
	pills = "left",
	medkit = "left",
	surgery = "left",
	eat = "right",
	drink = "right",
} :: { [Kind]: "right" | "left" })

-- Seconds per working cycle (one wrap, pull, bite...); the count is rounded
-- so a whole number of cycles fills the working time.
local PERIOD: { [Kind]: number } = {
	bandage = 0.8,
	tourniquet = 0.9,
	splint = 0.8,
	injector = math.huge, -- one stab, however long it takes
	pills = 0.25, -- shakes
	medkit = 1.4,
	surgery = 0.7,
	eat = 1.3,
	drink = 0.6, -- gulps
}

-- Share of the working time the repeated motion takes (the rest is a lead-in
-- or a finishing move of its own).
local CYCLE_SHARE: { [Kind]: number } = {
	bandage = 1,
	tourniquet = 0.75, -- then the windlass twist
	splint = 0.7, -- after pressing the board on
	injector = 1,
	pills = 0.4, -- then to the mouth
	medkit = 1,
	surgery = 1,
	eat = 1,
	drink = 0.65, -- between lifting and lowering the bottle
}

local KIND_SET: { [string]: boolean } = {}
for _, k in UseAnim.KINDS do
	KIND_SET[k] = true
end
local PROP_SET: { [string]: boolean } = {}
for _, p in UseAnim.PROPS do
	PROP_SET[p] = true
end

function UseAnim.isKind(value: unknown): boolean
	return type(value) == "string" and KIND_SET[value] == true
end

function UseAnim.isProp(value: unknown): boolean
	return type(value) == "string" and PROP_SET[value] == true
end

-- Item -> animation ------------------------------------------------------------

function UseAnim.kindFor(def: Types.ItemDef): Kind?
	local override = ANIM_BY_ID[def.id]
	if override ~= nil then
		return override
	end
	local med = def.med
	if med ~= nil then
		return ANIM_BY_MED[med.kind]
	end
	if def.category == "Food" then
		return "eat"
	elseif def.category == "Drink" then
		return "drink"
	end
	return nil
end

function UseAnim.propFor(def: Types.ItemDef): Prop?
	local kind = UseAnim.kindFor(def)
	if kind == nil then
		return nil
	end
	return PROP_BY_ID[def.id] or PROP_BY_KIND[kind]
end

-- Cancel rules -------------------------------------------------------------------

function UseAnim.cancels(event: CancelEvent): boolean
	return CANCELS[event] == true
end

-- Whether the server applies the item: the full duration passed and the use
-- wasn't cancelled.
function UseAnim.completes(elapsed: number, duration: number, cancelled: boolean): boolean
	return not cancelled and elapsed >= duration - UseAnim.FINISH_TOLERANCE
end

-- Whether a cancel still means anything (once the time is up, the item is used).
function UseAnim.canCancel(elapsed: number, duration: number): boolean
	return elapsed < duration
end

-- Timing ------------------------------------------------------------------------

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

-- Smoothstep.
function UseAnim.ease(t: number): number
	local x = clamp01(t)
	return x * x * (3 - 2 * x)
end

-- Seconds to raise and to lower: at most RAISE / LOWER, and each at most a
-- fifth of very short uses.
function UseAnim.phases(duration: number): (number, number)
	local d = math.max(duration, 0)
	return math.min(UseAnim.RAISE, d * 0.2), math.min(UseAnim.LOWER, d * 0.2)
end

-- Fraction of the whole use done (the HUD bar).
function UseAnim.progress(elapsed: number, duration: number): number
	if duration <= 0 then
		return 1
	end
	return clamp01(elapsed / duration)
end

-- Fraction through the working part (0 while raising, 1 once lowering).
function UseAnim.active(elapsed: number, duration: number): number
	local raise, lower = UseAnim.phases(duration)
	local work = duration - raise - lower
	if work <= 0 then
		return if elapsed >= duration then 1 else 0
	end
	return clamp01((elapsed - raise) / work)
end

local function basePresence(elapsed: number, duration: number): number
	local raise, lower = UseAnim.phases(duration)
	if elapsed <= 0 or elapsed >= duration then
		return 0
	elseif elapsed < raise then
		return elapsed / raise
	elseif elapsed > duration - lower then
		return (duration - elapsed) / lower
	end
	return 1
end

-- How far up the hands are (0-1, linear; ease it for motion). After a cancel
-- at `cancelledAt` seconds the hands drop from where they were.
function UseAnim.presence(elapsed: number, duration: number, cancelledAt: number?): number
	local base = basePresence(elapsed, duration)
	if cancelledAt ~= nil and elapsed >= cancelledAt then
		local from = basePresence(cancelledAt, duration)
		return math.max(0, math.min(base, from - (elapsed - cancelledAt) / UseAnim.CANCEL_DROP))
	end
	return base
end

-- Whether the animation has nothing left to show.
function UseAnim.finished(elapsed: number, duration: number, cancelledAt: number?): boolean
	if elapsed >= duration then
		return true
	end
	return cancelledAt ~= nil
		and elapsed > cancelledAt
		and UseAnim.presence(elapsed, duration, cancelledAt) <= 0
end

-- How far the gun is lowered (0-1): out of the way by the time the hands are
-- half up, back only once they're half down.
function UseAnim.gunLowered(presence: number): number
	return UseAnim.ease(presence * 2)
end

-- Whole number of working cycles for this kind and use time (at least 1).
function UseAnim.cycles(kind: Kind, duration: number): number
	local raise, lower = UseAnim.phases(duration)
	local work = math.max(0, duration - raise - lower) * CYCLE_SHARE[kind]
	local period = PERIOD[kind]
	if period == math.huge then
		return 1
	end
	return math.max(1, math.floor(work / period + 0.5))
end

-- Poses ---------------------------------------------------------------------------

local TAU = 2 * math.pi

local function hand(x: number, y: number, z: number, roll: number?, tilt: number?): Hand
	return { x = x, y = y, z = z, roll = roll or 0, tilt = tilt or 0 }
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function mix(a: Hand, b: Hand, t: number): Hand
	return {
		x = lerp(a.x, b.x, t),
		y = lerp(a.y, b.y, t),
		z = lerp(a.z, b.z, t),
		roll = lerp(a.roll, b.roll, t),
		tilt = lerp(a.tilt, b.tilt, t),
	}
end

-- Where the hands start from and drop to: below the view.
UseAnim.HIDDEN_RIGHT = hand(0.45, -1.55, -0.6)
UseAnim.HIDDEN_LEFT = hand(-0.45, -1.55, -0.6)
local MOUTH = hand(0.02, -0.3, -0.5, 0, 0.6)

-- Cycle fraction 0-1 within cycle `phase` (phase = active * cycles).
local function cycleFraction(phase: number, cycles: number): number
	if phase >= cycles then
		return 0 -- the last cycle ends where the first started
	end
	return phase % 1
end

-- 0 -> 1 -> 0 over one cycle, smooth at both ends.
local function bump(f: number): number
	return (1 - math.cos(TAU * f)) / 2
end

-- Sub-range of the working part: 0-1 across [a, b] of `t`.
local function span(t: number, a: number, b: number): number
	return clamp01((t - a) / (b - a))
end

-- Hands at full presence, `t` = UseAnim.active, `n` = UseAnim.cycles.
local function workingPose(kind: Kind, t: number, n: number): (Hand, Hand)
	if kind == "bandage" then
		-- Right hand winds the roll around the left forearm.
		local f = cycleFraction(t * n, n)
		local a = TAU * f
		local left = hand(-0.14, -0.62, -1.0, 1.2, 0)
		local right =
			hand(-0.04 + 0.18 * math.cos(a), -0.58 + 0.13 * math.sin(a), -0.98 + 0.06 * math.sin(a), a * 0.25)
		return right, left
	elseif kind == "tourniquet" then
		-- Pull the strap tight a few times (fast pull, slow return), then twist the windlass.
		local share = CYCLE_SHARE.tourniquet
		local f = cycleFraction(math.min(t / share, 1) * n, n)
		local pull = if f < 0.35 then UseAnim.ease(f / 0.35) else 1 - UseAnim.ease((f - 0.35) / 0.65)
		local twist = span(t, share, 1)
		local left = hand(-0.16, -0.63, -1.0, 0.9, 0)
		local right =
			hand(0.04 + 0.3 * pull, -0.58 + 0.08 * pull, -0.98 + 0.12 * pull, math.sin(math.pi * twist) * 2.4)
		return right, left
	elseif kind == "splint" then
		-- Press the board on, then strap it with the right hand.
		local share = CYCLE_SHARE.splint
		local press = UseAnim.ease(span(t, 0, 1 - share))
		local f = cycleFraction(span(t, 1 - share, 1) * n, n)
		local a = TAU * f
		local left = hand(-0.22, -0.52 - 0.18 * press, -1.0, 0, -0.2 * press)
		local wrap = if t < 1 - share then 0 else 1
		local right = hand(
			0.18 + wrap * 0.14 * math.cos(a) - wrap * 0.14,
			-0.52 - 0.16 * press + wrap * 0.11 * math.sin(a),
			-1.0 + wrap * 0.05 * math.sin(a),
			a * 0.2
		)
		return right, left
	elseif kind == "injector" then
		-- Uncap and raise, hold, stab down into the thigh, hold, withdraw.
		local raise = UseAnim.ease(span(t, 0, 0.35))
		local stab = UseAnim.ease(span(t, 0.5, 0.6))
		local back = UseAnim.ease(span(t, 0.85, 1))
		local rest = hand(0.2, -0.6, -0.95, 0, 0)
		local up = hand(0.16, -0.36, -0.85, 0, -0.9)
		local down = hand(0.08, -0.9, -0.78, 0, -1.3)
		local right = mix(mix(mix(rest, up, raise), down, stab), rest, back)
		local hold = span(t, 0.6, 0.85)
		right.y += if hold > 0 and hold < 1 then 0.01 * math.sin(TAU * 6 * hold) else 0
		local left = hand(-0.26, -0.82, -0.9, 0.4, 0)
		return right, left
	elseif kind == "pills" then
		-- Shake pills out of the bottle into the right hand, then to the mouth.
		local share = CYCLE_SHARE.pills
		local f = cycleFraction(math.min(t / share, 1) * n, n)
		local shake = if t < share then 0.03 * math.sin(TAU * f) else 0
		local left = hand(-0.14, -0.58 + shake, -0.95, 0.3, 0.4)
		local toMouth = UseAnim.ease(span(t, share, 0.75)) * (1 - UseAnim.ease(span(t, 0.8, 1)))
		local right = mix(hand(0.02, -0.66, -0.92, -0.6, 0), MOUTH, toMouth)
		return right, left
	elseif kind == "medkit" then
		-- Left hand holds the open kit; right takes something out and presses it on.
		local f = cycleFraction(t * n, n)
		local s = bump(f)
		local box = hand(0.0, -0.66, -0.95, 0, -0.4)
		local apply = hand(0.36, -0.5, -0.82, 0.5, 0)
		local right = mix(box, apply, s)
		right.z += 0.03 * math.sin(TAU * 4 * f) * s
		local left = hand(-0.14, -0.72, -0.95, 0, 0)
		return right, left
	elseif kind == "surgery" then
		-- Small precise stitching arcs above the open kit.
		local f = cycleFraction(t * n, n)
		local a = TAU * f
		local right = hand(
			0.14 + 0.06 * math.sin(a),
			-0.6 + 0.05 * bump(f),
			-0.9 + 0.03 * math.cos(a),
			0.5 * math.sin(a)
		)
		local left = hand(-0.14, -0.72, -0.95, 0, 0)
		return right, left
	elseif kind == "eat" then
		-- Bites: lift to the mouth and back.
		local f = cycleFraction(t * n, n)
		local right = mix(hand(0.14, -0.62, -0.9, 0, 0), MOUTH, bump(f))
		local left = hand(-0.22, -0.72, -0.9, 0.3, 0)
		return right, left
	end
	-- drink: lift the bottle, tip it up while gulping, lower it.
	local share = CYCLE_SHARE.drink
	local lead = (1 - share) / 2
	local lift = UseAnim.ease(span(t, 0, lead)) * (1 - UseAnim.ease(span(t, 1 - lead, 1)))
	local f = cycleFraction(span(t, lead, 1 - lead) * n, n)
	local gulp = if t > lead and t < 1 - lead then 0.015 * math.sin(TAU * f) else 0
	local tip = UseAnim.ease(span(t, lead, 1 - lead))
	local rest = hand(0.14, -0.62, -0.9, 0, 0)
	local right = mix(rest, MOUTH, lift)
	right.y += gulp
	right.tilt += lift * (0.4 + 0.7 * tip)
	local left = hand(-0.24, -0.74, -0.9, 0.3, 0)
	return right, left
end

-- First-person hands for this kind at `elapsed` seconds into a use of
-- `duration` seconds (cancelled at `cancelledAt`, if it was).
function UseAnim.pose(kind: Kind, elapsed: number, duration: number, cancelledAt: number?): Pose
	-- After a cancel the motion freezes where it was while the hands drop.
	local at = if cancelledAt ~= nil then math.min(elapsed, cancelledAt) else elapsed
	local t = UseAnim.active(at, duration)
	local n = UseAnim.cycles(kind, duration)
	local right, left = workingPose(kind, t, n)
	local presence = UseAnim.presence(elapsed, duration, cancelledAt)
	local e = UseAnim.ease(presence)
	return {
		presence = presence,
		right = mix(UseAnim.HIDDEN_RIGHT, right, e),
		left = mix(UseAnim.HIDDEN_LEFT, left, e),
	}
end

-- Third person: shoulder and elbow angles from the same hand targets, so the
-- motion others see follows the first-person one (raised to the mouth,
-- reaching across, winding...).
local function armAngles(h: Hand, side: number, presence: number): (Angles, Angles)
	-- 0 = hands low at the belt, 1 = at the mouth.
	local lift = clamp01((h.y + 0.8) / 0.5)
	local reach = clamp01((-h.z - 0.45) / 0.6)
	local p = UseAnim.ease(presence)
	-- Across the body: hand x is camera space (+x right); side = 1 right arm, -1 left.
	local inward = clamp01(0.4 - side * h.x)
	local shoulder = {
		x = p * (0.5 + 0.55 * lift + 0.25 * reach),
		y = 0,
		z = p * -side * (0.15 + 0.45 * inward),
	}
	local elbow = {
		x = p * (0.7 + 1.3 * lift),
		y = p * side * 0.2 * h.roll,
		z = 0,
	}
	return shoulder, elbow
end

function UseAnim.bodyPose(kind: Kind, elapsed: number, duration: number, cancelledAt: number?): BodyPose
	local pose = UseAnim.pose(kind, elapsed, duration, cancelledAt)
	local rs, re = armAngles(pose.right, 1, pose.presence)
	local ls, le = armAngles(pose.left, -1, pose.presence)
	return { rightShoulder = rs, rightElbow = re, leftShoulder = ls, leftElbow = le }
end

return UseAnim
