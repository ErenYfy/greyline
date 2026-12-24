--!strict
-- The road bridge to the south checkpoint. Its middle has fallen in; one girder
-- is left to walk over.
local Dice = require("../Dice")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local ZONE = "East bridge"
local GREY: Sketch.Colour = { 176, 174, 168 }
local DARK: Sketch.Colour = { 150, 148, 142 }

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
	-- A point `t` of the way along, `off` studs to the side.
	local function at(t: number, off: number): (number, number)
		return 751 + dx * t + dz / long * off, 600 + dz * t - dx / long * off
	end
	local function span(
		t0: number,
		t1: number,
		wide: number,
		off: number,
		low: number,
		high: number,
		surface: string?,
		colour: Sketch.Colour?,
		solid: boolean?
	)
		local x, z = at((t0 + t1) / 2, off)
		local half = (t1 - t0) * long / 2
		s:box(
			surface or "concrete",
			colour or GREY,
			{ x - wide / 2, low, z - half },
			{ x + wide / 2, high, z + half },
			{ turn = { 0, turn, 0 }, solid = solid }
		)
	end
	local halves = { { 0.2, 0.4 }, { 0.5, 0.74 } }
	span(0.38, 0.52, 5, 9, -1.4, 0.1) -- the girder
	for _, h in halves do
		span(h[1], h[2], 37, 0, -1.7, 0.1)
		span(h[1], h[2], 32, 0, 0.1, 0.13, "asphalt", { 200, 198, 190 }, false)
		for _, off in { -18, 18 } do
			span(h[1], h[2], 1, off, 0.1, 3.4)
			span(h[1], h[2], 1.5, off, 3.4, 3.8, nil, DARK)
			span(h[1], h[2], 0.5, off * 1.06, -2.4, 0.4, nil, DARK) -- the edge beam
		end
		for _, off in { -13, -4.5, 4.5, 13 } do -- girders underneath
			span(h[1], h[2], 1.6, off, -4.4, -1.7, nil, DARK)
		end
	end
	-- Piers standing in the canal.
	for _, t in { 0.27, 0.385, 0.515, 0.63 } do
		span(t - 0.008, t + 0.008, 32, 0, -6, -4.4, nil, DARK)
		for _, off in { -11, 0, 11 } do
			span(t - 0.007, t + 0.007, 3.4, off, -20, -6, nil, DARK)
		end
	end
	-- What fell: two slabs leaning out of the water, lumps at the broken ends.
	for _, slab in { { 0.428, -8, 24, 15 }, { 0.474, -6, -20, 19 } } do
		local x, z = at(slab[1], slab[2])
		s:box(
			"concrete",
			GREY,
			{ x - slab[4] / 2, -10.4, z - 9 },
			{ x + slab[4] / 2, -8.8, z + 9 },
			{ turn = { slab[3], turn, 4 } }
		)
	end
	local r = Dice(61)
	for _, edge in { { 0.4, 1 }, { 0.5, -1 } } do
		for i = 0, 11 do
			local off = -16.5 + i * 3
			if math.abs(off - 9) < 3.4 then
				continue -- keep the way onto the girder free
			end
			local out = r.between(0.2, 2.4)
			local x, z = at(edge[1] + edge[2] * out / 2 / long, off)
			s:box(
				"concrete",
				DARK,
				{ x - r.between(1, 1.7), r.between(-1.8, -1.2), z - out / 2 - 0.3 },
				{ x + r.between(1, 1.7), r.between(-0.3, 0.08), z + out / 2 + 0.3 },
				{ turn = { edge[2] * r.between(0, 7), turn + r.between(-6, 6), 0 } }
			)
			for _ = 1, 2 do -- bent iron sticking out
				local rod = r.between(1.5, 4)
				local bx, bz = at(edge[1] + edge[2] * (out + rod / 2) / long, off + r.between(-1.2, 1.2))
				local up = r.between(-1.3, -0.4)
				s:box(
					"rust",
					{ 140, 104, 84 },
					{ bx - 0.06, up - 0.06, bz - rod / 2 },
					{ bx + 0.06, up + 0.06, bz + rod / 2 },
					{ turn = { edge[2] * r.between(5, 35), turn + r.between(-14, 14), 0 }, solid = false }
				)
			end
		end
	end
	-- Road paint, cracks and dirt.
	local function flat(kind: string, t: number, off: number, w: number, h: number, up: number, spin: number?)
		local x, z = at(t, off)
		s:overlay(kind, x, 0.14 + up, z, w, h, "up", turn + (spin or 0))
	end
	for _, h in halves do
		for t = h[1] + 0.02, h[2] - 0.02, 0.06 do
			flat("line", t, 0, 0.6, 7, 0.01)
		end
		for i = 1, 5 do
			local t = h[1] + (h[2] - h[1]) * (i - 0.5) / 5
			flat(
				r.pick({ "crack0", "crack1", "dirt", "oil" }),
				t,
				r.between(-9, 9),
				14,
				12,
				0.012 + i * 0.002,
				r.between(0, 360)
			)
		end
	end
	flat("skid", 0.3, 4, 6.4, 30, 0.03, 5)
	local y = Shell.yard(s, ZONE)
	y.put("truck_box", 787, 654, turn + 6, nil, 0.13)
	y.put("jersey_barrier", 792, 678, turn, nil, 0.13)
	y.put("car_estate", 826, 734, turn + 30, nil, 0.13)
	y.put("wood_crate", 842, 742, turn, "crate", 0.13)
	y.put("jersey_barrier", 846, 770, turn, nil, 0.13)
	for _, p in
		{
			{ "cone", 0.372, -6 },
			{ "cone", 0.374, 1 },
			{ "cone", 0.378, -12 },
			{ "cone", 0.53, -10 },
			{ "cone", 0.532, -2 },
			{ "tyre", 0.6, 12 },
			{ "tyre", 0.33, -13 },
			{ "oil_drum", 0.7, -14 },
		} :: { { any } }
	do
		local x, z = at(p[2], p[3])
		y.put(p[1], x, z, turn + p[3] * 9, nil, 0.13)
	end
	return s
end

return EastBridge
