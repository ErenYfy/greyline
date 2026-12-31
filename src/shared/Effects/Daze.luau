--!strict
-- What a blast and a flash do to somebody's view. A blast close by shoves it
-- away and leaves it swimming; far off the ground only trembles. A flash is ONE
-- rise to white and one slow way back with a burnt spot in it: the picture never
-- goes bright and dark in turns, whatever is thrown, because that can hurt people
-- who are sensitive to it.
local Ease = require("../Core/Ease")

export type Daze = {
	shock: number, -- 0 to 1, fades over seconds
	felt: number, -- the same once it has sunk in
	shake: number,
	push: Vector3, -- up, to the left, roll
	speed: Vector3,
	clock: number,
	white: number, -- how white it is right now
	blind: number, -- seconds of white left, and how many there were
	length: number,
	spot: number, -- how strongly the flash is burnt in, 0 to 1
	fades: number, -- seconds the spot stays
	after: number, -- how blurred and grey sight comes back
}

export type Look = {
	turn: Vector3, -- radians up, to the left, roll to the left
	white: number, -- 0 to 1
	spot: number,
	blur: number, -- of a BlurEffect
	grey: number,
	dark: number, -- of the edges
}

local Daze = {}

local NEAR = 62 -- studs, about 17 metres: closer than this it hits you
local FAR = 380 -- and so far the ground trembles
local COVERED = 0.4 -- of the blast that comes round a wall
local SETTLES = 2.6 -- seconds for the shock to get to a third
local SINKS = 0.16 -- seconds until sight goes: the fire is still seen sharp
local RUMBLES = 0.32
local RISE = 0.09 -- seconds to white; at once is worse for the eyes and looks no different
local HELD = 0.34 -- share of the time that stays white
local KICK = 2.1 -- radians per second from a blast right there
local SPRING, DAMPING = 90, 11

function Daze.new(): Daze
	return {
		shock = 0,
		felt = 0,
		shake = 0,
		push = Vector3.zero,
		speed = Vector3.zero,
		clock = 0,
		white = 0,
		blind = 0,
		length = 1,
		spot = 0,
		fades = 1,
		after = 0,
	}
end

-- How hard a blast this far away hits, 0 to 1. `covered` is how much of somebody
-- is behind something, 0 to 1.
function Daze.force(distance: number, covered: number): number
	local near = math.clamp(1 - distance / NEAR, 0, 1)
	return near ^ 1.6 * (1 - (1 - COVERED) * covered)
end

-- `way` is from the blast to the eyes, seen by the eyes (their own space).
function Daze.blast(daze: Daze, distance: number, way: Vector3, covered: number)
	local force = Daze.force(distance, covered)
	local far = math.clamp(1 - distance / FAR, 0, 1)
	daze.shock = math.max(daze.shock, force)
	daze.shake = math.max(daze.shake, force, 0.22 * far * far)
	if force > 0 then
		local flat = if way.Magnitude > 0.01 then way.Unit else Vector3.zAxis
		-- Pushed from the front the head goes back, from the left it goes over to the right.
		daze.speed += Vector3.new(0.35 + 0.65 * flat.Z, -0.7 * flat.X, -flat.X) * KICK * force
	end
end

-- `seconds` without sight. A weaker one never cuts a worse one short.
function Daze.flash(daze: Daze, seconds: number, worst: number)
	if seconds <= daze.blind then
		return
	end
	daze.blind, daze.length = seconds, seconds
	local strong = math.clamp(seconds / worst, 0, 1)
	daze.spot, daze.fades = math.max(daze.spot, 0.35 + 0.65 * strong), 2 + 6 * strong
	daze.after = math.max(daze.after, strong)
end

local function tremble(clock: number, seed: number): number
	return math.sin(clock * 47 + seed) * 0.6 + math.sin(clock * 71 + seed * 2.3) * 0.4
end

function Daze.step(daze: Daze, dt: number): Look
	daze.clock += dt
	local t = daze.clock
	daze.shock *= math.exp(-dt / SETTLES)
	daze.felt += (daze.shock - daze.felt) * (1 - math.exp(-dt / SINKS))
	daze.shake *= math.exp(-dt / RUMBLES)
	-- In small steps, or a slow frame would fling the view away.
	local left = math.min(dt, 0.25)
	while left > 0 do
		local step = math.min(left, 1 / 120)
		daze.speed += (daze.push * -SPRING - daze.speed * DAMPING) * step
		daze.push += daze.speed * step
		left -= step
	end

	daze.blind = math.max(0, daze.blind - dt)
	local share = daze.blind / daze.length
	local wanted = if share >= 1 - HELD then 1 else Ease.smooth(share / (1 - HELD)) ^ 0.8
	-- It rises quickly but not at once, and only ever comes back slowly.
	daze.white = if wanted > daze.white
		then math.min(wanted, daze.white + dt / RISE)
		else math.max(wanted, daze.white - dt / 0.5)
	if daze.blind < daze.length * 0.5 then
		daze.spot = math.max(0, daze.spot - dt / daze.fades)
		daze.after *= math.exp(-dt / 1.8)
	end

	local swim = daze.felt * daze.felt
	local shake = math.rad(1.1) * daze.shake
	return {
		turn = daze.push + Vector3.new(
			tremble(t, 0) * shake + math.sin(t * 1.7) * math.rad(1.1) * swim,
			tremble(t, 2) * shake * 0.7 + math.sin(t * 1.1 + 1) * math.rad(1.4) * swim,
			tremble(t, 4) * shake * 0.8 + math.sin(t * 1.4 + 2) * math.rad(2.6) * swim
		),
		white = daze.white,
		spot = daze.spot * math.clamp(1.3 - daze.white, 0, 1),
		blur = 13 * math.min(1, swim * 1.2) + 14 * daze.after * (1 - daze.white),
		grey = math.min(1, 0.7 * daze.felt + 0.6 * daze.after),
		dark = 0.6 * daze.felt,
	}
end

return Daze
