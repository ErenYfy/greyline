--!strict
-- The road bridge to the south checkpoint. Its middle has fallen in; one girder
-- is left to walk over. Layout only.
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "East bridge"
local GREY: Sketch.Colour = { 176, 174, 168 }

local EastBridge = {
	zone = ZONE,
	bounds = { x0 = 730, z0 = 590, x1 = 900, z1 = 800 },
	middle = { 807, 700 },
}

function EastBridge.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	-- The road runs from (751, 600) to (875, 820) here.
	local dx, dz = 124, 220
	local long = math.sqrt(dx * dx + dz * dz)
	local turn = math.deg(math.atan2(dx, dz))
	local function span(t0: number, t1: number, wide: number, off: number, low: number, high: number)
		local x, z = 751 + dx * (t0 + t1) / 2, 600 + dz * (t0 + t1) / 2
		x += dz / long * off
		z -= dx / long * off
		local half = (t1 - t0) * long / 2
		s:box(
			"concrete",
			GREY,
			{ x - wide / 2, low, z - half },
			{ x + wide / 2, high, z + half },
			{ turn = { 0, turn, 0 } }
		)
	end
	span(0.2, 0.4, 37, 0, -1.7, 0.1)
	span(0.5, 0.74, 37, 0, -1.7, 0.1)
	span(0.38, 0.52, 5, 9, -1.4, 0.1) -- the girder
	for _, off in { -18, 18 } do
		span(0.2, 0.4, 1, off, 0.1, 3.4)
		span(0.5, 0.74, 1, off, 0.1, 3.4)
	end
	local y = Shell.yard(s, ZONE)
	y.put("truck_box", 787, 654, turn + 6, nil, 0.1)
	y.put("jersey_barrier", 792, 678, turn, nil, 0.1)
	y.put("car_estate", 826, 734, turn + 30, nil, 0.1)
	y.put("wood_crate", 842, 742, turn, "crate", 0.1)
	y.put("jersey_barrier", 846, 770, turn, nil, 0.1)
	return s
end

return EastBridge
