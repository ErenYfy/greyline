--!strict
-- The shelter round the stations of the hideout: ground, floors, stairs, walls,
-- pillars, rails and ceilings, in three looks.
local Cellar = require("./Cellar")
local Draw = require("./Draw")
local Sketch = require("../Map/Sketch")
local Spots = require("./Spots")

type Part = Draw.Part
type Colour = Draw.Colour

local RAW, EDGE, STEEL, GOLD = Draw.RAW, Draw.EDGE, Draw.STEEL, Draw.GOLD
local HIGH, TOP, WIDE, DEEP = Spots.HIGH, Spots.TOP, Spots.WIDE, Spots.DEEP
local HALL, RANGE, WING, BREACH = Spots.HALL, Spots.RANGE, Spots.WING, Spots.BREACH
local UP, DECK, PIT = Spots.UP, Spots.DECK, Spots.PIT
local DOOR = { from = 50, to = 55, low = 0, high = 8 } -- from the range to the rooms south of it
local CUT = 17 -- walls end here when looking in from above
local CROWN = 21.3 -- over the vault of the drawn hall

-- What the shared space looks like at each stage.
local FLOORS: { Colour } = { { 128, 124, 114 }, { 146, 144, 136 }, { 176, 174, 166 } }
local WALLS_RAW: { Colour } = { { 138, 134, 124 }, { 172, 170, 162 }, { 206, 208, 202 } }

