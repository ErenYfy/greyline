--!strict
-- Finds out how far someone fell from where they were a moment ago, and what
-- that does to their legs. Call `step` at an even pace with their height.
local Body = require("./Body")

export type Track = { y: number?, peak: number, falling: boolean, still: number }

local Fall = {}

Fall.EVERY = 0.1 -- seconds between steps
local STARTS = 26 -- studs per second; faster than running down any slope
local ENDS = 10
local SETTLED = 2 -- steps without falling, so one late position isn't a landing
local SAFE = 13 -- studs, about 3.6 metres
local PER_STUD = 2.4 -- damage to each leg

function Fall.new(): Track
	return { y = nil, peak = 0, falling = false, still = 0 }
end

-- Returns the height of the fall in studs when it ends.
function Fall.step(track: Track, y: number, dt: number): number?
	local last = track.y
	track.y = y
	if last == nil then
		track.peak = y
		return nil
	end
	local speed = (last - y) / dt
	if track.falling then
		track.still = if speed < ENDS then track.still + 1 else 0
		if track.still < SETTLED then
			return nil
		end
		local height = track.peak - y
		track.falling, track.still, track.peak = false, 0, y
		return height
	elseif speed > STARTS then
		track.falling = true
		track.peak = last
	end
	return nil
end

-- The wound to each leg, or nil after a safe drop.
function Fall.wound(height: number): Body.Wound?
	local over = height - SAFE
	if over <= 0 then
		return nil
	end
	return { damage = over * PER_STUD, light = 0, heavy = 0, broken = math.clamp(over / 24, 0.05, 1) }
end

return Fall
