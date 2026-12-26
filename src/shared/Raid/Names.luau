--!strict
-- What a player is called in the game: the name of their soldier, or their
-- Roblox name until they have one. Where people look for their friends (squad
-- invites) the Roblox name is shown instead.
local Names = {}

Names.ATTRIBUTE = "SoldierName" -- on the Player, set by server/Soldiers

function Names.of(player: Player): string
	local name = player:GetAttribute(Names.ATTRIBUTE)
	return if type(name) == "string" and name ~= "" then name else player.DisplayName
end

return Names
