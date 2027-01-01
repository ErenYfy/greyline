--!strict
-- The hideout seen from above: where the camera stands, what is cut away, and what
-- tells the rooms apart. What is built lies in the light, what isn't in the shade.
-- None of this is there once you are down in it.
--
-- The engine draws no lamp that is this far from the eye (seen in Studio, copy 26).
-- So all light here is Ambient and the sun, which reach everywhere, and the shade
-- comes from dark panes that hang in front of the rooms.
local Sketch = require("../Map/Sketch")
local Spots = require("./Spots")

type Colour = Sketch.Colour

-- A dark pane between the eye and a piece of floor. `id` is of the station it dims.
export type Pane = { id: string?, at: { number }, size: { number }, clear: number }

-- `built`: how many levels it has. `busy`: somebody works on its next one.
export type Room = { built: number, busy: boolean, known: boolean }

local View = {}

-- From far away through a long lens, so walls stand upright and no room looks
-- bigger than another. Room is left below for a row of tiles (HideoutLayout).
View.EYE = Vector3.new(16, 232, 172)
View.AT = Vector3.new(16, 0, -1.5)
View.FIELD = 20

-- In Studio Ambient 92/98/110 at 0.35 left a floor at 19 of 255: this is about five times as bright.
View.AMBIENT = { 205, 208, 214 } :: Colour
local EXPOSURE = 1.8
local PALER = { 0.7, 1.5 } -- less of it as walls and floors get their white paint (Place.stage)
View.SUN = 1 -- Brightness
View.HOUR = 10.4 -- so it comes from the side a little and walls look like walls

local CUT = 17 -- where the walls end (Shell)
local TOP: Colour = { 96, 94, 88 } -- the cut through a wall; seen from above it must not glare
local LIP = 1 -- what is left of the south wall
local HALL, RANGE, WING, PIT = Spots.HALL, Spots.RANGE, Spots.WING, Spots.PIT

-- How clear the pane is before each: 1 is no pane at all.
local OPEN = 0.6 -- the hall while none of its small stations is built
local BARE = 0.36 -- nobody has touched it
local BUSY = 0.8 -- somebody works on it
local HANG = 40 -- how high they hang, above everything

-- Above this one looks in from outside: no ceilings, no south wall. Everybody who
-- stands anywhere in it has their eyes below.
View.LOW = 12

function View.exposure(stage: number): number
	return EXPOSURE - (PALER[stage] or 0)
end

-- How much of the light down here goes while the generator doesn't run. Before there is
-- one it is dusky between the lanterns, so the first lamps are worth something; in a
-- finished hideout an outage must be felt. Fires and lanterns are what one sees by.
View.GLOOM = { 54, 58, 76 } :: Colour
View.OUTAGE = 0.35 -- and from above, where no lamp is seen, so much exposure
local MISSED = { 0.3, 0.7, 1 } -- from stage 0 on
function View.gloom(stage: number, on: boolean): number
	return if on then 0 else MISSED[stage + 1] or 0
end

-- How much one is above it all: 0 inside, 1 where the whole place is to be seen.
function View.aloft(y: number): number
	return math.clamp((y - View.LOW) / 90, 0, 1)
end

-- What a look is at: a point, how far off it is, and from which side.
local NEAR = 14 -- studs, for somebody down in it
local function look(at: CFrame): (Vector3, number, number, number)
	local eye, way = at.Position, at.LookVector
	local far = if eye.Y > View.LOW and way.Y < -0.2 then eye.Y / -way.Y else NEAR
	return eye + way * far, far, math.atan2(-way.X, -way.Z), math.asin(math.clamp(way.Y, -1, 1))
end