-- `drawn`: the hall comes as it was drawn in one piece (Cellar). What is here
-- then only stops feet and light: it stays just behind the drawn surfaces, or
-- isn't seen at all.
local function shape(p: Part, stage: number, drawn: boolean)
	local s = p.main
	local top = if drawn then CROWN else TOP
	local unseen = if drawn then 1 else nil
	local ground, raw = FLOORS[stage + 1], WALLS_RAW[stage + 1]
	-- Ground cut open all round, as high as the walls.
	local soil: Colour = { 24, 22, 20 }
	for _, run in
		{
			{ -110, -100, 170, HALL.north - 1 },
			{ -110, HALL.north - 1, -HALL.x - 1, HALL.south + 1 },
			{ WING.to + 1, HALL.north - 1, 170, WING.north },
			{ WING.to + 1, WING.south, 170, HALL.south + 1 },
			{ RANGE.to + 1, -RANGE.z - 1, 170, RANGE.z + 1 },
		}
	do
		s:box("soil", soil, { run[1], -4, run[2] }, { run[3], CUT, run[4] })
	end
	s:box("soil", { 14, 13, 12 }, { -110, -8, HALL.south + 1 }, { 170, -5, 110 })
	p.near:box("soil", soil, { -110, -5, HALL.south + 1 }, { 170, CUT, 100 })
	-- Floors. The platform and the deck are solid down to the ground.
	s:box("concrete", ground, { -48, -4, -8 }, { 48, 0, 6 }, { clear = unseen })
	s:box("concrete", ground, { 24, -4, -36 }, { 48, 0, -8 }, { clear = unseen })
	s:box("concrete", ground, { -48, -4, 6 }, { 26, 0, 30 }, { clear = unseen })
	s:box("concrete", ground, { 26, -4, 6 }, { 48, PIT, 30 }, { clear = unseen })
	s:box("concrete", raw, { -48, -4, -36 }, { 0, UP, -8 }, { clear = unseen })
	s:box("concrete", raw, { 0, -4, -36 }, { 24, DECK, -8 }, { clear = unseen })
	s:box(
		"concrete",
		FLOORS[2],
		{ RANGE.from, -1, WING.north },
		{ RANGE.to, 0, WING.south },
		{ clear = unseen }
	)
	s:box("concrete", ground, { WING.from, -1, HALL.north }, { WING.to, 0, WING.north }, { clear = unseen })
	s:box("concrete", ground, { WING.from, -1, WING.south }, { WING.to, 0, HALL.south }, { clear = unseen })
	-- Stairs: walking follows Spots.floors, so the steps themselves stop nobody.
	for _, stair in Spots.floors do
		local to, axis = stair.to, stair.axis
		if to == nil or axis == nil then
			continue
		end
		local steps = 4
		local across = if axis == "x" then stair.x else stair.z
		local run = (across[2] - across[1]) / steps
		local low = math.min(stair.y, to)
		for i = 1, steps - 1 do
			local k = if to > stair.y then i else i - 1
			local a, b = across[1] + k * run, across[1] + (k + 1) * run
			local y = low + math.abs(to - stair.y) * (if to > stair.y then i else steps - i) / steps
			local from, till = { a, low - 0.5, stair.z[1] }, { b, y, stair.z[2] }
			if axis == "z" then
				from, till = { stair.x[1], low - 0.5, a }, { stair.x[2], y, b }
			end
			s:box("concrete", raw, from, till, { solid = false, clear = unseen })
		end
	end
	-- Outside walls, the upper end only when standing inside.
	local skin: Sketch.Skin = { surface = "concrete", colour = raw, thick = 1 }
	for _, half in { { s, -4, CUT }, { p.lid, CUT, top } } :: { any } do
		local sketch, low, high = half[1], half[2], half[3]
		local front = if low < 0 then p.near else p.lid
		local wide, north, south = HALL.x, HALL.north, HALL.south
		sketch:wall({
			along = "x",
			from = -wide - 1,
			to = wide + 1,
			at = north - 1,
			low = low,
			high = high,
			skins = { skin },
		})
		front:wall({
			along = "x",
			from = -wide - 1,
			to = wide + 1,
			at = south,
			low = low,
			high = high,
			skins = { skin },
		})
		sketch:wall({
			along = "z",
			from = north,
			to = south,
			at = -wide - 1,
			low = low,
			high = high,
			skins = { skin },
		})
		sketch:wall({
			along = "z",
			from = north,
			to = south,
			at = wide,
			low = low,
			high = high,
			skins = { skin },
			holes = if low < 0
				then {
					{ from = BREACH.from, to = BREACH.to, low = 0, high = BREACH.high },
					{ from = -5, to = 5, low = 0, high = 9.4 },
				}
				else nil,
		})
	end
	-- The range, with a door to the rooms south of it, and round the wings.
	local function wall(
		sketch: Sketch.Sketch,
		along: "x" | "z",
		from: number,
		to: number,
		at: number,
		high: number,
		holes: { Sketch.Hole }?
	)
		sketch:wall({
			along = along,
			from = from,
			to = to,
			at = at,
			low = 0,
			high = high,
			skins = { skin },
			holes = holes,
		})
	end
	wall(s, "x", RANGE.from, RANGE.to, -RANGE.z - 1, HIGH)
	wall(s, "x", RANGE.from, RANGE.to, RANGE.z, HIGH, { DOOR })
	wall(s, "z", -RANGE.z - 1, RANGE.z + 1, RANGE.to, HIGH)
	wall(s, "x", WING.from, WING.to + 1, HALL.north - 1, CUT)
	wall(p.near, "x", WING.from, WING.to + 1, HALL.south, CUT)
	wall(s, "z", HALL.north, WING.north, WING.to, CUT)
	wall(s, "z", WING.south, HALL.south, WING.to, CUT)
	-- Low partitions between the stations, higher at the back.
	local function fin(
		along: string,
		at: number,
		from: number,
		till: number,
		low: number,
		high: number,
		clear: number?
	)
		if along == "z" then
			s:box("concrete", raw, { at - 0.4, low, from }, { at + 0.4, high, till }, { clear = clear })
			s:box(
				"paint",
				if stage > 1 then GOLD else EDGE,
				{ at - 0.5, high, from },
				{ at + 0.5, high + 0.15, till },
				{ solid = false, clear = clear }
			)
		else
			s:box("concrete", raw, { from, low, at - 0.4 }, { till, high, at + 0.4 }, { clear = clear })
			s:box(
				"paint",
				if stage > 1 then GOLD else EDGE,
				{ from, high, at - 0.5 },
				{ till, high + 0.15, at + 0.5 },
				{ solid = false, clear = clear }
			)
		end
	end
	for _, each in
		{ { -24, UP, UP + 8, UP + 3.2 }, { 0, UP, DECK + 7, DECK + 3.2 }, { 24, 0, DECK + 7, DECK + 3.2 } }
	do
		fin("z", each[1], -36, -25, each[2], each[3])
		fin("z", each[1], -25, -16, each[2], each[4])
	end
	fin("x", 6, -48, -37, 0, 8)
	fin("x", 6, -37, -28, 0, 3.2)
	fin("x", 6, 37, 48, PIT, 7)
	fin("x", 6, 28, 37, PIT, 3.2)
	fin("x", 13.6, 49, 60, 0, 8, unseen) -- washroom
	fin("x", 17.4, 73, 81, 0, 8, unseen) -- between scrubber and hatch
	fin("z", 65.8, -36, -28.4, 0, 8, unseen) -- between gym and guns
	-- Pillars, cut off when looking in from above.
	for _, at in
		{
			{ -24, -14, UP },
			{ 0, -14, UP },
			{ 24, -14, 0 },
			{ -26, 6, 0 },
			{ 26, 6, PIT },
			{ -11, 9, 0 },
			{ 13, 9, 0 },
		}
	do
		local x, z = at[1], at[2]
		s:box("concrete", raw, { x - 0.9, at[3], z - 0.9 }, { x + 0.9, 9, z + 0.9 })
		p.lid:box("concrete", raw, { x - 0.9, 9, z - 0.9 }, { x + 0.9, TOP, z + 0.9 })
		if stage > 0 then
			local low = math.max(at[3], if x == 0 then DECK elseif x == 26 then 0 else at[3])
			s:box(
				"paint",
				if stage > 1 then GOLD else { 96, 104, 92 },
				{ x - 1, low, z - 1 },
				{ x + 1, low + 3, z + 1 },
				{ solid = false }
			)
		end
	end
