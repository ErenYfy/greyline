--!strict
-- Everybody somebody killed in a raid, as it is told when they are out, and what
-- the raid was worth in experience, point by point.
local Collection = require("../Progress/Collection")
local Features = require("../Features")
local Levels = require("../Progress/Levels")
local Sheet = require("../Menu/Sheet")
local Zones = require("../Health/Zones")

export type Kill = {
	name: string,
	who: string, -- as in Levels.KILLS
	player: boolean,
	at: number, -- seconds into the raid
	weapon: string?,
	zone: Zones.Zone?,
	metres: number?, -- nil when they bled to death or stepped on something
	xp: number, -- without what the hideout adds
}

export type Gain = { text: string, note: string, xp: number }

local Kills = {}

-- "A drifter" is one of many in a sentence, in a list it is "Drifter".
function Kills.short(name: string): string
	local rest = string.match(name, "^An? (.+)$")
	return if rest then string.upper(string.sub(rest, 1, 1)) .. string.sub(rest, 2) else name
end

-- If somebody who got out after this time only ran through (Progress/Levels).
function Kills.through(list: { Kill }, time: number): boolean
	local who = {}
	for _, kill in list do
		-- Shooting your own doesn't count as a fight.
		if kill.xp > 0 then
			table.insert(who, kill.who)
		end
	end
	return Levels.through(time, who)
end

-- What `gained` is made of. What isn't from kills or from getting out is one line.
-- Without `time` they didn't get out.
function Kills.gains(list: { Kill }, time: number?, found: number, gained: number, new: { string }?): { Gain }
	local kills, heads, bodies = 0, 0, 0
	for _, kill in list do
		local head = if kill.zone == "head" and kill.xp > 0 then Levels.head() else 0
		kills += kill.xp - head
		if kill.xp > 0 then
			bodies += 1
		end
		if head > 0 then
			heads += 1
		end
	end
	local through = time ~= nil and Kills.through(list, time)
	local out = if time then Levels.out(through, 0) else 0
	local loot = if time then Levels.out(through, found) - out else 0
	local first = Collection.worth(new or {})
	local rows: { Gain } = {}
	local function add(text: string, note: string, xp: number)
		if xp > 0 then
			table.insert(rows, { text = text, note = note, xp = xp })
		end
	end
	add("Survived", if through then "Run through" else "", out)
	add("Kills", tostring(bodies), kills)
	add("Hits to the head", tostring(heads), heads * Levels.head())
	add("Things brought out", `{Sheet.number(found)} Marks`, loot)
	add("First of their kind", tostring(#(new or {})), first)
	add(
		if Features.quests then "Quests and bonuses" else "Bonuses",
		"",
		gained - kills - heads * Levels.head() - out - loot - first
	)
	return rows
end

return Kills
