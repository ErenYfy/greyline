--!strict
-- One thing at a time: treating a wound, throwing, swinging. Whoever has a
-- player's hands puts the gun down and gives them back when done.
local GunServer = require("./GunServer")

local Hands = {}

local busy: { [Player]: { owner: string, character: Model } } = {}

-- False when the hands are already doing something else.
function Hands.take(player: Player, owner: string): boolean
	local character = player.Character
	local now = busy[player]
	if character == nil or (now and now.character == character) then
		return false
	end
	busy[player] = { owner = owner, character = character }
	character:SetAttribute("HandsBusy", owner)
	GunServer.lower(player, true)
	return true
end

function Hands.free(player: Player, owner: string)
	local now = busy[player]
	if now and now.owner == owner then
		busy[player] = nil
		now.character:SetAttribute("HandsBusy", nil)
		GunServer.lower(player, false)
	end
end

return Hands
