--!strict
-- Watches how far a player got over the last stretch of time. Short bursts from
-- a laggy connection are fine; covering ground faster than sprinting isn't.
local Movement = require("./Movement")

export type Sample = { at: number, position: Vector3, limit: number }
export type Guard = {
	samples: { Sample },
	safe: Vector3?,
	air: { at: number, y: number }?, -- when their feet left the ground, and how high
}

local SpeedGuard = {}

SpeedGuard.WINDOW = 1.5 -- seconds
SpeedGuard.SLACK = 1.25 -- share over the limit that's still let through
SpeedGuard.JITTER = 6 -- studs of catching up after a lag spike
SpeedGuard.PAUSE = 3 -- seconds without a new position that they may catch up on

function SpeedGuard.new(): Guard
	return { samples = {}, safe = nil, air = nil }
end

-- `limit` is how fast they may go right now; a wound in the middle of a sprint
-- doesn't count against the part before it. Returns where to put the player
-- back, or nil when all is well.
function SpeedGuard.check(guard: Guard, position: Vector3, now: number, limit: number): Vector3?
	local samples = guard.samples
	-- Nothing new came: they stand still, or their connection hangs and they get
	-- to walk that way later. So the pause counts as one long step.
	local last = samples[#samples]
	if last and position == last.position and limit == last.limit then
		return nil
	end
	table.insert(samples, { at = now, position = position, limit = limit })
	while #samples > 2 and now - samples[2].at >= SpeedGuard.WINDOW do
		table.remove(samples, 1)
	end
	local first = samples[1]
	local allowed = 0
	for i = 2, #samples do
		local before, after = samples[i - 1], samples[i]
		allowed += math.min(after.at - before.at, SpeedGuard.PAUSE) * math.max(before.limit, after.limit)
	end
	local flat = (position - first.position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > allowed * SpeedGuard.SLACK + SpeedGuard.JITTER then
		local back = guard.safe or first.position
		SpeedGuard.reset(guard, back, now)
		return back
	end
	-- Nobody is put back into the air.
	if guard.air == nil then
		guard.safe = first.position
	end
	return nil
end

local GRAVITY = 196.2 -- what Roblox pulls a body down with, studs per second squared
local HANG = 1 -- seconds in the air before it counts; a bad connection looks like that
local ROOM = 5 -- studs higher than a jump gets them

-- Watches people who fly up or hang in the air. `grounded`: something is under
-- their feet, or they are on a ladder. Returns where to put them back, or nil.
function SpeedGuard.air(guard: Guard, position: Vector3, now: number, grounded: boolean): Vector3?
	if grounded then
		guard.air = nil
		return nil
	end
	local air = guard.air or { at = now, y = position.Y }
	guard.air = air
	local time = now - air.at
	local top = Movement.JUMP ^ 2 / (2 * GRAVITY)
	-- A second late, they must fall like anybody else.
	local falling = math.max(0, time - HANG)
	if position.Y <= air.y + top + ROOM - GRAVITY / 2 * falling ^ 2 then
		return nil
	end
	local back = guard.safe or position
	SpeedGuard.reset(guard, back, now)
	return back
end

-- Call after the server itself moved the player (spawn, extract).
function SpeedGuard.reset(guard: Guard, position: Vector3, now: number)
	guard.samples = { { at = now, position = position, limit = 0 } }
	guard.safe = position
	guard.air = nil
end

return SpeedGuard
