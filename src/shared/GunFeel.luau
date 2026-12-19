--!strict
-- Pure helper math for the first-person weapon feel (client). No Roblox types,
-- so the curves are tested under Lune. The gameplay numbers (kick, sway
-- amplitude, ADS time) come from Recoil.luau; this module only shapes them over
-- time.

local GunFeel = {}

GunFeel.HIP_FOV = 74
-- Recoil kick that settles back is capped so held fire can't run away; a
-- quarter of every kick stays as permanent muzzle climb the player pulls down.
GunFeel.MAX_SETTLING_PITCH = 6
GunFeel.MAX_SETTLING_YAW = 3
GunFeel.CLIMB_FRACTION = 0.25

-- Mouse sensitivity multiplier so the view turns the same on screen at any
-- zoom: the ratio of the half-angle tangents (1 at hip FOV).
function GunFeel.sensitivity(fov: number, hipFov: number): number
	local hip = math.tan(math.rad(hipFov) / 2)
	if hip <= 0 then
		return 1
	end
	return math.clamp(math.tan(math.rad(fov) / 2) / hip, 0.05, 1)
end

-- Exponential smoothing that covers ~95% of the way to `target` in `time` seconds.
function GunFeel.approach(current: number, target: number, dt: number, time: number): number
	if time <= 0 then
		return target
	end
	local k = 1 - math.exp(-3 * dt / time)
	return current + (target - current) * k
end

-- Linear step towards `target` at `rate` per second (no overshoot).
function GunFeel.moveTowards(current: number, target: number, maxStep: number): number
	if math.abs(target - current) <= maxStep then
		return target
	end
	return current + math.sign(target - current) * maxStep
end

-- Settle a recoil offset back to zero. `rate` is degrees per second at minimum;
-- big offsets settle a bit faster so the view never feels stuck.
function GunFeel.settle(value: number, rate: number, dt: number): number
	local step = math.max(rate * dt, math.abs(value) * math.min(1, dt * 6))
	return GunFeel.moveTowards(value, 0, step)
end

-- Split one shot's kick into the part that settles back and the part that
-- stays. Returns (newSettling, permanent) where newSettling is capped.
function GunFeel.addKick(settling: number, kick: number, cap: number): (number, number)
	local settles = kick * (1 - GunFeel.CLIMB_FRACTION)
	local permanent = kick * GunFeel.CLIMB_FRACTION
	return math.clamp(settling + settles, -cap, cap), permanent
end

-- Index of this shot inside the current burst (1 = first shot). A pause longer
-- than about two shot intervals starts a new burst.
function GunFeel.burstIndex(previous: number, sinceLast: number, secondsPerShot: number): number
	if sinceLast > secondsPerShot * 1.8 + 0.08 then
		return 1
	end
	return previous + 1
end

-- Arm stamina (0-1) while aiming down sights. Holding a heavy gun up drains
-- it; lowering it recovers. Drains in ~12 s with a 3 kg gun, faster when heavier.
function GunFeel.armStamina(current: number, dt: number, aiming: boolean, weight: number): number
	if aiming then
		local drain = (1 / 12) * math.clamp(weight / 3, 0.5, 3)
		return math.max(0, current - drain * dt)
	end
	return math.min(1, current + dt / 5)
end

-- How quickly the viewmodel catches up with the mouse (1/s). Heavy, badly
-- balanced guns lag behind more.
function GunFeel.swayResponse(weight: number, ergonomics: number): number
	local ergo = math.clamp(ergonomics, 0, 100) / 100
	return math.clamp(16 * (0.55 + 0.6 * ergo) / (1 + math.max(0, weight) / 5), 3, 24)
end

-- Breathing and hand drift in degrees: (pitch, yaw) for time `t` and an
-- amplitude in degrees (Recoil.swayAmplitude). Smooth and bounded by amplitude.
function GunFeel.breathing(t: number, amplitude: number): (number, number)
	local pitch = math.sin(t * 1.3) * 0.6 + math.sin(t * 0.47 + 1.7) * 0.4
	local yaw = math.sin(t * 0.9 + 0.4) * 0.55 + math.sin(t * 0.31 + 2.3) * 0.45
	return pitch * amplitude, yaw * amplitude
end

-- Walking bob for the viewmodel: (x, y, roll) in studs/radians for a step
-- phase in radians and a speed fraction (0 still, 1 walking, ~1.5 sprinting).
function GunFeel.bob(phase: number, speedFraction: number): (number, number, number)
	local s = math.clamp(speedFraction, 0, 2)
	local x = math.sin(phase) * 0.028 * s
	local y = -math.abs(math.cos(phase)) * 0.022 * s
	local roll = math.sin(phase) * 0.012 * s
	return x, y, roll
end

-- Smoothstep easing for blends such as hip -> aimed.
function GunFeel.ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Two-bone reach (arms in first person): for bone lengths a and b and a
-- shoulder-to-hand distance d, returns how far along the shoulder->hand line
-- the elbow sits and how far it sticks out sideways. Out-of-reach distances
-- are clamped so the arm is straight.
function GunFeel.twoBone(a: number, b: number, d: number): (number, number)
	local reach = a + b
	local dist = math.clamp(d, math.abs(a - b) + 1e-4, reach - 1e-4)
	local along = (a * a - b * b + dist * dist) / (2 * dist)
	local out = math.sqrt(math.max(0, a * a - along * along))
	return along, out
end

-- Footstep stride length (studs) for a stance and whether sprinting.
function GunFeel.stride(stance: string, sprinting: boolean): number
	if stance == "prone" then
		return 2.2
	elseif stance == "crouch" then
		return 2.8
	elseif sprinting then
		return 5.2
	end
	return 3.9
end

return table.freeze(GunFeel)
