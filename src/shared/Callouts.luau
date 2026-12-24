--!strict
-- What players can say to those around them. It has no sound: others read it on
-- their screen, and enemies hear it.
local Senses = require("./Ai/Senses")

local Callouts = {}

export type Line = { id: string, text: string, loud: boolean }

-- What a player can call out, in pages of eight, by the keys 1 to 8.
Callouts.PAGES = {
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

Callouts.SHOUT = 220 -- studs a shouted line reaches other players
Callouts.TALK = 70
local QUIET = 32 -- how far enemies hear a line that isn't shouted

function Callouts.line(id: unknown): Line?
	for _, page in Callouts.PAGES do
		for _, line in page do
			if line.id == id then
				return line
			end
		end
	end
	return nil
end

function Callouts.reach(line: Line): number
	return if line.loud then Callouts.SHOUT else Callouts.TALK
end

-- What it is worth to an enemy's ears.
function Callouts.noise(line: Line): number
	return if line.loud then Senses.LOUDNESS.shout else QUIET
end

-- Something said, as it stands on the screen.
export type Said = { who: string, text: string, at: number }

Callouts.STAY = 5 -- seconds it can be read
local MOST = 4

-- Adds it below the others. Someone's newest line takes the place of their last one.
function Callouts.add(list: { Said }, new: Said)
	for i = #list, 1, -1 do
		if list[i].who == new.who then
			table.remove(list, i)
		end
	end
	table.insert(list, new)
	if #list > MOST then
		table.remove(list, 1)
	end
end

function Callouts.pass(list: { Said }, now: number)
	while list[1] and now - list[1].at > Callouts.STAY do
		table.remove(list, 1)
	end
end

return Callouts
