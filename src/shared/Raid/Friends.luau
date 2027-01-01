--!strict
-- Roblox friends who play right now but aren't in this lobby: in another one, where
-- you can go to them, or in a raid.
local Friends = {}

export type Friend = { id: number, name: string, raid: boolean }

-- What Player:GetFriendsOnlineAsync gives. Who hides where they are has no place.
export type Online = {
	VisitorId: number,
	UserName: string,
	DisplayName: string?,
	PlaceId: number?,
	GameId: string?,
}

-- `here` are those who stand in the other lists already. The ones to go to come first.
function Friends.pick(
	online: { Online },
	lobby: number,
	raid: number?,
	here: { [number]: boolean }
): { Friend }
	local list: { Friend } = {}
	for _, one in online do
		local place = one.PlaceId
		if place and place ~= 0 and not here[one.VisitorId] and (place == lobby or place == raid) then
			local name = if one.DisplayName and one.DisplayName ~= "" then one.DisplayName else one.UserName
			table.insert(list, { id = one.VisitorId, name = name, raid = place ~= lobby })
		end
	end
	table.sort(list, function(a: Friend, b: Friend)
		if a.raid ~= b.raid then
			return b.raid
		end
		return if a.name ~= b.name then a.name < b.name else a.id < b.id
	end)
	return list
end

return Friends
