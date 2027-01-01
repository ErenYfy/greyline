--!strict
local harness = require("./harness")
local Muffling = harness.shared("Muffling")
local Vector3 = harness.Vector3

type Box = { lo: any, hi: any, wall: number? }

-- The first face of any box along a line, like a ray in Roblox: what it starts in doesn't count.
local function among(boxes: { Box }): any
	return function(from: any, move: any): (any, number?)
		local best, found: Box? = 1, nil
		for _, box in boxes do
			local enter, leave = -math.huge, math.huge
			for _, axis in { "X", "Y", "Z" } do
				local o, d = from[axis], move[axis]
				if math.abs(d) < 1e-9 then
					if o < box.lo[axis] or o > box.hi[axis] then
						enter = math.huge
					end
				else
					local a, b = (box.lo[axis] - o) / d, (box.hi[axis] - o) / d
					enter, leave = math.max(enter, math.min(a, b)), math.min(leave, math.max(a, b))
				end
			end
			if enter <= leave and enter >= 0 and enter <= best then
				best, found = enter, box
			end
		end
		if found == nil then
			return nil, nil
		end
		return from + move * best, found.wall or 1
	end
end

local function box(x0: number, x1: number, z0: number, z1: number, wall: number?): Box
	return { lo = Vector3.new(x0, -5, z0), hi = Vector3.new(x1, 20, z1), wall = wall }
end

local EAR, THERE = Vector3.new(0, 5, 0), Vector3.new(20, 3, 0)

return {
	["behind the back is a little duller, a storey below it booms"] = function()
		local high, mid, low = Muffling.tone(0, false)
		assert(high == 0 and mid == 0 and low == 0)
		local back = Muffling.tone(1, false)
		local _, wall = Muffling.effect(1)
		assert(back < 0 and back > wall / 4, "never like a wall")
		local _, dull, boom = Muffling.tone(0, true)
		assert(dull < 0 and boom > 0)
		assert(Muffling.wall("Glass") < Muffling.wall("Wood") and Muffling.wall("Brick") == 1)
	end,
	["in the open a sound is left alone and costs one look"] = function()
		local looks = 0
		local walls = Muffling.walls(EAR, THERE, function()
			looks += 1
			return nil, nil
		end)
		assert(walls == 0 and looks == 1)
		assert(Muffling.effect(0) == 1)
	end,
	["every wall takes more, up to three"] = function()
		local last = 0
		for count = 1, 3 do
			local boxes = {}
			for i = 1, count do
				table.insert(boxes, box(4 * i, 4 * i + 1, -100, 100))
			end
			local walls = Muffling.walls(EAR, THERE, among(boxes))
			assert(walls == count, `{count} walls count as {walls}`)
			local volume, high = Muffling.effect(walls)
			assert(volume < Muffling.effect(last) and high < 0)
			last = walls
		end
		local many = {}
		for i = 1, 6 do
			table.insert(many, box(2.5 * i, 2.5 * i + 1, -100, 100))
		end
		assert(Muffling.walls(EAR, THERE, among(many)) == 3)
	end,
	["it comes round a corner, but not as clear as straight"] = function()
		local walls = Muffling.walls(EAR, THERE, among({ box(18, 18.5, -100, 1) }))
		assert(walls > 0 and walls < 0.5, `{walls}`)
	end,
	["a window lets more through than brick, a person all of it"] = function()
		assert(Muffling.walls(EAR, THERE, among({ box(10, 10.2, -100, 100, 0.5) })) == 0.5)
		assert(Muffling.walls(EAR, THERE, among({ box(10, 11, -1, 1, 0) })) == 0)
	end,
	["the wall a bullet hits and the floor under a boot don't muffle it"] = function()
		local face = Vector3.new(20, 5, 0)
		assert(Muffling.walls(EAR, face, among({ box(20, 21, -100, 100) })) == 0)
		assert(Muffling.walls(EAR, Vector3.new(21.3, 5, 0), among({ box(20, 21.3, -100, 100) })) == 1)
	end,
	["what is right next to the ears never is"] = function()
		assert(Muffling.walls(EAR, Vector3.new(3, 5, 0), among({ box(1, 2, -100, 100) })) == 0)
	end,
}
