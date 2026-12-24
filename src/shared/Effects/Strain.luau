--!strict
-- What being shot at and being out of breath do to the view. Bullets that pass
-- close add up and wear off again; breath follows the legs.
export type Strain = {
	fear: number, -- 0 to 1, from bullets
	breath: number, -- 0 to 1, how hard they breathe
	at: number, -- where in the breath, in turns
}

export type Look = {
	dark: number, -- edges of the screen, 0 to 1
	blur: number, -- pixels
	grey: number, -- share of the colour that is gone
	lift: number, -- degrees the view goes up and down with the breath
}

local Strain = {}

Strain.CLOSE = 9 -- studs, a bullet further off is only noise
local MOST = 0.34 -- fear from one that touches the ear
local STAYS = 0.7 -- seconds it holds before it wears off
local WEARS = 0.3 -- a second
local TIRED = 45 -- legs below this make the breath heavier
local CALM, HARD = 0.24, 0.62 -- breaths a second

function Strain.new(): Strain & { hold: number }
	return { fear = 0, breath = 0, at = 0, hold = 0 }
end

-- Where on this piece of its way a bullet is closest to the head.
function Strain.closest(from: Vector3, move: Vector3, head: Vector3): Vector3
	local length = move:Dot(move)
	local share = if length > 0 then math.clamp((head - from):Dot(move) / length, 0, 1) else 0
	return from + move * share
end

function Strain.miss(from: Vector3, move: Vector3, head: Vector3): number
	return (Strain.closest(from, move, head) - head).Magnitude
end

-- `size` is the energy of the bullet next to the usual one (Impacts.scale).
-- Returns how much of a knock it is, 0 to 1.
function Strain.pass(s: Strain & { hold: number }, distance: number, size: number): number
	local near = math.clamp(1 - distance / Strain.CLOSE, 0, 1)
	local knock = near ^ 1.5 * math.clamp(size, 0.5, 1.6)
	if knock > 0 then
		s.fear = math.min(1, s.fear + MOST * knock * (1 - 0.4 * s.fear))
		s.hold = STAYS
	end
	return math.min(1, knock)
end

function Strain.step(s: Strain & { hold: number }, dt: number, legs: number): Look
	if s.hold > 0 then
		s.hold -= dt
	else
		s.fear = math.max(0, s.fear - WEARS * dt)
	end
	local want = math.clamp(1 - legs / TIRED, 0, 1)
	-- It takes a while to get the breath back.
	s.breath += (want - s.breath) * (1 - math.exp(-dt * (if want > s.breath then 1.6 else 0.5)))
	s.at = (s.at + dt * (CALM + (HARD - CALM) * s.breath)) % 1
	local wave = math.sin(s.at * 2 * math.pi)
	return {
		dark = 0.42 * s.fear ^ 1.2 + s.breath * (0.13 + 0.07 * wave),
		blur = 3.2 * math.max(0, s.fear - 0.25),
		grey = 0.38 * s.fear + 0.08 * s.breath,
		lift = 0.32 * s.breath * wave,
	}
end

-- True once every breath, when the air goes out.
function Strain.exhaled(before: number, now: number): boolean
	return before < 0.5 and now >= 0.5
end

return Strain