end

-- A steel rail along the edge of a higher floor.
local function rail(
	s: Sketch.Sketch,
	stage: number,
	x0: number,
	z0: number,
	x1: number,
	z1: number,
	y: number,
	clear: number?
)
	local surface = if stage == 0 then "rust" else "paint"
	local colour: Colour = if stage == 0 then { 120, 84, 60 } elseif stage == 1 then STEEL else GOLD
	local long = math.max(x1 - x0, z1 - z0)
	local alongX = x1 - x0 > z1 - z0
	for _, high in { 1.7, 3.2 } do
		s:box(
			surface,
			colour,
			{ x0 - 0.1, y + high - 0.2, z0 - 0.1 },
			{ x1 + 0.1, y + high, z1 + 0.1 },
			{ solid = high > 3, clear = clear }
		)
	end
	local posts = math.max(1, math.ceil(long / 5))
	for i = 0, posts do
		local x = x0 + (if alongX then (x1 - x0) * i / posts else 0)
		local z = z0 + (if alongX then 0 else (z1 - z0) * i / posts)
		s:box(surface, colour, { x - 0.12, y, z - 0.12 }, { x + 0.12, y + 3.2, z + 0.12 }, { clear = clear })
	end
end

local function rails(s: Sketch.Sketch, stage: number, clear: number?)
	rail(s, stage, -47.8, -8.3, -28.2, -8.3, UP, clear)
	rail(s, stage, -17.8, -8.3, -0.2, -8.3, UP, clear)
	rail(s, stage, 0.2, -8.3, 23.7, -8.3, DECK, clear)
	rail(s, stage, 23.7, -15.6, 23.7, -8.3, DECK, clear)
	rail(s, stage, 25.7, 7.4, 25.7, 14.3, 0, clear)
	rail(s, stage, 25.7, 21.7, 25.7, 29.8, 0, clear)
end

