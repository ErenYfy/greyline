--!strict
-- What grows and lies along the canal: reeds at the water's edge, weeds above.
local Dice = require("./Dice")
local Ground = require("./Ground")
local Plan = require("./Plan")
local Sketch = require("./Sketch")

local Bank = {}

-- The canal's middle at `x`.
local function middle(x: number): number
	local points = Plan.canal.points
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		if x <= b[1] then
			return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1])
		end
	end
	return points[#points][2]
end

-- Where the ground comes out of the water; `side` is -1 for the north bank, 1 for the south.
function Bank.edge(x: number, side: number): number
	local z = middle(x) + side * (Plan.canal.width / 2 - 8)
	while Ground.height(x, z) < Ground.WATER do
		z += side * 0.5
	end
	return z
end

-- Reeds and weeds from x0 to x1 on one bank, in clumps with gaps between.
function Bank.grow(s: Sketch.Sketch, r: Dice.Dice, side: number, x0: number, x1: number)
	local x = x0 + r.between(0, 6)
	while x < x1 do
		local z = Bank.edge(x, side) - side * r.between(-0.6, 1.4)
		s:prop(
			"reeds",
			x,
			math.max(Ground.height(x, z), Ground.WATER - 1.2),
			z,
			r.between(0, 360),
			r.between(0.8, 1.2)
		)
		if r.between(0, 1) < 0.6 then
			local wx, wz = x + r.between(-4, 4), z + side * r.between(5, 12)
			s:prop(
				if r.between(0, 1) < 0.6 then "weed" else "shrub",
				wx,
				Ground.height(wx, wz) - 0.1,
				wz,
				r.between(0, 360),
				r.between(0.6, 1.1)
			)
		end
		x += if r.between(0, 1) < 0.25 then r.between(14, 26) else r.between(4, 7)
	end
end

return Bank