-- On the way from one look to another, `share` of it. The camera swings round what
-- it looks at while it comes nearer, so a room stays in sight all the way down, and
-- every step brings it nearer by as much as the last.
function View.way(from: CFrame, to: CFrame, share: number): CFrame
	local a, farA, yawA, pitchA = look(from)
	local b, farB, yawB, pitchB = look(to)
	local turn = (yawB - yawA + math.pi) % (2 * math.pi) - math.pi
	local far = farA * (farB / farA) ^ share
	-- The point moves on as fast as the nearing lets one see it move.
	local moved = if math.abs(farA - farB) < 1 then share else (farA - far) / (farA - farB)
	local rest = CFrame.fromOrientation(pitchA + (pitchB - pitchA) * share, yawA + turn * share, 0)
	return rest + a:Lerp(b, moved) - rest.LookVector * far
end

-- Seconds it takes.
function View.time(from: Vector3, to: Vector3): number
	return math.clamp(0.45 + (from - to).Magnitude / 320, 0.6, 1.3)
end

-- Where a point is on the floor (y = 0) as the eye sees it.
local function seen(x: number, y: number, z: number): (number, number)
	local k = View.EYE.Y / (View.EYE.Y - y)
	return View.EYE.X + (x - View.EYE.X) * k, View.EYE.Z + (z - View.EYE.Z) * k
end

type Box = { x0: number, x1: number, z0: number, z1: number }
type Area = Box & { high: number, back: number, near: number } -- its walls, the north one, the south one

-- The panes. Rooms that aren't in `rooms` are not known yet.
function View.shade(rooms: { [string]: Room }): { Pane }
	local wide = HALL.x
	local low = Spots.HIGH -- of the range's walls
	local areas: { Area } = {
		{ x0 = -wide, x1 = wide, z0 = HALL.north, z1 = HALL.south, high = CUT, back = CUT, near = 0 },
		{ x0 = WING.from, x1 = WING.to, z0 = WING.south, z1 = HALL.south, high = CUT, back = low, near = 0 },
		{ x0 = RANGE.from, x1 = RANGE.to, z0 = -RANGE.z, z1 = RANGE.z, high = low, back = low, near = low },
	}
	if rooms.gym and rooms.gym.known then
		local north: Area = {
			x0 = WING.from,
			x1 = WING.to,
			z0 = HALL.north,
			z1 = WING.north,
			high = CUT,
			back = CUT,
			near = low,
		}
		table.insert(areas, north)
	end
	-- The hall gets lighter with every small station in it. Panes of their own would
	-- only make it a chessboard.
	local small, done = 0, 0
	for _, spot in Spots.spots do
		if spot.wide and spot.x < wide then
			local room = rooms[spot.id]
			small, done = small + 1, done + (if room and room.built > 0 then 1 else 0)
		end
	end
	local open = OPEN + (0.92 - OPEN) * done / small
	local list: { Pane } = {}
	local k = (View.EYE.Y - HANG) / View.EYE.Y
	for _, area in areas do
		-- The walls round it count as its own, up to where they are cut.
		local left, right = seen(area.x0, area.high, 0), seen(area.x1, area.high, 0)
		local _, back = seen(0, area.back, area.z0)
		local _, front = seen(0, area.near, area.z1)
		local cuts: { [string]: { number } } = { x = { left, right }, z = { back, front } }
		local boxes: { { id: string, clear: number, box: Box } } = {}
		for _, spot in Spots.spots do
			local room = rooms[spot.id]
			local half, deep = Spots.size(spot)
			local ax, az = Spots.at(spot, -half, 0)
			local bx, bz = Spots.at(spot, half, deep)
			local mx, mz = (ax + bx) / 2, (az + bz) / 2
			-- The range is a hall of its own, seen from its door.
			if spot.id == "range" then
				if area.high ~= low then
					continue
				end
				ax, bx, az, bz = area.x0, area.x1, area.z0, area.z1
			elseif mx < area.x0 or mx > area.x1 or mz < area.z0 or mz > area.z1 then
				continue
			end
			if room == nil or not room.known or (spot.wide and spot.x < wide and spot.id ~= "range") then
				continue
			end
			local x0, z0 = seen(math.min(ax, bx), spot.y, math.min(az, bz))
			local x1, z1 = seen(math.max(ax, bx), spot.y, math.max(az, bz))
			local box = {
				x0 = if math.min(ax, bx) <= area.x0 + 0.5 then left else x0,
				x1 = if math.max(ax, bx) >= area.x1 - 0.5 then right else x1,
				z0 = if math.min(az, bz) <= area.z0 + 0.5 then back else z0,
				z1 = if math.max(az, bz) >= area.z1 - 0.5 then front else z1,
			}
			for _, x in { box.x0, box.x1 } do
				table.insert(cuts.x, math.clamp(x, left, right))
			end
			for _, z in { box.z0, box.z1 } do
				table.insert(cuts.z, math.clamp(z, back, front))
			end
			local clear = if room.built > 0 then 1 elseif room.busy then BUSY else BARE
			table.insert(boxes, { id = spot.id, clear = clear, box = box })
		end
		table.sort(cuts.x)
		table.sort(cuts.z)
		-- Cell by cell, those next to each other in one. No two panes may overlap.
		for j = 1, #cuts.z - 1 do
			local z0, z1 = cuts.z[j], cuts.z[j + 1]
			local from, id, clear = left, nil :: string?, 1
			local function finish(to: number)
				if clear < 1 and to - from > 0.01 and z1 - z0 > 0.01 then
					local x, z = (from + to) / 2, (z0 + z1) / 2
					table.insert(list, {
						id = id,
						at = { View.EYE.X + (x - View.EYE.X) * k, HANG, View.EYE.Z + (z - View.EYE.Z) * k },
						size = { (to - from) * k, (z1 - z0) * k },
						clear = clear,
					})
				end
				from = to
			end
			for i = 1, #cuts.x - 1 do
				local x, z = (cuts.x[i] + cuts.x[i + 1]) / 2, (z0 + z1) / 2
				local now, much: any = nil, open
				for _, each in boxes do
					local b = each.box
					if x > b.x0 and x < b.x1 and z > b.z0 and z < b.z1 then
						now, much = each.id, each.clear
					end
				end
				if now ~= id or much ~= clear then
					finish(cuts.x[i])
					id, clear = now, much
				end
			end
			finish(right)
		end
	end
	return list
