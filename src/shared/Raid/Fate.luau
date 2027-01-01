--!strict
-- What became of somebody of your squad in the raid, in words.
local Look = require("../Menu/Look")
local Style = require("../Menu/Style")

-- lost: their connection is gone, and their soldier stands where they were.
-- absent: the raid began without them.
export type How = "in" | "out" | "died" | "missing" | "lost" | "absent"
export type Fate = { id: number, name: string, how: How }

local Fate = {}

local WORDS: { [How]: string } = {
	["in"] = "Still in the raid",
	out = "Survived",
	died = "Died",
	missing = "Missing",
	lost = "Lost the connection",
	absent = "Never got in",
}
local COLOURS: { [How]: Style.Colour } = {
	["in"] = Look.text,
	out = Look.good,
	died = Look.bad,
	missing = Look.bad,
	lost = Look.amber,
	absent = Look.dim,
}

function Fate.word(how: How): (string, Style.Colour)
	return WORDS[how], COLOURS[how]
end

-- One line for those who are still in it. Friends here have no radio, and wouldn't know
-- whether to wait, to help or to go and get what is lying there.
function Fate.news(name: string, before: How?, how: How): string?
	if how == before then
		return nil
	elseif how == "died" then
		return `{name} died`
	elseif how == "out" then
		return `{name} got out`
	elseif how == "lost" then
		return `{name} lost the connection`
	elseif how == "in" and before == "lost" then
		return `{name} is back`
	elseif how == "absent" then
		return `{name} didn't get here. You go without them`
	elseif how == "in" and before == "absent" then
		return `{name} is here now`
	end
	return nil
end

return Fate
