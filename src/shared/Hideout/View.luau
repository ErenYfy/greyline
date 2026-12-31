--!strict
-- The hideout seen from above: where the camera stands, what is cut away, and the
-- light that tells the rooms apart. What is built glows, what isn't lies in the
-- dark. None of this is there once you are down in it.
local Sketch = require("../Map/Sketch")
local Spots = require("./Spots")

type Colour = Sketch.Colour

export type Lamp = {
	id: string, -- of its station
	at: { number },
	range: number,
	bright: number,
	colour: Colour,
	cone: number, -- degrees, straight down
}

-- `built`: how many levels it has. `busy`: somebody works on its next one.
export type Room = { built: number, busy: boolean, known: boolean }

local View = {}

-- From far away through a long lens, so walls stand upright and no room looks
-- bigger than another. Room is left below for a row of tiles (HideoutLayout).
View.EYE = Vector3.new(16, 232, 172)
View.AT = Vector3.new(16, 0, -1.5)
View.FIELD = 20

-- What there is besides the lamps: just enough to see that a dark room is one.
View.AMBIENT = { 92, 98, 110 } :: Colour
View.EXPOSURE = 0.35

local CUT = 17 -- where the walls end (Shell)
local TOP: Colour = { 246, 240, 226 } -- the cut through a wall
local LIP = 1 -- what is left of the south wall
local HALL, RANGE, WING, PIT = Spots.HALL, Spots.RANGE, Spots.WING, Spots.PIT

local POWER: Colour = { 255, 226, 184 } -- the generator runs
local CANDLE: Colour = { 255, 178, 104 } -- it doesn't
local BUSY: Colour = { 255, 190, 84 }
local COLD: Colour = { 128, 156, 196 } -- nobody has touched it

-- Above this one looks in from outside: no ceilings, no south wall. Everybody who
-- stands anywhere in it has their eyes below.
View.LOW = 12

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

-- The lamp over a station.
function View.lamp(id: string, room: Room, power: boolean): Lamp?
	if not room.known then
		return nil
	end
	local spot = Spots.spot(id)
	local wide, deep = Spots.size(spot)
	local x, z = Spots.at(spot, 0, deep / 2)
	local long = math.max(wide * 2, deep)
	local high = math.clamp(long * 0.75, 9, 17)
	local colour, bright = COLD, 0.4
	if room.busy then
		colour, bright = BUSY, 1.1
	elseif room.built > 0 then
		colour, bright = if power then POWER else CANDLE, if power then 1.2 else 1.5
	end
	return {
		id = id,
		at = { x, spot.y + high, z },
		range = high + 9,
		bright = bright,
		colour = colour,
		cone = math.clamp(math.deg(math.atan(long * 0.62 / high)) * 2.7, 90, 140),
	}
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
