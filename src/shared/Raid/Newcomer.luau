--!strict
-- Somebody's first raids, and a bad streak. Nobody is told, nothing of anybody else gets
-- weaker and no number of theirs better: only chance is on their side a little. They
-- start on the side of a way out, have more room around them, and nobody is sent past
-- them. Server/Newcomers knows who it is, the rest of the raid never does.
local Record = require("../Progress/Record")
local Sky = require("../Sky")

local Newcomer = {}

Newcomer.RAIDS = 5 -- the first ones, drifter runs don't count
Newcomer.AMONG = 3 -- so many of them with nobody but newcomers in the raid
Newcomer.LOST = 3 -- in a row, whoever it is
Newcomer.ROOM = 1.5 -- times as far away enemies begin and come from
Newcomer.DRAWS = 5 -- how many draws of starts one is picked from

function Newcomer.is(record: Record.State): boolean
	if record.raids < Newcomer.RAIDS then
		return true
	end
	for i = 1, Newcomer.LOST do
		local raid = record.last[i]
		if raid == nil or raid.outcome == "extracted" then
			return false
		end
	end
	return true
end

-- Whether a squad goes into a raid with other newcomers only: when it is the first few for
-- all of them. What kills newcomers most among others is players who know the town.
function Newcomer.among(records: { Record.State }): boolean
	for _, record in records do
		if record.raids >= Newcomer.AMONG then
			return false
		end
	end
	return #records > 0
end

-- Which of several draws of starts, and who of the squads gets which place in it. Each
-- draw keeps everybody apart (Spawns.assign), so the others begin as well as ever.
-- `far` is how far a place is from the nearest way out.
function Newcomer.starts(draws: { { number } }, new: { boolean }, far: (place: number) -> number): { number }
	local best: { number }, least = draws[1], math.huge
	for _, draw in draws do
		local places, sum = table.clone(draw), 0
		for squad = 1, #places do
			if new[squad] then
				local pick = squad
				for other = 1, #places do
					-- Not from another newcomer who has chosen already.
					local free = other > squad or not new[other]
					if free and far(places[other]) < far(places[pick]) then
						pick = other
					end
				end
				places[squad], places[pick] = places[pick], places[squad]
				sum += far(places[squad])
			end
		end
		if sum < least then
			best, least = places, sum
		end
	end
	return best
end

-- Which of the two times of day to offer first: the brighter one.
function Newcomer.late(unix: number): boolean
	return Sky.daylight(Sky.hour(unix, true)) > Sky.daylight(Sky.hour(unix, false)) + 0.05
end

return Newcomer