-- Ceilings: low over the stations, high over the middle, and what hangs there.
local function above(p: Part, stage: number, drawn: boolean)
	local s, raw = p.lid, WALLS_RAW[stage + 1]
	local top = if drawn then CROWN else TOP
	s:box("concrete", raw, { -49, top, -37 }, { 49, top + 1, 31 })
	s:box("concrete", RAW, { 49, HIGH, -RANGE.z - 1 }, { RANGE.to + 1, HIGH + 1, RANGE.z + 1 })
	for _, wing in { { HALL.north - 1, WING.north }, { WING.south, HALL.south + 1 } } do
		s:box("concrete", raw, { WING.from, HIGH, wing[1] }, { WING.to + 1, HIGH + 1, wing[2] })
	end
	for _, spot in Spots.spots do
		if spot.wide then -- a small one, in the open
			continue
		end
		local ax, az = Spots.at(spot, -WIDE, 0)
		local bx, bz = Spots.at(spot, WIDE, DEEP)
		local low = spot.y + HIGH
		local x0, x1 = math.min(ax, bx), math.max(ax, bx)
		local z0, z1 = math.min(az, bz), math.max(az, bz)
		s:box("concrete", raw, { x0, low, z0 }, { x1, top, z1 })
		-- Its name over the front.
		local x, z = Spots.at(spot, 0, if drawn then -0.12 else -0.05)
		s:prop(`sign_{spot.id}`, x, low + (if spot.y == DECK then 0.4 else 1.3), z, spot.turn, 1.6)
		if stage > 1 then
			local gx, gz = Spots.at(spot, -WIDE, 0)
			local hx, hz = Spots.at(spot, WIDE, -0.12)
			s:box(
				"paint",
				GOLD,
				{ math.min(gx, hx), low, math.min(gz, hz) },
				{ math.max(gx, hx), low + 0.3, math.max(gz, hz) },
				{ solid = false }
			)
		end
	end
	if drawn then
		return
	end
	for x = -39, 39, 13 do
		s:box("concrete", EDGE, { x - 0.8, TOP - 1.4, -14 }, { x + 0.8, TOP, 30 })
	end
	for x = -42, 42, 12 do
		s:prop("ceiling_pipes", x, TOP - 1.4, -10)
		s:prop("cable_tray", x, TOP - 1.4, 3)
	end
	for x = -32, 34, 12 do
		s:prop("vent_duct", x, TOP - 1.4, 21)
	end
end

-- Paint on the shared walls, `high` studs up from the floor.
local function coat(p: Part, surface: string, colour: Colour, low: number, high: number, thick: number)
	local s = p.main
	local look: { solid: boolean?, clear: number?, turn: { number }? } = { solid = false }
	for _, x in { -48, 48 - thick } do
		if x < 0 then
			s:box(surface, colour, { x, low, -8 }, { x + thick, high, 5.6 }, look)
			continue
		end
		for _, run in
			{ { -14, BREACH.from, 0 }, { BREACH.from, BREACH.to, BREACH.high }, { BREACH.to, -5, 0 } }
		do
			local from = math.max(low, run[3])
			if high > from then
				s:box(surface, colour, { x, from, run[1] }, { x + thick, high, run[2] }, look)
			end
		end
	end
	p.near:box(surface, colour, { -26, low, 30 - thick }, { 26, high, 30 }, look)
	-- The rooms behind the east wall.
	local top = math.min(high, HIGH)
	for _, wing in { { HALL.north, WING.north }, { WING.south, HALL.south } } do
		if low >= HIGH then
			break
		end
		local north, south = wing[1], wing[2]
		local x0, x1 = WING.from, WING.to
		local function face(from: { number }, to: { number }, sketch: Sketch.Sketch?)
			if to[2] > from[2] then
				(sketch or s):box(surface, colour, from, to, look)
			end
		end
		if south == WING.north then -- round the hole in the wall
			face({ x0, low, north }, { x0 + thick, top, BREACH.from })
			face({ x0, math.max(low, BREACH.high), BREACH.from }, { x0 + thick, top, BREACH.to })
			face({ x0, low, BREACH.to }, { x0 + thick, top, south })
			face({ x0, low, north }, { x1, top, north + thick })
			face({ x0, low, south - thick }, { x1, top, south })
		else -- and round the door from the range
			face({ x0, low, north }, { x0 + thick, top, south })
			face({ DOOR.to, low, north }, { x1, top, north + thick })
			face({ DOOR.from, math.max(low, DOOR.high), north }, { DOOR.to, top, north + thick })
			face({ x0, low, south - thick }, { x1, top, south }, p.near)
		end
		face({ x1 - thick, low, north }, { x1, top, south })
	end
	-- The front of the platform and of the deck.
	if low < UP then
		s:box(surface, colour, { -48, low, -8 }, { -28, math.min(high, UP), -8 + thick }, look)
		s:box(surface, colour, { -18, low, -8 }, { 0, math.min(high, UP), -8 + thick }, look)
	end
	if low < DECK then
		s:box(surface, colour, { 0, low, -8 }, { 24, math.min(high, DECK), -8 + thick }, look)
		s:box(surface, colour, { 24, low, -14 }, { 24 + thick, math.min(high, DECK), -8 }, look)
	end
