--!strict
-- Where to walk next while nothing is going on: somewhere not too far that
-- hasn't been visited for a while.
export type Route = { points: { Vector3 }, visited: { [number]: number }, count: number }

local Routes = {}

local NEAR, FAR = 25, 170 -- studs

function Routes.new(points: { Vector3 }): Route
	return { points = points, visited = {}, count = 0 }
end

function Routes.next(route: Route, from: Vector3, random: () -> number): Vector3?
	local best, bestScore = nil, -math.huge
	for i, point in route.points do
		local distance = (point - from).Magnitude
		if distance < 6 then
			route.visited[i] = route.count
			continue
		end
		local visited = route.visited[i]
		local fresh = if visited then math.min(route.count - visited, #route.points) else #route.points + 2
		local off = math.max(0, NEAR - distance) + math.max(0, distance - FAR)
		local score = fresh + random() * 3 - off / 12
		if score > bestScore then
			best, bestScore = i, score
		end
	end
	if best == nil then
		return nil
	end
	route.count += 1
	route.visited[best] = route.count
	return route.points[best]
end

return Routes
