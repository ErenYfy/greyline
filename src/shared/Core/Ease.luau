--!strict
-- Small curve helpers shared by every animation.
local Ease = {}

function Ease.clamp01(t: number): number
	return math.clamp(t, 0, 1)
end

-- Slow start, slow end.
function Ease.smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function Ease.outCubic(t: number): number
	t = 1 - math.clamp(t, 0, 1)
	return 1 - t * t * t
end

-- Used by hits with a blade (View/Contact), which comes with the draft PR on fights.
function Ease.inQuad(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t
end

-- 0 before `from`, 1 after `to`.
function Ease.ramp(t: number, from: number, to: number): number
	return Ease.smooth((t - from) / (to - from))
end

-- Like `ramp`, but with weight: it sets off slowly, arrives with speed, goes a
-- little too far and settles. `give` is how hard it arrives; 0 stops dead.
local BOUNCE, STILL = 24, 13 -- radians per second it swings with, and how soon that dies down
function Ease.land(t: number, from: number, to: number, give: number?): number
	local length = to - from
	local speed = give or 0.7
	local u = (t - from) / length
	if u <= 0 then
		return 0
	elseif u < 1 then
		return u * u * (3 - 2 * u) + speed * u * u * (u - 1)
	end
	local since = t - to
	return 1 + speed / length / BOUNCE * math.sin(BOUNCE * since) * math.exp(-STILL * since)
end

-- From `a` to `b`, setting off with one speed and arriving with another, both
-- as the way they would go in the whole time.
function Ease.hermite(a: Vector3, leaves: Vector3, b: Vector3, comes: Vector3, t: number): Vector3
	local tt = t * t
	local ttt = tt * t
	return a * (2 * ttt - 3 * tt + 1)
		+ leaves * (ttt - 2 * tt + t)
		+ b * (3 * tt - 2 * ttt)
		+ comes * (ttt - tt)
end

-- 0 outside, 1 between b and c, ramps on both sides.
function Ease.window(t: number, a: number, b: number, c: number, d: number): number
	return Ease.ramp(t, a, b) * (1 - Ease.ramp(t, c, d))
end

-- Follows a list of points in time, smoothly in between.
function Ease.along(t: number, points: { { at: number, share: number } }): number
	local last = points[1]
	for _, point in points do
		if t < point.at then
			return last.share + (point.share - last.share) * Ease.ramp(t, last.at, point.at)
		end
		last = point
	end
	return last.share
end

function Ease.lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Moves a value toward its goal at a fixed pace (units per second).
function Ease.approach(value: number, goal: number, step: number): number
	if value < goal then
		return math.min(goal, value + step)
	end
	return math.max(goal, value - step)
end

return Ease
