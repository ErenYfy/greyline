--!strict
-- Who starts where. Squads start as far from each other as the map allows, and
-- somewhere else each raid.
local Spawns = {}

Spawns.GAP = 5 -- studs between squad mates

-- One place to start: one or more points close together.
export type Place = { CFrame }

local function distance(a: Place, b: Place): number
	return (a[1].Position - b[1].Position).Magnitude
end

-- Points with the same group are one place. Points without one stand alone.
function Spawns.places(points: { { at: CFrame, group: string? } }): { Place }
	local places: { Place } = {}
	local groups: { [string]: Place } = {}
	for _, point in points do
		local place = point.group and groups[point.group]
		if place then
			table.insert(place, point.at)
		else
			local new: Place = { point.at }
			table.insert(places, new)
			if point.group then
				groups[point.group] = new
			end
		end
	end
	return places
end

-- An index into `places` for each squad. The first is luck; each next one is
-- luck between the two places furthest from everyone else, so that nobody can
-- work out where the others are. Places are shared only when all are taken.
function Spawns.assign(places: { Place }, squads: number, random: () -> number): { number }
	assert(#places > 0, "the map has no PlayerSpawn")
	local chosen: { number } = {}
	local free: { number } = {}
	for _ = 1, squads do
		if #free == 0 then
			for i = 1, #places do
				free[i] = i
			end
		end
		local function room(index: number): number
			local nearest = math.huge
			for _, other in chosen do
				nearest = math.min(nearest, distance(places[index], places[other]))
			end
			return nearest
		end
		local pool = #free
		if #chosen > 0 then
			table.sort(free, function(a: number, b: number): boolean
				local roomA, roomB = room(a), room(b)
				return if roomA == roomB then a < b else roomA > roomB
			end)
			pool = math.min(2, #free)
		end
		local pick = math.min(pool, 1 + math.floor(random() * pool))
		table.insert(chosen, table.remove(free, pick) :: number)
	end
	return chosen
end

-- Where the nth person at a place stands: on the points first, then in rows of
-- four behind them.
function Spawns.spot(place: Place, n: number): CFrame
	local point = place[(n - 1) % #place + 1]
	local round = (n - 1) // #place
	local column, row = round % 4, round // 4
	local side = if column % 2 == 1 then (column + 1) // 2 else -(column // 2)
	return point * CFrame.new(side * Spawns.GAP, 0, row * Spawns.GAP)
end

return Spawns
