--!strict
-- Who says what, and when. The names are files in sounds/voices/parts:
-- "local" voices are the enemies, "contractor" voices the players.
local Senses = require("./Ai/Senses")

local Voices = {}

export type Line = { id: string, text: string, loud: boolean }

-- What a player can call out, in pages of eight, by the keys 1 to 8.
Voices.PAGES = {
	{
		{ id = "contact", text = "Contact", loud = true },
		{ id = "grenade", text = "Grenade, get down", loud = true },
		{ id = "friend", text = "Friendly, don't shoot", loud = true },
		{ id = "cover", text = "Cover me", loud = true },
		{ id = "medic", text = "I'm hurt", loud = true },
		{ id = "reload", text = "Reloading", loud = true },
		{ id = "yes", text = "Yes", loud = false },
		{ id = "no", text = "No", loud = false },
	},
	{
		{ id = "follow", text = "Follow me", loud = true },
		{ id = "hold", text = "Hold here", loud = false },
		{ id = "go", text = "Move up", loud = true },
		{ id = "clear", text = "All clear", loud = false },
		{ id = "loot", text = "Loot here", loud = false },
		{ id = "leave", text = "Let's get out", loud = false },
		{ id = "throw", text = "I'm throwing a grenade", loud = true },
		{ id = "thanks", text = "Thanks", loud = false },
	},
} :: { { Line } }

Voices.SHOUT = 220 -- studs a shouted line can be heard by players
Voices.TALK = 70
local QUIET = 32 -- how far enemies hear a line that isn't shouted

function Voices.line(id: unknown): Line?
	for _, page in Voices.PAGES do
		for _, line in page do
			if line.id == id then
				return line
			end
		end
	end
	return nil
end

function Voices.reach(line: Line): number
	return if line.loud then Voices.SHOUT else Voices.TALK
end

-- What it is worth to an enemy's ears.
function Voices.noise(line: Line): number
	return if line.loud then Senses.LOUDNESS.shout else QUIET
end

local LOCALS: { [string]: { string } } = {
	drifter = { "local1", "local2" },
	guard = { "local2", "local3" },
	foreman = { "local3" },
}

-- `roll` is 0 to 1.
function Voices.enemy(kind: string, roll: number): string
	local list = LOCALS[kind] or LOCALS.drifter
	return list[math.min(#list, math.floor(roll * #list) + 1)]
end

-- A player always has the same voice.
function Voices.player(userId: number): string
	return `contractor{userId % 3 + 1}`
end

-- What the enemies' own shouts are called here (docs/SYSTEMS.md, "What enemies shout").
Voices.SHOUTS = {
	contact = "contact",
	surrender = "surrender",
	flee = "flee",
} :: { [string]: string }

-- A call to the squad (Raid/Calls) in words. Only the squad hears it.
Voices.CALLS = {
	enemy = "contact",
	help = "medic",
	come = "follow",
	loot = "loot",
} :: { [string]: string }

type Mood = "calm" | "curious" | "fight"

local MOOD: { [string]: Mood } = {
	patrol = "calm",
	follow = "calm",
	check = "curious",
	search = "curious",
	stare = "curious",
}

local function mood(state: string?): Mood
	return if state == nil then "calm" else MOOD[state] or "fight"
end

-- The line an enemy may say when what it is doing changes, and how likely (0 to 1).
function Voices.react(before: string?, now: string?): (string?, number)
	if now == nil or before == now then
		return nil, 0
	elseif now == "dodge" then
		return "grenade", 1
	elseif now == "blind" then
		return "blind", 0.8
	elseif now == "retreat" then
		return "back", 0.5
	end
	local was, is = mood(before), mood(now)
	if before == "stare" and is == "fight" then
		return "seen", 0.6
	elseif was == "calm" and is == "curious" then
		return "heard", 0.5
	elseif was == "fight" and is == "curious" then
		return "search", 0.7
	elseif was == "curious" and is == "calm" then
		return "clear", 0.6
	elseif before == "cover" and now == "shoot" then
		return "push", 0.12
	end
	return nil, 0
end

-- Cries come out whatever else is going on. Words wait for each other.
function Voices.cry(line: string): boolean
	return line == "pain" or line == "death" or line == "grenade" or line == "surrender" or line == "flee"
end

export type Said = { at: number, by: any, position: Vector3 }

local SELF = 3 -- seconds before the same one says something again
local OTHERS = 1.6 -- before someone next to them does
local NEXT_TO = 80 -- studs

-- Whether `by` may speak now, after what was `said` around them. Old lines are forgotten.
function Voices.may(said: { Said }, by: any, position: Vector3, now: number): boolean
	for i = #said, 1, -1 do
		local line = said[i]
		local since = now - line.at
		if since > SELF then
			table.remove(said, i)
		elseif line.by == by or (since < OTHERS and (line.position - position).Magnitude < NEXT_TO) then
			return false
		end
	end
	return true
end

return Voices
