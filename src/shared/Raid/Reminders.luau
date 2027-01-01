--!strict
-- The one key that helps right now, for somebody's first raids. Each comes only
-- in the moment it's needed, stands with the rest about yourself (bottom left) and
-- stays away for the rest of the raid once it was read long enough.
local Body = require("../Health/Body")
local Record = require("../Progress/Record")

export type Facts = {
	jammed: boolean,
	empty: boolean, -- nothing left in the gun, but something to load it with
	packed: boolean, -- nothing left in it, and what would load it is all in the backpack
	wounds: boolean, -- worth stopping for, and they carry something that helps
	lamp: boolean, -- it's dark, and the lamp on their gun is off
	unknown: boolean, -- the clock and the ways out were there, and are gone again
}
-- Seconds each one has been on the screen in this raid.
export type State = { [string]: number }

local Reminders = {}

Reminders.RAIDS = 3 -- the first ones, as a drifter too
local WEAK = 0.6 -- share of its health below which a part is worth stopping for

function Reminders.wounded(body: Body.Body): boolean
	for _, part in body.parts do
		if part.light or part.heavy or part.broken or (part.hp > 0 and part.hp < part.max * WEAK) then
			return true
		end
	end
	return false
end

type Hint = { id: string, text: string, stays: number, now: (facts: Facts) -> boolean }

-- The most urgent first.
Reminders.LIST = {
	{
		id = "jam",
		text = "[R]  Clear the jam",
		stays = 10,
		now = function(facts)
			return facts.jammed
		end,
	},
	{
		id = "empty",
		text = "[R]  Reload",
		stays = 10,
		now = function(facts)
			return facts.empty
		end,
	},
	{
		id = "packed",
		text = "[Tab]  Take your ammo out of the backpack",
		stays = 20,
		now = function(facts)
			return facts.packed
		end,
	},
	{
		id = "wounds",
		text = "[H]  Treat your wounds",
		stays = 20,
		now = function(facts)
			return facts.wounds
		end,
	},
	{
		id = "lamp",
		text = "[L]  Light on your gun",
		stays = 6,
		now = function(facts)
			return facts.lamp
		end,
	},
	{
		id = "ways",
		text = "[O]  Time and ways out",
		stays = 6,
		now = function(facts)
			return facts.unknown
		end,
	},
} :: { Hint }

function Reminders.wanted(record: Record.State): boolean
	return record.raids + record.runs < Reminders.RAIDS
end

function Reminders.pick(state: State, facts: Facts): Hint?
	for _, hint in Reminders.LIST do
		if (state[hint.id] or 0) < hint.stays and hint.now(facts) then
			return hint
		end
	end
	return nil
end

function Reminders.saw(state: State, id: string, seconds: number)
	state[id] = (state[id] or 0) + seconds
end

return Reminders
