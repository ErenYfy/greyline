--!strict
-- How much a device can draw. It goes down quickly when frames take too long
-- and comes back slowly, so it doesn't swing to and fro.
export type Level = {
	puffs: number, -- share of the particles
	marks: number, -- on walls and floors at once
	cases: number, -- lying about
	lamps: number, -- of the map that are lit at once
	shadows: number, -- of those, how many throw shadows
	rain: number, -- share of the drops
	far: number, -- studs, beyond it hits are not drawn
}
export type State = { level: number, slow: number, quick: number }

local Quality = {}

Quality.levels = {
	{ puffs = 0.3, marks = 25, cases = 10, lamps = 12, shadows = 0, rain = 0.35, far = 160 },
	{ puffs = 0.6, marks = 60, cases = 24, lamps = 24, shadows = 3, rain = 0.65, far = 320 },
	{ puffs = 1, marks = 140, cases = 48, lamps = 48, shadows = 9, rain = 1, far = 600 },
} :: { Level }

local SLOW, QUICK = 1 / 38, 1 / 54 -- seconds a frame takes
local DOWN, UP = 2.5, 20 -- seconds of it until something changes
local HITCH = 0.25 -- one long frame says nothing

function Quality.new(level: number): State
	return { level = level, slow = 0, quick = 0 }
end

-- True when the level changed.
function Quality.step(s: State, dt: number): boolean
	if dt > HITCH then
		return false
	end
	s.slow = if dt > SLOW then s.slow + dt else math.max(0, s.slow - dt * 2)
	s.quick = if dt < QUICK then s.quick + dt else math.max(0, s.quick - dt * 4)
	local to = s.level
	if s.slow > DOWN then
		to = math.max(1, s.level - 1)
	elseif s.quick > UP then
		to = math.min(#Quality.levels, s.level + 1)
	end
	if s.slow > DOWN or s.quick > UP then
		s.slow, s.quick = 0, 0
	end
	local changed = to ~= s.level
	s.level = to
	return changed
end

-- How many of `count` particles to draw. At least one, so nothing goes missing.
function Quality.count(count: number, share: number, vital: boolean?): number
	return if vital then count else math.max(1, math.floor(count * share + 0.5))
end

return Quality
