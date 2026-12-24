--!strict
-- Paving for every road and the rail line, except where a finished area has
-- laid its own. Layout only: markings and cracks come with the art.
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
		local y = ((a[3] or 0) + (b[3] or 0)) / 2 + lift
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

function Roads.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	for i, road in Plan.roads do
		-- A hair apart in height, so crossing roads don't flicker.
		lay(s, road, "asphalt", 0.8, 0.1 - i * 0.012)
	end
	for _, rail in Plan.rails do
		lay(s, { width = 9, points = rail.points }, "gravel", 0.6, 0.25) -- the bed; rails and sleepers are props
	end
	return s
end

return Roads
