--!strict
-- How long it takes to change a magazine and to clear a jam, from what the gun
-- and the magazine are: where the well is, how the magazine goes in, how heavy
-- and how bulky it is. Never a number for one gun.
local Types = require("./Types")

local Loading = {}

-- Where the magazine's top is from the pistol grip, in studs.
local BEHIND = 0.3 -- further back than this it's under the shoulder
local INSIDE = 0.1 -- closer than this it's in the grip
local BULLPUP = 1.12 -- the hand has to reach back past the elbow
local IN_GRIP = 0.94 -- one hand finds the other, also in the dark
local HOOKED = 1.05 -- in at the front first, then swung up
local STRAIGHT = 0.99

local DOUBLE = 0.12 -- how much longer for a magazine twice as heavy
local WIDE = 1.05 -- a drum fills the whole hand
local LEAST, MOST = 0.8, 1.4

local FAST = 0.75 -- of the usual time, when the old one is just let go

-- Shares of the time a plain rack takes in a hurry.
local DUD, CASE, STUCK = 0.8, 1.05, 1.45
local FEED_OUT, FEED_RACKS = 0.95, 1.1 -- of a reload, and of a rack: it takes both
local FEED_BELT = 1.7 -- only the cover goes up

-- What the gun itself adds, whatever goes in it.
function Loading.well(rig: Types.Points, pistol: boolean, hooked: boolean): number
	if pistol then
		return 1 -- all of them have it in the grip
	end
	local back = rig.pivots.Magazine.Z - rig.points.PistolGrip.Z
	local place = if back > BEHIND then BULLPUP elseif math.abs(back) < INSIDE then IN_GRIP else 1
	return place * (if hooked then HOOKED else STRAIGHT)
end

-- How much longer this magazine takes than one of the `usual` weight. `kg` is
-- with all its rounds in, `wide` the inventory cells it's wide.
function Loading.heft(kg: number, wide: number, usual: number): number
	local share = 1 + DOUBLE * math.log(math.max(kg, 0.01) / usual, 2)
	return math.clamp(share * (if wide > 1 then WIDE else 1), LEAST, MOST)
end

export type How = {
	well: number,
	belt: boolean,
	itself: boolean, -- brings up the next round by itself
	inside: boolean, -- no magazine to take out
}

-- Everything a gun can be busy with. A gun that can't jam has no `rack`.
function Loading.times(
	times: { [Types.ReloadKind]: number },
	rack: number?,
	how: How
): { [Types.ReloadKind]: number }
	local all = table.clone(times)
	local loaded: number?, empty: number? = times.loaded, times.empty
	if loaded and empty then
		local more = empty - loaded -- working the action, which no magazine changes
		all.loaded = loaded * how.well
		all.empty = all.loaded + more
		if not how.belt then
			all.fast = all.loaded * FAST
		end
	end
	if rack then
		all.dud, all.stuck = rack * DUD, rack * STUCK
		if how.itself then
			all.case = rack * CASE
			if not how.inside then
				all.feed = if how.belt then rack * FEED_BELT else all.loaded * FEED_OUT + rack * FEED_RACKS
			end
		end
	end
	return all
end

-- Seconds this one takes: a heavy magazine slows down the hand that carries it,
-- and not the one that works the action after it.
function Loading.length(times: { [Types.ReloadKind]: number }, kind: Types.ReloadKind, heft: number): number
	local whole = times[kind]
	return whole + math.min(whole, times.loaded or 0) * (heft - 1)
end

return Loading
