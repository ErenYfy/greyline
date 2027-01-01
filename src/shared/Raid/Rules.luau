--!strict
-- The numbers of a raid, in one place.
return {
	LENGTH = 35 * 60, -- seconds
	WARN = { 10 * 60, 5 * 60, 60 }, -- seconds left when the clock shows itself

	SQUAD = 4, -- players in one squad
	PLAYERS = 10, -- players in one raid, as many as in a Tarkov map of this size
	SQUADS = 4, -- the town is small: with more, half of them are dead within two minutes (tools/raids)

	GATHER = 30, -- seconds a raid waits for more squads before it leaves
	JOIN = 5 * 60, -- seconds after that in which one more squad may still come to a squad that is alone
	PRACTICE = 8, -- the same for a practice raid, which waits for nobody
	LOCK = 3, -- seconds before leaving when nobody gets in or out any more
	TICKET = 15 * 60, -- seconds a place in a raid stays good
	ARRIVE = 45, -- seconds the raid waits for slow connections
	COUNT = 6, -- seconds counted down once everybody is here
	LATE = 7 * 60, -- seconds after the start that someone still loading may enter: JOIN and the way there

	SHELTER = 10, -- seconds at most that nobody can hurt someone whose screen is still black

	RETURN = true, -- who loses the connection may come back until the raid is over

	RESULT = 90, -- seconds the result stays before going back by itself
	RESULT_LEAST = 2, -- a body needs a moment to come loose from its player
}
