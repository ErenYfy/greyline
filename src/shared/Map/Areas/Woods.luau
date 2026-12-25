--!strict
-- Forests, and the cover that makes open fields crossable: hedges, bales,
-- ditches' edges, wrecks.
local Fields = require("./Fields")
local Ground = require("../Ground")
local Plan = require("../Plan")
local Scatter = require("../Scatter")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local GAS = { x0 = 160, z0 = 175.5, x1 = 503, z1 = 600.5 } -- GasStation grows its own
local KEEP = 14 -- studs kept clear round spawns and ways out

local Woods = {
	zone = "Woods and fields",
	bounds = { x0 = -1000, z0 = -1000, x1 = 1000, z1 = 1000 },
	middle = { 0, 0 },
}

-- How deep inside a forest a point is, from 0 at its edge to 1; below 0 outside.
function Woods.depth(x: number, z: number): number
	local best = -1
	for _, corners in Plan.woods do
		local inside, near = false, math.huge
		for i, a in corners do
			local b = corners[i % #corners + 1]
			if (a[2] > z) ~= (b[2] > z) and x < (b[1] - a[1]) * (z - a[2]) / (b[2] - a[2]) + a[1] then
				inside = not inside
			end
			if
				math.abs(a[1]) == Plan.HALF and a[1] == b[1]
				or math.abs(a[2]) == Plan.HALF and a[2] == b[2]
			then
				continue -- the map's own edge doesn't thin the trees out
			end
			near = math.min(near, (Ground.toPath({ width = 0, points = { a, b } }, x, z)))
		end
		best = math.max(best, if inside then math.min(near / 50, 1) else -1)
	end
	return best
end

-- Low cover in the open, laid out by hand along the routes people take.
local FIELD: { { any } } = {
	-- West meadow, between the rail line, Radio Hill and the town.
	{ "hedge", -560, -120, 20 },
	{ "hedge", -470, -70, 80 },
	{ "round_bale", -400, -130, 0 },
	{ "round_bale", -380, -110, 40 },
	{ "stone_wall", -330, -40, 10 },
	{ "hedge", -300, 60, 85 },
	{ "stone_wall", -420, 60, 100 },
	{ "tractor", -520, 30, 40 },
	{ "round_bale", -590, 60, 0 },
	{ "stone_wall", -240, -140, 95 },
	{ "hedge", -220, 20, 5 },
	{ "hedge", -640, 40, 60 },
	-- East fields, between the road, the station and the canal.
	{ "hedge", 560, 200, 15 },
	{ "stone_wall", 640, 260, 90 },
	{ "round_bale", 700, 200, 0 },
	{ "round_bale", 730, 230, 50 },
	{ "tractor", 790, 300, 120 },
	{ "hedge", 840, 220, 80 },
	{ "hedge", 620, 400, 30 },
	{ "stone_wall", 720, 460, 20 },
	{ "round_bale", 860, 420, 0 },
	{ "hedge", 900, 540, 75 },
	{ "stone_wall", 600, 620, 5 },
	{ "hedge", 480, 640, 85 },
	{ "round_bale", 340, 640, 20 },
	{ "stone_wall", 220, 620, 100 },
	{ "hedge", 940, 160, 10 },
	-- North, between the factory wall and both forests.
	{ "hedge", 380, -560, 85 },
	{ "stone_wall", 400, -700, 10 },
	{ "hedge", 420, -640, 60 },
	{ "stone_wall", 380, -800, 80 },
	{ "round_bale", 380, -480, 0 },
	{ "hedge", -340, -620, 90 },
	-- Between the factory, the rail line and the town.
	{ "stone_wall", 120, -340, 0 },
	{ "hedge", 260, -330, 85 },
	{ "hedge", 120, -200, 20 },
	{ "stone_wall", 280, -160, 90 },
	{ "round_bale", 340, -60, 0 },
	{ "hedge", 340, 40, 10 },
	{ "stone_wall", -122, -224, 90 },
	{ "hedge", -200, -360, 5 },
	-- South-west, between the blocks, the docks and the forest.
	{ "hedge", -720, 540, 80 },
	{ "stone_wall", -660, 580, 10 },
	{ "round_bale", -780, 620, 0 },
	{ "hedge", -820, 560, 20 },
	{ "stone_wall", -120, 480, 95 },
	{ "hedge", -120, 580, 10 },
	{ "stone_wall", 100, 560, 0 },
	-- South bank.
	{ "stone_wall", -200, 790, 0 },
	{ "hedge", 160, 790, 88 },
	{ "stone_wall", 420, 780, 90 },
	{ "hedge", 640, 790, 5 },
	{ "stone_wall", -600, 780, 80 },
	{ "hedge", -800, 790, 5 },
}

-- Hedges and walls come in short pieces: how long one is, and how many make a run.
local RUNS: { [string]: { long: number, count: number } } = {
	hedge = { long = 11.4, count = 5 },
	stone_wall = { long = 8, count = 5 },
}

function Woods.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local clear: { { number } } = {}
	for _, p in Plan.spawns do
		table.insert(clear, p)
	end
	for _, p in Plan.extracts do
		table.insert(clear, { p.x, p.z })
	end
	local clearings = Fields.clearings()
	-- Barns, ruins and camps stand here already.
	local function taken(x: number, z: number): boolean
		for _, c in clearings do
			if (x - c[1]) ^ 2 + (z - c[2]) ^ 2 < c[3] * c[3] then
				return true
			end
		end
		return false
	end
	local half = Plan.HALF
	local plants = Scatter.trees(-half, -half, half, half, function(x: number, z: number): number
		if x > GAS.x0 and x < GAS.x1 and z > GAS.z0 and z < GAS.z1 then
			return 0
		end
		if Ground.toPath(Plan.canal, x, z) < Plan.canal.width / 2 + 18 then
			return 0
		end
		for _, p in clear do
			if (x - p[1]) ^ 2 + (z - p[2]) ^ 2 < KEEP * KEEP then
				return 0
			end
		end
		if taken(x, z) then
			return 0
		end
		local clump = math.noise(x / 40, z / 40, 6.6)
		local depth = Woods.depth(x, z)
		if depth >= 0 then
			return 0.16 + depth * 0.3 + clump * 0.4
		end
		return clump * 0.6 - 0.08 -- fields: a few clumps
	end)
	for _, plant in plants do
		s:prop(plant.id, plant.x, Ground.height(plant.x, plant.z), plant.z, plant.turn, plant.scale)
	end
	for _, thing in FIELD do
		local id, x, z, turn = thing[1], thing[2] :: number, thing[3] :: number, thing[4] :: number
		local run = RUNS[id]
		if run == nil then
			s:prop(id, x, Ground.height(x, z) - 0.2, z, turn)
			continue
		end
		-- Laid piece by piece, so that it follows the ground.
		local a = math.rad(turn)
		for i = 1, run.count do
			local off = (i - (run.count + 1) / 2) * run.long
			local px, pz = x + math.cos(a) * off, z - math.sin(a) * off
			if taken(px, pz) then
				continue
			end
			local roll = math.noise(px / 7, pz / 7, 4.4)
			s:prop(
				if id == "stone_wall" and roll > 0.16 then "stone_wall_fallen" else id,
				px,
				Ground.height(px, pz) - 0.2,
				pz,
				turn + roll * 8
			)
		end
	end
	-- The end of the logging road.
	local yard = Shell.yard(s, "Logging road")
	yard.put("truck_logs", -868, -936, 45)
	yard.put("jersey_barrier", -880, -918, 40)
	return s
end

return Woods
