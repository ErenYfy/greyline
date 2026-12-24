--!strict
-- Paving for every road and the rail line, except where a finished area has
-- laid its own, with the markings, the wear and the track itself.
local Dice = require("../Dice")
local Ground = require("../Ground")
local Plan = require("../Plan")
local Sketch = require("../Sketch")

local GAS = { x0 = 160, z0 = 420, x1 = 503, z1 = 480 } -- GasStation paves this stretch

local Roads = {
	zone = "Roads",
	bounds = { x0 = -1000, z0 = -1000, x1 = 1000, z1 = 1000 },
	middle = { 0, 0 },
}

local function lay(s: Sketch.Sketch, path: Plan.Path, surface: string, thick: number, lift: number)
	for i = 1, #path.points - 1 do
		local a, b = path.points[i], path.points[i + 1]
		local ax, az, bx, bz = a[1], a[2], b[1], b[2]
		if az == 450 and bz == 450 then
			bx = GAS.x0
		end
		local dx, dz, dy = bx - ax, bz - az, (b[3] or 0) - (a[3] or 0)
		local flat = math.sqrt(dx * dx + dz * dz)
		local long = math.sqrt(flat * flat + dy * dy)
		local turn = math.deg(math.atan2(dx, dz))
		local x, z = (ax + bx) / 2, (az + bz) / 2
		-- Pieces overlap at a bend; at the very same height they would flicker.
		local y = ((a[3] or 0) + (b[3] or 0)) / 2 + lift - i % 2 * 0.006
		-- Each piece runs on a little, so bends have no gap.
		local half = long / 2 + (if i < #path.points - 1 then path.width / 4 else 0)
		s:box(
			surface,
			{ 214, 214, 216 },
			{ x - path.width / 2, y - thick, z - half },
			{ x + path.width / 2, y, z + half },
			{ turn = { -math.deg(math.atan2(dy, flat)), turn, 0 } }
		)
	end
end

-- Calls run(x, z, turn) every `gap` studs along a path; turn is the way it goes.
local function along(path: Plan.Path, gap: number, run: (x: number, z: number, turn: number, y: number) -> ())
	local left = gap / 2
	for i = 1, #path.points - 1 do
		local a, b = path.points[i], path.points[i + 1]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local long = math.sqrt(dx * dx + dz * dz)
		while left < long do
			local t = left / long
			local ya, yb = a[3] or 0, b[3] or 0
			run(a[1] + dx * t, a[2] + dz * t, math.deg(math.atan2(dx, dz)), ya + (yb - ya) * t)
			left += gap
		end
		left -= long
	end
end

local function paved(x: number, z: number): boolean
	return x > GAS.x0 - 8 and x < GAS.x1 and z > 430 and z < 470
end

-- Nothing is painted where two roads meet or over the canal bridges.
local function junction(path: Plan.Path, x: number, z: number): boolean
	for _, other in Plan.roads do
		if other ~= path and Ground.toPath(other, x, z) < other.width / 2 + 5 then
			return true
		end
	end
	return Ground.toPath(Plan.canal, x, z) < Plan.canal.width / 2 + 22
end

local function wear(s: Sketch.Sketch, path: Plan.Path, i: number, r: Dice.Dice)
	local top = 0.1 - i * 0.012
	if path.width > 24 then
		along(path, 18, function(x, z, turn)
			if not paved(x, z) and not junction(path, x, z) then
				s:overlay("line", x, top + 0.03, z, 0.5, 9, "up", turn)
			end
		end)
	end
	along(path, 74, function(x, z, turn, y)
		if y > 0 or paved(x, z) or Ground.toPath(Plan.canal, x, z) < Plan.canal.width / 2 + 22 then
			return
		end
		local out = r.between(-0.3, 0.3) * path.width
		local kind = r.pick({ "crack0", "crack1", "dirt", "leaves", "skid" })
		local a = math.rad(turn)
		local w = r.between(0.45, 0.7) * path.width
		s:overlay(
			kind,
			x + math.cos(a) * out,
			top + 0.04,
			z - math.sin(a) * out,
			if kind == "skid" then 6.6 else w,
			if kind == "skid" then 34 else w,
			"up",
			turn + (if kind == "skid" then r.between(-6, 6) else r.between(0, 360))
		)
	end)
end

function Roads.build(): Sketch.Sketch
	local s, r = Sketch.new(0, 0, 0), Dice(12)
	for i, road in Plan.roads do
		-- A hair apart in height, so crossing roads don't flicker.
		lay(s, road, "asphalt", 0.8, 0.1 - i * 0.012)
		wear(s, road, i, r)
	end
	for _, rail in Plan.rails do
		lay(s, { width = 9, points = rail.points }, "gravel", 0.6, 0.12)
		along({ width = 9, points = rail.points }, 24, function(x, z, turn)
			s:prop("track", x, 0.07, z, turn - 90)
		end)
	end
	return s
end

return Roads
