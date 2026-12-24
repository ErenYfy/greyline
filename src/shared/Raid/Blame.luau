--!strict
-- What killing your own squad mate costs. Once can be an accident; who does it
-- again within a week plays alone for a while.
local Levels = require("../Progress/Levels")

export type State = {
	kills: number, -- lately
	last: number, -- Unix time of the last one
	till: number, -- no squads until then
}

local Blame = {}

Blame.XP = 300 -- lost each time, but never a level

local FORGET = 7 * 86400 -- seconds until one kill is forgotten
local ALONE = { 0, 30 * 60, 2 * 3600, 24 * 3600 } -- seconds, by kills

function Blame.new(): State
	return { kills = 0, last = 0, till = 0 }
end

-- Returns how long they are kept out of squads now, in seconds.
function Blame.add(state: State, now: number): number
	local forgotten = (now - state.last) // FORGET
	state.kills = math.max(0, state.kills - forgotten) + 1
	state.last = now
	local alone = ALONE[math.min(state.kills, #ALONE)]
	state.till = math.max(state.till, now + alone)
	return alone
end

function Blame.xp(xp: number): number
	return math.max(Levels.start(Levels.of(xp).level), xp - Blame.XP)
end

-- Why they can't be in a squad, or nil.
function Blame.why(state: State, now: number): string?
	local left = math.ceil((state.till - now) / 60)
	if left <= 0 then
		return nil
	elseif left < 120 then
		return `You shot your own squad. No squads for {left} more minutes`
	end
	return `You shot your own squad. No squads for {math.ceil(left / 60)} more hours`
end

return Blame
