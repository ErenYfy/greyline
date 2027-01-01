--!strict
-- What the end of a raid says about how someone died.
local Zones = require("./Zones")

local Cause = {}

local WORDS: { [string]: string } = {
	bleeding = "Bled out",
	blast = "Killed by a blast",
	fall = "Fell too far",
	thirst = "Died of thirst",
	hunger = "Starved",
	train = "Run over by the train",
}

function Cause.words(cause: string, zone: Zones.Zone?, weapon: string?, hits: number?): string
	local text = WORDS[cause] or ""
	if cause == "shot" and hits and hits > 2 then
		text = `Shot {hits} times` -- the last one alone says little
	elseif cause == "shot" and zone then
		text = `Shot in the {string.lower(Zones.name[zone])}`
	elseif cause == "melee" and zone then
		text = `Struck in the {string.lower(Zones.name[zone])}`
	end
	return if weapon and text ~= "" then `{text}, {weapon}` else text
end

return Cause
