--!strict
-- The two places of the game, found by their names, so nothing has to be typed
-- in after publishing: the raid is the place with "raid" in its name, the lobby
-- is the other one.
export type Place = { Name: string, PlaceId: number }

local Places = {}

-- Nil unless there is exactly one of each.
function Places.pick(all: { Place }): { lobby: number, raid: number }?
	local lobbies: { number }, raids: { number } = {}, {}
	for _, place in all do
		local raid = string.find(string.lower(place.Name), "raid", 1, true) ~= nil
		table.insert(if raid then raids else lobbies, place.PlaceId)
	end
	if #lobbies ~= 1 or #raids ~= 1 then
		return nil
	end
	return { lobby = lobbies[1], raid = raids[1] }
end

return Places
