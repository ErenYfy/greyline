--!strict
-- What can't turn up in a raid right now, though the game has it: keys whose door
-- is in a part of the map that isn't there, and what is only good for quests.
local Features = require("../Features")
local Here = require("../Map/Here")
local Types = require("./Types")

local There = {}

-- While there are no quests (Features) things marked `quest` lie nowhere and nobody
-- carries one. Traders, the hideout and the quests themselves don't ask this.
function There.is(def: Types.Def): boolean
	if def.quest and not Features.quests then
		return false
	end
	local part = if def.key then def.key.part else nil
	return part == nil or Here.has(part)
end

return There
