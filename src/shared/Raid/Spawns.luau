--!strict
-- Who starts where. Squads start as far from each other as the map allows, and
-- somewhere else each raid.
local Spawns = {}

Spawns.GAP = 5 -- studs between squad mates

-- Share of the way across the map that is room enough, by the number of squads: few
-- begin further apart, or two alone in a town would still meet in the first minute.
local ROOM = { 0, 0.5, 0.4 }
local CROWDED = 0.33
local TRIES = 24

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

-- An index into `places` for each squad. Luck, as long as everybody has room
-- around them; when that can't be, the draw that leaves the most. Places are
-- shared only when all are taken.
function Spawns.assign(places: { Place }, squads: number, random: () -> number): { number }
	assert(#places > 0, "the map has no PlayerSpawn")
	local wide = 0
	for _, a in places do
		for _, b in places do
			wide = math.max(wide, distance(a, b))
		end
	end
	local enough = (ROOM[squads] or CROWDED) * wide
	local best: { number }, most = {}, -1
	for _ = 1, TRIES do
		local chosen: { number } = {}
		local free: { number } = {}
		local least = math.huge
		for _ = 1, squads do
			if #free == 0 then
				for i = 1, #places do
					free[i] = i
				end
			end
			-- Two with room are enough to choose from; else the one with the most.
			local index, room = 1, -1
			for _ = 1, #free do
				local i = 1 + math.floor(random() * #free)
				local nearest = math.huge
				for _, other in chosen do
					nearest = math.min(nearest, distance(places[free[i]], places[other]))
				end
				if nearest > room then
					index, room = i, nearest
				end
				if room >= enough then
					break
				end
			end
			least = math.min(least, room)
			table.insert(chosen, table.remove(free, index) :: number)
		end
		if least > most then
			best, most = chosen, least
		end
		if most >= enough then
			break
		end
	end
	return best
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

local RAYS = 36 -- ten degrees apart
local SEEN = 60 -- studs; what is free beyond that is as good
local WIDE = 3 -- rays on either side that are in the middle of the view too
local STRAY = 0.3 -- so much worse is an open view behind one's back
local ENOUGH = 0.4 -- so free is good already: a squad then looks the same way
local AHEAD = 0.15 -- unless something stands this close in the middle

-- The same place, looking where one sees something: nobody starts in front of a wall or
-- a trunk. `free` is how far one sees in a direction.
function Spawns.facing(at: CFrame, free: (way: Vector3) -> number): CFrame
	local far = {}
	for i = 0, RAYS - 1 do
		local way = (at * CFrame.Angles(0, i * 2 * math.pi / RAYS, 0)).LookVector
		far[i] = math.min(free(way), SEEN) / SEEN
	end
	local best, most = 0, -1
	for i = 0, RAYS - 1 do
		local sum, least = 0, 1
		for by = -WIDE, WIDE do
			local one = far[(i + by) % RAYS]
			sum += one / (2 * WIDE + 1)
			if math.abs(by) <= 1 then
				least = math.min(least, one)
			end
		end
		local turned = math.min(i, RAYS - i) / (RAYS / 2)
		local score = (sum + least) / 2 * (1 - STRAY * turned)
		if i == 0 and score >= ENOUGH and least >= AHEAD then
			return at
		end
		if score > most + 1e-6 then
			best, most = i, score
		end
	end
	return at * CFrame.Angles(0, best * 2 * math.pi / RAYS, 0)
end

return Spawns
