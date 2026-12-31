--!strict
-- What can't turn up in a raid right now, though the game has it: keys whose door
-- is in a part of the map that isn't there, and what is only good for quests.
local Here = require("../Map/Here")
local Types = require("./Types")

local There = {}

-- Off until the game has its story: things marked `quest` lie nowhere and nobody
-- carries one. Traders, the hideout and the quests themselves don't ask this.
There.STORY = false

function There.is(def: Types.Def): boolean
	if def.quest and not There.STORY then
		return false
	end
	local part = if def.key then def.key.part else nil
	return part == nil or Here.has(part)
end

return There