end

-- The pale edge along everything that was cut, so one sees where a room ends, and
-- a low lip where the south wall was. `north` is whether the rooms behind the
-- walled up tunnel are known.
function View.cut(north: boolean): Sketch.Sketch
	local s = Sketch.new(0, 0, 0)
	local more: { clear: number?, solid: boolean?, turn: { number }? } = { solid = false }
	local function top(x0: number, z0: number, x1: number, z1: number, high: number)
		s:box("plaster", TOP, { x0, high, z0 }, { x1, high + 0.12, z1 }, more)
	end
	local wide = HALL.x
	top(-wide - 1, HALL.north - 1, wide + 1, HALL.north, CUT)
	top(-wide - 1, HALL.north, -wide, HALL.south + 1, CUT)
	top(wide, HALL.north, wide + 1, HALL.south + 1, CUT)
	top(WING.to, WING.south, WING.to + 1, HALL.south + 1, CUT)
	if north then
		top(WING.from, HALL.north - 1, WING.to + 1, HALL.north, CUT)
		top(WING.to, HALL.north, WING.to + 1, WING.north, CUT)
	else -- nothing but earth
		s:box(
			"soil",
			{ 60, 55, 48 },
			{ WING.from, Spots.HIGH - 0.1, HALL.north - 1 },
			{ WING.to + 1, CUT + 0.1, WING.north + 0.05 },
			more
		)
	end
	for _, z in { -RANGE.z - 1, RANGE.z } do
		top(RANGE.from, z, RANGE.to, z + 1, Spots.HIGH)
	end
	for _, run in { { -wide - 1, 26, 0 }, { 26, wide, PIT }, { WING.from, WING.to, 0 } } do
		s:box(
			"concrete",
			{ 120, 116, 106 },
			{ run[1], -4, HALL.south },
			{ run[2], run[3] + LIP, HALL.south + 1 },
			more
		)
		top(run[1], HALL.south, run[2], HALL.south + 1, run[3] + LIP)
	end
	return s
end

return View
