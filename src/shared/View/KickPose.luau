--!strict
-- The left leg that kicks a door: knee up, the sole flat against it, and down
-- again. In first person seen from the eyes with the view level, for others seen
-- from the middle of the body.
local ArmPose = require("./ArmPose")
local Ease = require("../Core/Ease")

export type Head = { ahead: number, down: number, pitch: number, roll: number } -- studs, radians
export type Body = { much: number, sole: Vector3, toes: number, tip: number }

type Key = { at: number, foot: Vector3 }

local KickPose = {}

KickPose.TIME = 0.95 -- seconds until both hands and both feet are back
KickPose.LANDS = 0.34

local NEAR, FAR = 1.7, 3 -- studs from the eyes the sole can land at
local HIP = Vector3.new(-0.42, -2.75, 0.15)
local THIGH, SHIN = 1.55, 1.62
local WIDE = 0.62

-- `far` is how far in front of the eyes the door is.
local function foot(t: number, keys: { Key }): Vector3
	local last = keys[1]
	for _, now in keys do
		if t < now.at then
			return last.foot:Lerp(now.foot, Ease.ramp(t, last.at, now.at))
		end
		last = now
	end
	return last.foot
end

-- The shin and the boot, or nil while they are under the view.
function KickPose.leg(t: number, far: number): ArmPose.Block?
	if t < 0.04 or t > 0.82 then
		return nil
	end
	local lands = KickPose.LANDS
	local deep = math.clamp(far, NEAR, FAR)
	local sole = foot(t, {
		{ at = 0, foot = Vector3.new(-0.4, -4.2, -0.3) },
		{ at = 0.17, foot = Vector3.new(-0.15, -2.1, -1.2) },
		{ at = lands, foot = Vector3.new(0.12, -0.98, -deep) },
		{ at = lands + 0.09, foot = Vector3.new(0.12, -1.02, -deep) },
		{ at = 0.6, foot = Vector3.new(-0.25, -2.7, -1.2) },
		{ at = 0.82, foot = Vector3.new(-0.4, -4.2, -0.3) },
	})
	local way = sole - HIP
	local long = math.min(way.Magnitude, THIGH + SHIN - 0.02)
	local straight = way.Unit
	-- The knee bends up and a little out.
	local out = Vector3.new(-0.25, 1, 0)
	out = (out - straight * out:Dot(straight)).Unit
	local along = (THIGH ^ 2 - SHIN ^ 2 + long ^ 2) / (2 * long)
	local knee = HIP + straight * along + out * math.sqrt(math.max(0, THIGH ^ 2 - along ^ 2))
	return {
		cframe = CFrame.lookAt((knee + sole) / 2, sole, out),
		size = Vector3.new(WIDE, WIDE, (sole - knee).Magnitude),
	}
end

-- The view leans back for it, goes in with the leg and is stopped by the door.
function KickPose.head(t: number): Head
	local lands = KickPose.LANDS
	local back = Ease.window(t, 0, 0.18, 0.2, lands)
	local into = Ease.window(t, 0.2, lands, lands + 0.06, 0.75)
	local since = t - lands
	local jolt = if since > 0 then math.sin(since * 42) * math.exp(-since / 0.07) else 0
	return {
		ahead = -0.12 * back + 0.4 * into,
		down = 0.1 * into,
		pitch = math.rad(2.2 * back - 2.6 * into - 2.4 * jolt),
		roll = math.rad(2.2 * into + 1.2 * jolt),
	}
end

-- How far the hands have let the gun sink for it, 0 to 1.
function KickPose.gun(t: number): number
	return Ease.window(t, 0, 0.2, 0.5, KickPose.TIME)
end

-- For others: where the left sole is, and how far the chest leans back.
function KickPose.body(t: number): Body
	local lands = KickPose.LANDS
	return {
		much = Ease.window(t, 0, 0.14, 0.62, 0.9),
		sole = foot(t, {
			{ at = 0, foot = Vector3.new(-0.5, -3, 0.1) },
			{ at = 0.17, foot = Vector3.new(-0.45, -1.95, -0.75) },
			{ at = lands, foot = Vector3.new(-0.3, -1.15, -2) },
			{ at = lands + 0.09, foot = Vector3.new(-0.3, -1.2, -2) },
			{ at = 0.62, foot = Vector3.new(-0.45, -2.2, -0.8) },
			{ at = 0.9, foot = Vector3.new(-0.5, -3, -0.2) },
		}),
		toes = math.rad(80) * Ease.window(t, 0.05, 0.2, 0.5, 0.85),
		tip = 0.32 * Ease.window(t, 0.08, lands, lands + 0.1, 0.8),
	}
end

return KickPose
