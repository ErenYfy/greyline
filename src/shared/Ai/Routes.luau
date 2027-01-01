--!strict
-- Where to walk next while nothing is going on: somewhere not too far that
-- hasn't been visited for a while.
export type Route = { points: { Vector3 }, visited: { [number]: number }, count: number }

local Routes = {}

local NEAR, FAR = 25, 170 -- studs
local BEHIND = 0.6 -- of the whole round: so much longer ago it must be that they were at a place behind them

function Routes.new(points: { Vector3 }): Route
	return { points = points, visited = {}, count = 0 }
end

-- All of them, the best first. `came` is the way they walked to get here: somewhere
-- further on comes before somewhere behind them.
function Routes.order(route: Route, from: Vector3, random: () -> number, came: Vector3?): { number }
	local list, scores = {}, {}
	for i, point in route.points do
		local distance = (point - from).Magnitude
		if distance < 6 then
			route.visited[i] = route.count
			continue
		end
		local visited = route.visited[i]
		local fresh = if visited then math.min(route.count - visited, #route.points) else #route.points + 2
		local off = math.max(0, NEAR - distance) + math.max(0, distance - FAR)
		local way = (point - from) * Vector3.new(1, 0, 1)
		local back = if came and way.Magnitude > 1 then math.max(0, -came:Dot(way.Unit)) else 0
		scores[i] = fresh + random() * 3 - off / 12 - back * (#route.points * BEHIND + 3)
		table.insert(list, i)
	end
	table.sort(list, function(a, b)
		return scores[a] > scores[b]
	end)
	return list
end

function Routes.take(route: Route, index: number): Vector3
	route.count += 1
	route.visited[index] = route.count
	return route.points[index]
end

function Routes.next(route: Route, from: Vector3, random: () -> number, came: Vector3?): Vector3?
	local best = Routes.order(route, from, random, came)[1]
	return if best then Routes.take(route, best) else nil
end

return Routes
