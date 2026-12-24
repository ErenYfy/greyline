--!strict
-- Climbing over low walls, on boxes that lines are drawn through.
local harness = require("./harness")

local Climb = harness.shared("Climb")
local V = harness.Vector3

type Box = { from: any, to: any }

local function box(x: number, y: number, z: number, w: number, h: number, d: number): Box
	return { from = V.new(x, y, z), to = V.new(x + w, y + h, z + d) }
end

-- Like Roblox's: a line that starts inside a box doesn't see it.
local function caster(boxes: { Box })
	return function(from: any, move: any): any
		local best, found = 1, nil
		for _, one in boxes do
			local enter, leave, side = -math.huge, math.huge, nil
			for _, axis in { "X", "Y", "Z" } do
				local a, m = from[axis], move[axis]
				local low, high = one.from[axis], one.to[axis]
				if math.abs(m) < 1e-9 then
					if a < low or a > high then
						enter = math.huge
					end
				else
					local first, second = (low - a) / m, (high - a) / m
					if first > second then
						first, second = second, first
					end
					if first > enter then
						enter, side = first, axis
					end
					leave = math.min(leave, second)
				end
			end
			if enter >= 0 and enter <= leave and enter <= best then
				best = enter
				local n = { X = 0, Y = 0, Z = 0 }
				n[side :: any] = -math.sign(move[side :: any])
				found = { at = from + move * enter, normal = V.new(n.X, n.Y, n.Z) }
			end
		end
		return found
	end
end

local FLOOR = box(-50, -1, -50, 100, 1, 100)
local FEET, LOOK = V.new(0, 0.05, 0), V.new(1, 0, 0)

local function find(...: Box): any
	return Climb.find(caster({ FLOOR, ... }), FEET, LOOK)
end

return {
	["a thin wall is gone over, a crate is stood on"] = function()
		local wall = find(box(1.4, 0, -5, 0.6, 3.5, 10))
		assert(wall and wall.to.X > 3 and math.abs(wall.top.Y - 3.65) < 0.01, "wall")
		local crate = find(box(1.4, 0, -5, 6, 3, 10))
		assert(crate and crate.to.X > 3 and crate.to.Y >= 3 and crate.to.Y < 3.3, "crate")
	end,
	["not too low, too high, too far or into a wall"] = function()
		assert(find() == nil)
		assert(find(box(1.4, 0, -5, 1, 1, 10)) == nil, "a jump does it")
		assert(find(box(1.4, 0, -5, 1, 5, 10)) == nil, "high")
		assert(find(box(1.4, 0, -5, 1, 20, 10)) == nil, "very high")
		assert(find(box(3, 0, -5, 1, 3, 10)) == nil, "far")
		assert(find(box(1.4, 0, -5, 2, 3, 10), box(3.4, 0, -5, 1, 12, 10)) == nil, "wall behind")
		assert(find(box(1.4, 0, -5, 1, 3, 10), box(-1, 6, -5, 1.5, 1, 10)) == nil, "ceiling")
	end,
	["not over a rail with a deep drop behind it"] = function()
		local roof, rail = box(-50, -1, -5, 51.8, 1, 10), box(1.4, 0, -5, 0.4, 3.5, 10)
		for depth, ok in { [6] = true, [30] = false } do
			local ground = box(-50, -depth - 1, -50, 100, 1, 100)
			assert((Climb.find(caster({ roof, rail, ground }), FEET, LOOK) ~= nil) == ok, tostring(depth))
		end
	end,
	["through a window, but not a narrow one"] = function()
		local sill = box(1.4, 0, -5, 0.6, 3, 10)
		assert(find(sill, box(1.4, 6.5, -5, 0.6, 6, 10)), "open")
		assert(find(sill, box(1.4, 5, -5, 0.6, 6, 10)) == nil, "narrow")
	end,
	["the way goes up before it goes across and never through the wall"] = function()
		local way = find(box(1.4, 0, -5, 0.6, 3.5, 10))
		local before = Climb.at(way, 0)
		assert((before - way.from).Magnitude < 0.001)
		for i = 1, 60 do
			local now = Climb.at(way, i / 60)
			assert(now.X >= before.X and now.Y >= before.Y)
			-- The front of the body, half a stud ahead, only once the feet are over.
			if now.X + 0.5 > 1.4 then
				assert(now.Y > 3.5, `{now.X} {now.Y}`)
			end
			before = now
		end
		assert((before * V.new(1, 0, 1) - way.to * V.new(1, 0, 1)).Magnitude < 0.001)
		assert(Climb.duck(0) == 0 and math.abs(Climb.duck(1)) < 0.001 and Climb.duck(0.5) < -1)
	end,
}
