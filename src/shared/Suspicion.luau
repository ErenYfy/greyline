--!strict
-- How much someone's playing looks like cheating. One odd moment means nothing,
-- so every kind of oddity adds a little and the sum fades again. The record
-- stays in their save for a person to look at.
export type Kind =
	"speed" -- further than anyone can run
	| "air" -- flying or hanging in the air
	| "wall" -- through something solid
	| "body" -- parts of the body far away from its middle
	| "aim" -- hit someone in a direction they weren't looking
	| "steady" -- a burst without any recoil
	| "heads" -- nearly nothing but heads, from afar
	| "reach" -- asked for things on the other side of the map
	| "junk" -- values our game never sends
	| "flood" -- far more messages than anyone can make
	| "forged" -- a message only the server sends

export type Record = {
	counts: { [string]: number }, -- by kind, for good
	score: number,
	at: number, -- Unix time the score is from
	worst: number,
	notes: { string }, -- the last few, with what happened
}

local Suspicion = {}

local WEIGHTS: { [Kind]: number } = {
	speed = 1,
	air = 2,
	wall = 2,
	body = 3,
	aim = 3,
	steady = 4,
	heads = 6,
	reach = 3,
	junk = 5,
	flood = 10,
	forged = 100,
}
local HALF = 600 -- seconds until half of it is forgotten
local NOTES = 20
Suspicion.LEVELS = { 10, 30, 100 } -- worth a line in the server's log

function Suspicion.new(): Record
	return { counts = {}, score = 0, at = 0, worst = 0, notes = {} }
end

function Suspicion.score(record: Record, now: number): number
	return record.score * 0.5 ^ (math.max(0, now - record.at) / HALF)
end

-- Adds one. `share` below 1 is for moments a bad connection explains, too.
-- Returns the level that was crossed, if one was.
function Suspicion.add(record: Record, kind: Kind, now: number, share: number, detail: string?): number?
	local before = Suspicion.score(record, now)
	local after = before + WEIGHTS[kind] * share
	record.score, record.at = after, now
	record.worst = math.max(record.worst, after)
	record.counts[kind] = (record.counts[kind] or 0) + 1
	table.insert(record.notes, `{now} {kind}{if detail then ` {detail}` else ""}`)
	while #record.notes > NOTES do
		table.remove(record.notes, 1)
	end
	local crossed: number? = nil
	for _, level in Suspicion.LEVELS do
		if before < level and after >= level then
			crossed = level
		end
	end
	return crossed
end

return Suspicion
