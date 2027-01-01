--!strict
-- One short line above your own status in a raid: why the last key did nothing.
-- RaidHud shows it. The newest one counts.
local Said = {}

local STAYS = 3 -- seconds
local FADES = 0.5

local text, at = "", -math.huge

function Said.say(words: string)
	text, at = words, os.clock()
end

function Said.clear()
	at = -math.huge
end

-- With how far it has faded, 0 to 1.
function Said.get(): { text: string, fade: number }?
	local since = os.clock() - at
	return if since < STAYS then { text = text, fade = math.max(0, since - STAYS + FADES) / FADES } else nil
end

return Said
