--!strict
-- Rain has to be seen without being drawn thick, and water runs off roofs only.
local harness = require("./harness")
local legs = require("./legs")
local Downpour = harness.shared("Effects/Downpour")
local Vector3 = harness.Vector3

local function below(boxes: { legs.Box })
	local cast = legs.caster(boxes)
	return function(x: number, z: number): any
		local hit = cast(Vector3.new(x, 100, z), Vector3.new(0, -200, 0))
		return if hit then { y = hit.at.Y, normal = hit.normal } else nil
	end
end

local GROUND = legs.box(-100, -1, -100, 200, 1, 200)
local EAST = Vector3.new(1, 0, 0)

return {
	["streaks are thin to the eye, near and far"] = function()
		local share = 0
		for _, layer in Downpour.LAYERS do
			share += layer.share
			for _, away in { layer.from * 1.5, layer.to } do
				local pixels = layer.thick * 540 / (away * math.tan(math.rad(35)))
				assert(pixels > 0.5 and pixels < 2.6, `{pixels} pixels wide at {away} studs`)
			end
		end
		assert(math.abs(share - 1) < 1e-6)
	end,

	["few streaks are mixed like many"] = function()
		for _, count in { 90, 250, Downpour.MOST } do
			local got = { 0, 0, 0 }
			for i = 1, count do
				got[Downpour.layer(i)] += 1
			end
			for n, layer in Downpour.LAYERS do
				assert(math.abs(got[n] / count - layer.share) < 0.03, `layer {n} of {count}: {got[n]}`)
			end
		end
	end,

	["water runs off the edge of a roof"] = function()
		local down = below({ GROUND, legs.box(-20, 0, -20, 20, 14, 40) })
		local edge = Downpour.edge(down, -3, 2, EAST)
		assert(edge, "no edge found")
		assert(math.abs(edge.a.X - 0.12) < 0.15 and math.abs(edge.b.X - 0.12) < 0.15, `at {edge.a}, {edge.b}`)
		assert(math.abs(edge.a.Y - 14) < 0.01 and math.abs(edge.floor) < 0.01)
	end,

	["not off walls, kerbs, cars or from below"] = function()
		local wall = below({ GROUND, legs.box(-1, 0, -20, 1, 14, 40) })
		assert(Downpour.edge(wall, -0.5, 0, EAST) == nil, "off a wall")
		local car = below({ GROUND, legs.box(-20, 0, -20, 20, 5, 40) })
		assert(Downpour.edge(car, -3, 0, EAST) == nil, "off a car")
		local roof = below({ GROUND, legs.box(0, 0, -20, 20, 14, 40) })
		assert(Downpour.edge(roof, -3, 0, EAST) == nil, "up a wall")
		assert(Downpour.edge(below({ GROUND }), 0, 0, EAST) == nil, "off flat ground")
	end,

	["a drop reaches the ground when it should"] = function()
		assert(math.abs(Downpour.fallen(Downpour.takes(14)) - 14) < 1e-6)
	end,
	["in the dark rain is seen where light falls on it, and only there"] = function()
		local lit, beamed = Downpour.lit, Downpour.beamed
		assert(lit(Vector3.new(0, 2, 0)) == 0, "above the shade")
		assert(lit(Vector3.new(0, -2, 0)) > 0.5 and lit(Vector3.new(4, -4, 0)) > 0.15)
		assert(lit(Vector3.new(0, -13, 0)) == 0)
		local look = Vector3.new(0, 0, -1)
		assert(beamed(look * 4, look, 24) > 0.5 and beamed(look * 20, look, 24) > 0.05)
		assert(beamed(Vector3.new(4, 0, -4), look, 24) == 0, "beside the beam")
		assert(beamed(-look * 4, look, 24) == 0 and beamed(look * 40, look, 24) == 0)
	end,
}
