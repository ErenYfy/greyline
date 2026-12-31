--!strict
-- Who has fought with a gun a lot changes its magazine and clears its jams
-- faster. Each kind of gun is learned on its own, by kills with it.
local Record = require("./Record")

local Mastery = {}

export type Level = { kills: number, time: number } -- from this many on, the share of the usual time it takes

Mastery.LEVELS = {
	{ kills = 0, time = 1 },
	{ kills = 10, time = 0.95 },
	{ kills = 25, time = 0.92 },
	{ kills = 50, time = 0.89 },
	{ kills = 100, time = 0.86 },
	{ kills = 200, time = 0.83 },
} :: { Level }

function Mastery.kills(record: Record.State, gun: string): number
	return (record.guns or {})[gun] or 0
end

function Mastery.levelOf(kills: number): number
	local level = 1
	for i, each in Mastery.LEVELS do
		level = if kills >= each.kills then i else level
	end
	return level
end

-- How long everything the hands do with it takes, against somebody new to it.
function Mastery.time(record: Record.State?, gun: string): number
	return if record then Mastery.LEVELS[Mastery.levelOf(Mastery.kills(record, gun))].time else 1
end

return Mastery
