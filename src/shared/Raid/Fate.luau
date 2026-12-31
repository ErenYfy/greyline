--!strict
-- What became of somebody of your squad in the raid, in words.
local Look = require("../Menu/Look")
local Style = require("../Menu/Style")

-- lost: their connection is gone, and their soldier stands where they were.
export type How = "in" | "out" | "died" | "missing" | "lost"
export type Fate = { id: number, name: string, how: How }

local Fate = {}

local WORDS: { [How]: string } = {
	["in"] = "Still in the raid",
	out = "Got out",
	died = "Killed",
	missing = "Didn't get out",
	lost = "Lost the connection",
}
local COLOURS: { [How]: Style.Colour } = {
	["in"] = Look.text,
	out = Look.good,
	died = Look.bad,
	missing = Look.bad,
	lost = Look.amber,
}

function Fate.word(how: How): (string, Style.Colour)
	return WORDS[how], COLOURS[how]
end

-- One line for those who are still in it, or nil when it's no news to them.
function Fate.news(name: string, before: How?, how: How): string?
	if how == before then
		return nil
	elseif how == "died" then
		return `{name} is dead`
	elseif how == "out" then
		return `{name} got out`
	elseif how == "lost" then
		return `{name} lost the connection`
	elseif how == "in" and before == "lost" then
		return `{name} is back`
	end
	return nil
end

return Fate
