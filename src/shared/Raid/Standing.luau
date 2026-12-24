--!strict
-- Drifter runs: going into a raid as one of the drifters, with things that
-- aren't yours, after a break. How the drifters think of you decides how long
-- the break is, what they lend you and who leaves you alone.
local Kinds = require("../Ai/Kinds")

local Standing = {}

export type State = {
	standing: number, -- -7 hated, 0 a stranger, 7 one of them
	readyAt: number, -- Unix time of the next run
}

Standing.MOST = 7
Standing.PLAYERS = 4 -- drifter players in one raid, on top of the squads
Standing.LEFT = 10 * 60 -- seconds a raid must still run to send one in
Standing.LEAST = 5 * 60 -- and to let them in when they arrive

local WAIT = 20 * 60 -- seconds between runs
local HATED = -2 -- from here on they shoot at sight
local TRUSTED = 3 -- from here on the bosses and their men let you be

-- What changes it.
Standing.OUT = 0.2 -- got out as a drifter
Standing.KILL_DRIFTER = -0.6 -- as one of them
Standing.KILL_FRIEND = -1 -- another drifter player who had done nothing

function Standing.new(): State
	return { standing = 0, readyAt = 0 }
end

function Standing.change(state: State, by: number): number
	local new = math.clamp(state.standing + by, -Standing.MOST, Standing.MOST)
	state.standing = math.round(new * 100) / 100
	return state.standing
end

-- Twelve minutes for the best of friends, twenty-eight for the worst.
function Standing.wait(standing: number): number
	return math.floor(WAIT * (1 - 0.4 * standing / Standing.MOST))
end

-- Whether this kind of enemy leaves a drifter player alone.
function Standing.friend(standing: number, kind: string): boolean
	local folk = Kinds.get(kind).folk
	if folk == "nobody" then
		return false
	end
	return standing >= (if folk == "drifter" then HATED + 0.01 else TRUSTED)
end

-- How good the borrowed things are, like the danger of the place an enemy is
-- from: 0 to 1.
function Standing.gear(standing: number): number
	return math.clamp(0.3 + standing * 0.1, 0.05, 1)
end

function Standing.word(standing: number): string
	if standing <= HATED then
		return "they shoot at you"
	elseif standing < 0 then
		return "they don't trust you"
	elseif standing < 1 then
		return "they leave you alone"
	elseif standing < TRUSTED then
		return "they know you"
	end
	return "you are one of them"
end

-- "+1.4" for the screens.
function Standing.show(standing: number): string
	return string.format("%+.1f", standing)
end

return Standing
