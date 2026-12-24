--!strict
-- The edge of the map: an old border fence with holes in it and signs that say
-- what waits behind (Plan.border), and the weir in the far west of the canal.
local Dice = require("../Dice")
local Ground = require("../Ground")
local Plan = require("../Plan")
local Shell = require("../Shell")
local Sketch = require("../Sketch")

local LONG = 14 -- studs, one piece of fence
local SIGNS = 8 -- pieces of fence from sign to sign

local Border = {
	zone = "Border",
	bounds = { x0 = -1000, z0 = -1000, x1 = 1000, z1 = 1000 },
	middle = { 0, 0 },
}

local STONE: Sketch.Colour = { 168, 166, 158 }

local function fence(s: Sketch.Sketch)
	local r = Dice(17)
	-- `turn` makes a piece's front face the map.
	for _, side in
		{
			{ name = "north", turn = 0, x = 0, z = -1 },
			{ name = "south", turn = 180, x = 0, z = 1 },
			{ name = "west", turn = 90, x = -1, z = 0 },
			{ name = "east", turn = -90, x = 1, z = 0 },
		}
	do
		local count = math.floor(Plan.HALF * 2 / LONG)
		for i = 1, count do
			local along = -Plan.HALF + (i - 0.5) * LONG
			local function at(out: number): (number, number)
				return if side.x == 0 then along else side.x * (Plan.HALF + out),
					if side.z == 0 then along else side.z * (Plan.HALF + out)
			end
			local x, z = at(1)
			local y = Ground.height(x, z)
			if Ground.offRoad(x, z) < 6 or y < Ground.WATER + 1 then
				continue -- the road goes on, and so does the canal
			end
			if r.between(0, 1) < 0.78 then
				s:prop("border_fence", x, y, z, side.turn + r.between(-3, 3))
			end
			if i % SIGNS == 4 then
				local sx, sz = at(-1.5)
				s:prop(
					`sign_{Plan.border[side.name]}`,
					sx,
					Ground.height(sx, sz),
					sz,
					side.turn + r.between(-8, 8)
				)
			end
		end
	end
	-- Every road out has its own pair.
	for _, road in Plan.roads do
		for _, p in { road.points[1], road.points[#road.points] } do
			local x, z = p[1], p[2]
			for _, side in { "north", "south", "west", "east" } do
				local far = ({ north = -z, south = z, west = -x, east = x } :: any)[side]
				if far < Plan.HALF then
					continue
				end
				local turn = ({ north = 0, south = 180, west = 90, east = -90 } :: any)[side]
				local off = road.width / 2 + 5
				for _, k in { -1, 1 } do
					local sx = if side == "north" or side == "south" then x + k * off else x
					local sz = if side == "north" or side == "south" then z else z + k * off
					s:prop(`sign_{Plan.border[side]}`, sx, Ground.height(sx, sz), sz, turn)
				end
				for _, k in { -0.5, 0.5 } do
					local bx = if side == "north" or side == "south" then x + k * road.width * 0.6 else x
					local bz = if side == "north" or side == "south" then z else z + k * road.width * 0.6
					s:prop(
						"concrete_barrier",
						bx,
						0,
						bz,
						(if side == "north" or side == "south" then 0 else 90) + k * 20
					)
				end
			end
		end
	end
end

-- Five gates between piers, a walkway over them from bank to bank.
local function weir(s: Sketch.Sketch)
	local x, north, south = -972, 676, 778
	local top = 0.1
	s:box("concrete", STONE, { x - 5, top - 1.4, north }, { x + 5, top, south })
	for i = 0, 5 do
		local z = 686 + i * 16
		s:box("concrete", STONE, { x - 11, -20, z - 1 }, { x + 9, top - 1.4, z + 1 })
		s:box("concrete", STONE, { x - 11, top - 1.4, z - 1 }, { x - 5.02, top + 0.8, z + 1 })
	end
	for i = 0, 4 do
		s:prop("sluice_gate", x - 6.4, top, 694 + i * 16, 90)
	end
	-- Banks held by walls, and a railing on the side the water falls away.
	for _, z in { north - 1, south + 1 } do
		s:box("concrete", STONE, { x - 16, -20, z - 1 }, { x + 14, top - 0.2, z + 1 })
	end
	s:box("steel", STONE, { x + 4.7, top, north }, { x + 4.9, top + 3.2, south }, { clear = 1 })
	for _, up in { 1.6, 3.1 } do
		s:box(
			"steel",
			{ 92, 96, 98 },
			{ x + 4.72, top + up - 0.08, north },
			{ x + 4.88, top + up + 0.08, south },
			{ solid = false }
		)
	end
	for z = north + 0.2, south, 5.08 do
		s:box(
			"steel",
			{ 92, 96, 98 },
			{ x + 4.7, top, z - 0.1 },
			{ x + 4.9, top + 3.1, z + 0.1 },
			{ solid = false }
		)
	end
	for _, z in { 703, 751 } do
		s:mark("Hum", x + 6, -3, z, { Sound = "weir" })
	end
	local y = Shell.yard(s, "Canal weir")
	y.put("weir_board", x + 11, 672, 30)
	y.put("garden_shed", x + 20, 662, -20)
	y.put("lamp_post", x - 13, 672, 90)
	s:light(x - 8, 24, 672, 50, 1, { 255, 226, 186 })
	y.put("oil_drum", x + 14, 659)
	y.put("pallet", x + 13, 664.5, 20)
	y.put("jersey_barrier", x - 4, 660, 8)
	local r = Dice(23)
	for i = 0, 4 do
		s:overlay(
			r.pick({ "crack0", "crack1", "dirt" }),
			x,
			top + 0.03 + i * 0.002,
			686 + i * 20,
			9,
			9,
			"up",
			r.between(0, 360)
		)
	end
end

function Border.build(): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	fence(s)
	weir(s)
	return s
end

return Border
