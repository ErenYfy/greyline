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

-- Distance from a point to the nearest part of a path's middle line.
function Ground.toPath(path: Plan.Path, x: number, z: number): number
	local best = math.huge
	for i = 1, #path.points - 1 do
		local a, b = path.points[i], path.points[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local t = math.clamp(((x - a[1]) * dx + (z - a[2]) * dz) / (dx * dx + dz * dz), 0, 1)
		best = math.min(best, math.sqrt((x - a[1] - dx * t) ^ 2 + (z - a[2] - dz * t) ^ 2))
	end
	return best
end

-- Studs outside the edge of the nearest road; below 0 on the road.
function Ground.offRoad(x: number, z: number): number
	local best = math.huge
	for _, road in Plan.roads do
		best = math.min(best, Ground.toPath(road, x, z) - road.width / 2)
	end
	return best
end

function Ground.offPad(x: number, z: number): (number, Plan.Pad?)
	local best, which = math.huge, nil :: Plan.Pad?
	for _, pad in Plan.pads do
		local dx = math.max(pad.x0 - x, x - pad.x1)
		local dz = math.max(pad.z0 - z, z - pad.z1)
		local d = if dx > 0 and dz > 0 then math.sqrt(dx * dx + dz * dz) else math.max(dx, dz)
		if d < best then
			best, which = d, pad
		end
	end
	return best, which
end

function Ground.height(x: number, z: number): number
	local road, pad = Ground.offRoad(x, z), Ground.offPad(x, z)
	local hills = math.noise(x / 210, z / 210, 3.7) * 13 + math.noise(x / 62, z / 62, 9.1) * 3.2 + 2.2
	hills = math.max(hills, -3.5) -- hollows stay above the canal's water
	hills += 34 * ease(1 - math.sqrt((x + 831) ^ 2 + z * z) / 230) -- radio hill
	local small = math.noise(x / 17, z / 17, 1.3) * 0.7
	local height = (hills + small) * ease((math.min(road, pad) - 4) / EASE)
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

-- "turf", "soil" or "gravel"
function Ground.surface(x: number, z: number): string
	local ragged = math.noise(x / 9, z / 9, 5.5) * 5
	local pad, which = Ground.offPad(x, z)
	if which and pad < ragged * 0.6 - 1 then
		return which.surface
	end
	local road = Ground.offRoad(x, z)
	if road < 3.4 + ragged * 0.4 then
		return "gravel"
	end
	return if math.noise(x / 44, z / 44, 8.8) + ragged * 0.03 > 0.34 then "soil" else "turf"
end

return Ground
