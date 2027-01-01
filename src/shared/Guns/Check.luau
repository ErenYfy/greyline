--!strict
-- What someone sees when they take a look at their magazine: not a number, but
-- about how full it is. A handful of rounds can be counted.
local Types = require("./Types")

local Check = {}

-- "all" after loading, and with guns that show everything at once.
export type Seen = "magazine" | "chamber" | "all"

Check.TIME = 1.5 -- seconds with the gun held up
Check.SEEN = 0.75 -- seconds until the magazine is in view
Check.HOLD = 0.22 -- seconds the key is held to look into the chamber instead
Check.KNOWN = 3.5 -- seconds it stays on screen

local COUNTED = 5
local WORDS: { { least: number, words: string } } = {
	{ least = 1, words = "Full" },
	{ least = 0.8, words = "Nearly full" },
	{ least = 0.6, words = "More than half" },
	{ least = 0.4, words = "About half" },
	{ least = 0, words = "Less than half" },
}

function Check.magazine(rounds: number, size: number): string
	if rounds <= 0 then
		return "Empty"
	elseif rounds <= COUNTED then
		return if rounds == 1 then "1 round" else `{rounds} rounds`
	end
	for _, step in WORDS do
		if rounds >= size * step.least then
			return step.words
		end
	end
	return ""
end

function Check.chamber(chambered: boolean): string
	return if chambered then "one in the chamber" else "nothing in the chamber"
end

-- A gun that is jammed is looked at instead: what is wrong, and what helps.
local JAMS: { [Types.Jam]: { main: string, note: string } } = {
	dud = { main = "Dud round", note = "it didn't go off, rack it out" },
	case = { main = "Empty case in the port", note = "pull hard and shake it out" },
	feed = { main = "Two rounds jammed", note = "the magazine has to come out" },
	stuck = { main = "Bolt is stuck", note = "it needs a few hard pulls" },
}

function Check.jam(kind: Types.Jam): { main: string, note: string }
	return JAMS[kind]
end

function Check.spares(count: number): string
	return if count == 0 then "no spare magazines" elseif count == 1 then "1 spare" else `{count} spares`
end

return Check
