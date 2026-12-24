--!strict
-- The shape of the ground, and what it is made of, at any point on the map.
-- Level under roads and buildings, rolling in between, cut away for the canal.
local Plan = require("./Plan")

local Ground = {}

Ground.WATER = -9
Ground.LEVEL = -0.2 -- flat ground sits just under road and yard paving

local EASE = 46 -- studs from a road's edge to full hills
local DITCH = 11 -- the ditch's middle, from the road's edge

local function ease(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

-- A path as plain numbers, seven for each stretch: where it starts, how far it
-- goes, its length squared, its height and how much that changes. The server
-- asks for all 300,000 columns of the map when a raid starts.
local stretches: { [any]: { number } } = {}

local function flatten(path: Plan.Path): { number }
	local list: { number } = {}
	for i = 1, #path.points - 1 do
		local a, b = path.points[i], path.points[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local from, to = a[3] or 0, b[3] or 0
		for _, value in { a[1], a[2], dx, dz, dx * dx + dz * dz, from, to - from } do
			table.insert(list, value)
		end
	end
	stretches[path] = list
	return list
end

-- Distance from a point to the nearest part of a path's middle line, and how
-- high the path is there.
function Ground.toPath(path: Plan.Path, x: number, z: number): (number, number)
	local list = stretches[path] or flatten(path)
	local best, high = math.huge, 0
	for i = 1, #list, 7 do
		local ax, az, dx, dz = list[i], list[i + 1], list[i + 2], list[i + 3]
		local t = math.clamp(((x - ax) * dx + (z - az) * dz) / list[i + 4], 0, 1)
		local ox, oz = x - ax - dx * t, z - az - dz * t
		local away = ox * ox + oz * oz
		if away < best then
			best, high = away, list[i + 5] + list[i + 6] * t
		end
	end
	return math.sqrt(best), high
end

-- Studs outside the edge of the nearest road or rail line; below 0 on it.
function Ground.offRoad(x: number, z: number): number
	local best = math.huge
	for _, kind in { Plan.roads, Plan.rails } do
		for _, path in kind do
			best = math.min(best, (Ground.toPath(path, x, z)) - path.width / 2)
		end
	end
	return best
end

local function toPad(pad: Plan.Pad, x: number, z: number): number
	local dx = math.max(pad.x0 - x, x - pad.x1)
	local dz = math.max(pad.z0 - z, z - pad.z1)
	return if dx > 0 and dz > 0 then math.sqrt(dx * dx + dz * dz) else math.max(dx, dz)
end

function Ground.offPad(x: number, z: number): (number, Plan.Pad?)
	local best, which = math.huge, nil :: Plan.Pad?
	for _, pad in Plan.pads do
		local d = toPad(pad, x, z)
		if d < best then
			best, which = d, pad
		end
	end
	return best, which
end

-- How far the nearest road and yard are, how high the level places near a point
-- lie, the nearest counting most, and which yard it is.
local function flats(x: number, z: number): (number, number, number, Plan.Pad?)
	local road, pad, which = math.huge, math.huge, nil :: Plan.Pad?
	local sum, weight = 0, 0
	for _, kind in { Plan.roads, Plan.rails } do
		for _, path in kind do
			local away, y = Ground.toPath(path, x, z)
			away -= path.width / 2
			road = math.min(road, away)
			local near = math.max(away, 0) + 0.4
			local w = 1 / (near * near * near * near)
			sum += y * w
			weight += w
		end
	end
	for _, spot in Plan.pads do
		local away = toPad(spot, x, z)
		if away < pad then
			pad, which = away, spot
		end
		local near = math.max(away, 0) + 0.4
		local w = 1 / (near * near * near * near)
		sum += (spot.y or 0) * w
		weight += w
	end
	return road, pad, sum / weight, which
end

local function hill(x: number, z: number): number
	local hills = math.noise(x / 210, z / 210, 3.7) * 13 + math.noise(x / 62, z / 62, 9.1) * 3.2 + 2.2
	hills = math.max(hills, -3.5) -- hollows stay above the canal's water
	for _, mound in Plan.mounds do
		hills += mound.high * ease(1 - math.sqrt((x - mound.x) ^ 2 + (z - mound.z) ^ 2) / mound.reach)
	end
	return hills + math.noise(x / 17, z / 17, 1.3) * 0.7
end

local function heightOf(x: number, z: number, road: number, pad: number, flat: number): number
	local rise = ease((math.min(road, pad) - 4) / EASE)
	local height = if rise > 0 then flat + (hill(x, z) - flat) * rise else flat
	-- A shallow ditch both sides of the road, but not across a yard's entrance.
	if road > 0 then
		local dip = math.exp(-((road - DITCH) / 3.6) ^ 2) * 1.9
		height -= dip * ease((pad - 6) / 14)
	end
	local canal = Ground.toPath(Plan.canal, x, z) - Plan.canal.width / 2
	if canal < 14 then
		height += (-17 - height) * ease((14 - canal) / 16)
	end
	return height + Ground.LEVEL
end

local function surfaceOf(x: number, z: number, road: number, pad: number, which: Plan.Pad?): string
	local ragged = math.noise(x / 9, z / 9, 5.5) * 5
	if which and pad < ragged * 0.6 - 1 then
		return which.surface
	elseif road < 3.4 + ragged * 0.4 then
		return "gravel"
	end
	return if math.noise(x / 44, z / 44, 8.8) + ragged * 0.03 > 0.34 then "soil" else "turf"
end

function Ground.height(x: number, z: number): number
	local road, pad, flat = flats(x, z)
	return heightOf(x, z, road, pad, flat)
end

-- "turf", "soil" or "gravel"
function Ground.surface(x: number, z: number): string
	local road, pad, _, which = flats(x, z)
	return surfaceOf(x, z, road, pad, which)
end

-- Both at once, for the price of one.
function Ground.at(x: number, z: number): (number, string)
	local road, pad, flat, which = flats(x, z)
	return heightOf(x, z, road, pad, flat), surfaceOf(x, z, road, pad, which)
end

return Ground
