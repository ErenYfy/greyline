--!strict
-- What an enemy sounds like when it tells its friends something (attribute
-- `Voice`, see Ai/Tells). Real gear only: the safety, a knock on the gun, the
-- radio. Learn these and you know what they know. Everything here carries as far
-- as Senses.LOUDNESS says, like any other noise.
local GunSounds = require("./Guns/Sounds")
local Senses = require("./Ai/Senses")
local Sounds = require("./Sounds")

export type Cue = {
	after: number, -- seconds
	name: string, -- of the recording
	gun: boolean?, -- it is a part of the gun in the hands, such as "selector"
	others: { string }?, -- what guns without that part sound like instead
	volume: number,
	pitch: number?,
	reach: number, -- studs it is heard over
}

local NEAR, FAR = Senses.carries(Senses.LOUDNESS.tell), Senses.carries(Senses.LOUDNESS.knock)

local function gun(after: number, name: string, volume: number, pitch: number?): Cue
	return { after = after, name = name, gun = true, volume = volume, pitch = pitch, reach = NEAR }
end
local function thing(after: number, name: string, volume: number, pitch: number?): Cue
	return { after = after, name = name, volume = volume, pitch = pitch, reach = NEAR }
end
local function knock(after: number): Cue
	return { after = after, name = "combat/clang", volume = 0.4, pitch = 1.45, reach = FAR }
end

local Cues = {}

-- Seen you: the gun comes up and the safety goes off.
local SPOTS = { thing(0, "gear/raise", 0.6), gun(0.14, "selector", 0.9) }

local SLAP: Cue =
	{ after = 0, name = "tap", others = { "round", "magIn" }, gun = true, volume = 0.9, reach = NEAR }
local SAFE = gun(0, "selector", 0.7, 0.85)

-- Knocks are easy to count: one is all clear, two are over there, three are where.
Cues.words = {
	contact = SPOTS,
	-- The same, and two quick knocks for the others: over there.
	there = { SPOTS[1], SPOTS[2], knock(0.36), knock(0.56) },
	-- Lost you: a slap on the magazine, and three slow knocks: where?
	lost = { SLAP, knock(0.5), knock(0.95), knock(1.4) },
	-- Given up: the safety goes on again and one knock, which a second one answers.
	clear = { SAFE, knock(0.5) },
	-- Miners, before all of them come: faster and faster.
	ready = { knock(0), knock(0.5), knock(0.88), knock(1.16), knock(1.36), knock(1.52), knock(1.66) },
	-- The same of somebody who has nobody to tell.
	lostAlone = { SLAP, thing(0.3, "gear/rustle", 0.7) },
	clearAlone = { SAFE },
	call = { { after = 0, name = "raid/radio", volume = 0.5, pitch = 1.25, reach = FAR } },
	-- Gives up: the gun goes down.
	surrender = { thing(0.1, "loot/gun", 1), thing(0.35, "gear/rustle", 0.8) },
	-- A grenade: a slap on the gun for the others, and away.
	bomb = { SLAP, thing(0.15, "gear/run", 1) },
	flee = { thing(0, "gear/run", 0.9) },
	-- Answers the Foreman (Ai/Rollcall).
	here = { { after = 0, name = "combat/clang", volume = 0.45, pitch = 1.25, reach = 190 } },
} :: { [string]: { Cue } }

-- Said again within so many seconds, these only mean that it still sees you.
Cues.AGAIN = 12

-- The empty magazine hits the ground, this far into a reload that drops it.
Cues.DROPS = { fast = 0.3, empty = 0.3 } :: { [string]: number }

-- When somebody who says this knocks on the gun, for the hand that does it.
function Cues.knocks(word: string): { number }
	local list = {}
	for _, cue in Cues.words[word] or {} do
		if cue.name == "combat/clang" then
			table.insert(list, cue.after)
		end
	end
	return list
end

-- The recordings of one of them, for somebody who holds a gun with these sounds.
function Cues.takes(cue: Cue, set: string?): { string }
	if not cue.gun then
		return Sounds.takes(cue.name)
	elseif set == nil then
		return {}
	end
	local takes = GunSounds.part(set, cue.name :: any)
	for _, other in cue.others or {} do
		takes = if #takes == 0 then GunSounds.part(set, other :: any) else takes
	end
	return takes
end

return Cues