end

-- Dirt that sweeping takes away.
local function filth(p: Part)
	local s = p.main
	for i, at in
		{ { -36, 2 }, { -16, 6 }, { 6, 4 }, { 30, 1 }, { -14, 20 }, { 4, 21 }, { 17, 13 }, { 36, -9 } }
	do
		s:overlay("dirt", at[1], 0.03, at[2], 20, 17, "up", i * 47)
	end
	s:overlay("oil", 8, 0.04, 14, 11, 9, "up", 30)
	s:overlay("oil", -20, 0.04, 12, 8, 7, "up", 110)
	s:overlay("dirt", -14, UP + 0.03, -11, 18, 5, "up")
	for _, x in { -40, -8, 14 } do
		s:overlay("leak", x, if x > 0 then 2.4 else 1.2, -7.96, 7, if x > 0 then 4.6 else 2.2, "south")
	end
	s:overlay("leak", -47.96, 13, 0, 9, 7, "east")
	s:overlay("leak", 47.96, 13, -8, 6, 8, "west")
end

-- What is always there, and what others left behind.
local function rest(p: Part, stage: number, drawn: boolean)
	local s, lid = p.main, p.lid
	local wall = if drawn then 47.88 else 47.95
	lid:prop("sign_way_out", -wall, 11.4, 0, 90)
	lid:prop("sign_range", wall, 10.6, 0, -90)
	-- One lamp by the door has its own battery.
	p.fire:prop("wall_lamp", -47.9, 9.4, 5, 90)
	p.fire:light(-45, 9, 5, 34, 0.7, { 196, 214, 236 })
	if drawn then
		if stage > 0 then
			s:prop("kit_stand", -45.6, 0, -12, 90)
		end
		return
	elseif stage == 0 then
		filth(p)
		s:prop("rubble", 36, 0, -3, 200)
		s:prop("rubble", -24, 0, 2, 20)
		s:prop("oil_drum", 20.6, 0, 3, 40)
		s:prop("oil_drum", 22.4, 0, 5, 90)
		s:prop("plank_loose", -4, 0, 2, 70)
		s:prop("cable_reel", 30, 0, -15.6, 30, 0.7)
		return
	end
	s:prop("kit_stand", -45.6, 0, -12, 90)
	if stage == 1 then
		s:prop("oil_drum", 22, 0, 3.6, 40)
		s:prop("pallet", 2, 0, -5.4, 4)
		s:prop("wood_crate", 2, 0.62, -5.4, 14)
		s:overlay("dirt", -26, 0.03, 0, 18, 14, "up", 20)
		s:overlay("dirt", 14, 0.03, 4, 18, 13, "up", 80)
	else
		s:prop("ammo_boxes", 32, 0, 4.3, 180)
	end
end

-- Everything that isn't a station. It gets better with all of them together,
-- see Place.
local function shell(stage: number, drawn: boolean?): Part
	local p = Draw.part()
	local whole = drawn == true
	shape(p, stage, whole)
	rails(p.main, stage, if whole then 1 else nil)
	above(p, stage, whole)
	if whole then
		Cellar.hall(p, stage)
	elseif stage == 1 then
		coat(p, "paint", { 78, 92, 86 }, 0, 4.4, 0.06)
		coat(p, "paint", { 48, 58, 54 }, 4.4, 4.6, 0.08)
	elseif stage == 2 then
		coat(p, "paint", { 52, 66, 66 }, 0, 4.4, 0.06)
		coat(p, "paint", GOLD, 4.4, 4.6, 0.08)
		coat(p, "plaster", { 214, 210, 196 }, 4.6, 16, 0.06)
		-- A coated floor with ways marked on it.
		p.main:box("paint", { 88, 98, 94 }, { -26, -0.1, -3.1 }, { 26, 0.03, 30 }, { solid = false })
		for _, line in
			{
				{ -46, -3.4, 47, -3.1 },
				{ -46, 3.4, -26, 3.7 },
				{ 26, 3.4, 47, 3.7 },
			}
		do
			p.main:box("paint", GOLD, { line[1], 0, line[2] }, { line[3], 0.05, line[4] }, { solid = false })
		end
	end
	rest(p, stage, whole)
	return p
end

return shell
