--!strict
-- Watches how far a player got over the last stretch of time. Short bursts from
-- a laggy connection are fine; covering ground faster than sprinting isn't.
export type Sample = { at: number, position: Vector3 }
export type Guard = { samples: { Sample }, safe: Vector3? }

local SpeedGuard = {}

SpeedGuard.WINDOW = 1.5 -- seconds
SpeedGuard.SLACK = 1.25 -- share over the limit that's still let through
SpeedGuard.JITTER = 6 -- studs of catching up after a lag spike

function SpeedGuard.new(): Guard
	return { samples = {}, safe = nil }
end

-- Returns where to put the player back, or nil when all is well.
function SpeedGuard.check(guard: Guard, position: Vector3, now: number, limit: number): Vector3?
	local samples = guard.samples
	table.insert(samples, { at = now, position = position })
	while #samples > 2 and now - samples[2].at >= SpeedGuard.WINDOW do
		table.remove(samples, 1)
	end
	local first = samples[1]
	local elapsed = now - first.at
	local flat = (position - first.position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > limit * SpeedGuard.SLACK * elapsed + SpeedGuard.JITTER then
		local back = guard.safe or first.position
		SpeedGuard.reset(guard, back, now)
		return back
	end
	guard.safe = first.position
	return nil
end

-- Call after the server itself moved the player (spawn, extract).
function SpeedGuard.reset(guard: Guard, position: Vector3, now: number)
	guard.samples = { { at = now, position = position } }
	guard.safe = position
end

return SpeedGuard
