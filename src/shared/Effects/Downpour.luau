--!strict
-- How rain is made up: fine streaks close by and thicker ones further off, so
-- each is about as thin to the eye, and where water runs off a roof.
local Downpour = {}

export type Layer = {
	share: number, -- of all streaks
	from: number, -- studs from the eyes
	to: number,
	thick: number,
	long: number,
	clear: number,
	rise: number, -- studs above the eyes at which they come into view
	sink: number, -- and below, at which they leave it
}

Downpour.MOST = 840 -- streaks in the heaviest rain
Downpour.FALL = 72 -- studs per second

Downpour.LAYERS = {
	{ share = 0.3, from = 2.5, to = 9, thick = 0.012, long = 0.85, clear = 0.62, rise = 7, sink = 7 },
	{ share = 0.42, from = 9, to = 24, thick = 0.024, long = 1.9, clear = 0.6, rise = 15, sink = 14 },
	{ share = 0.28, from = 24, to = 52, thick = 0.05, long = 3.4, clear = 0.62, rise = 28, sink = 26 },
} :: { Layer }

-- Which layer streak number `i` is in. Any number of streaks is mixed alike.
function Downpour.layer(i: number): number
	local at = (i * 0.618034) % 1
	for n, layer in Downpour.LAYERS do
		at -= layer.share
		if at < 0 then
			return n
		end
	end
	return #Downpour.LAYERS
end

-- How far from the eyes it falls, evenly over the ring. `r` is 0 to 1.
function Downpour.away(layer: Layer, r: number): number
	return math.sqrt(layer.from ^ 2 + (layer.to ^ 2 - layer.from ^ 2) * r)
end

-- A light at height `lamp` over a wet street is mirrored in it: how far along the
-- way from the eyes to its foot, 0 to 1, for eyes at height `eye`.
function Downpour.mirror(eye: number, lamp: number): number
	return math.clamp(eye / math.max(0.1, eye + lamp), 0, 1)
end

-- Rain that falls through light. In a black night only these streaks are seen.
Downpour.GLINTS = 200 -- at once, in the heaviest rain
Downpour.POOL = 12 -- studs around a lamp at which they still catch its light
Downpour.BEAM = 34 -- studs along the own light
local BRIGHT = 0.8 -- of a streak where it is brightest
local CLOSE = 11 -- studs from the own light at which half of it is left

-- How much of its light a lamp gives a drop this many studs from it, 0 to 1.
-- Lamps hang under a shade, so nothing above one is lit.
function Downpour.lit(offset: Vector3): number
	if offset.Y > 0.3 then
		return 0
	end
	return BRIGHT * math.clamp(1 - offset.Magnitude / Downpour.POOL, 0, 1) ^ 1.3
end

-- And the own light: `half` degrees from its middle to its edge.
function Downpour.beamed(offset: Vector3, look: Vector3, half: number): number
	local away = offset.Magnitude
	if away < 0.5 or away > Downpour.BEAM then
		return 0
	end
	local off = math.deg(math.acos(math.clamp(offset:Dot(look) / away, -1, 1)))
	local edge = math.clamp((half - off) / (half * 0.5), 0, 1)
	return BRIGHT * edge * (1 - away / Downpour.BEAM) ^ 0.5 / (1 + (away / CLOSE) ^ 2)
end

-- What is below a point up in the sky, if anything.
export type Down = (x: number, z: number) -> { y: number, normal: Vector3 }?

-- Water runs along the edge from `a` to `b` and falls down to `floor`.
export type Edge = { a: Vector3, b: Vector3, floor: number }

local STEP = 6 -- studs between the two looks down
local DEEP = 6.5 -- studs it falls at least, or it's no roof
local HALVES = 6 -- gives the edge to a tenth of a stud
local INSIDE = 2 -- studs, narrower is a wall or a pole
local ALONG = 1.5 -- studs between the two ends that are looked for
local UPHILL = 0.12 -- water doesn't run up to an edge
local FLAT = 0.35 -- steeper is no roof
local OUT = 0.12 -- studs from the edge at which the drops fall

-- From high ground at `from` along `way` to where it breaks off.
local function breaks(down: Down, x: number, z: number, way: Vector3): (Vector3?, number, Vector3?)
	local near, far = down(x, z), down(x + way.X * STEP, z + way.Z * STEP)
	if near == nil or near.normal.Y < FLAT then
		return nil, 0, nil
	end
	local low, high = 0, STEP
	local top, below = near, far
	-- A sloping roof gets lower towards its edge, so each look compares with the last one on it.
	for _ = 1, HALVES do
		local middle = (low + high) / 2
		local here = down(x + way.X * middle, z + way.Z * middle)
		if here and top.y - here.y < DEEP * 0.5 then
			low, top = middle, here
		else
			high, below = middle, here
		end
	end
	if below == nil or top.y - below.y < DEEP then
		return nil, 0, nil
	end
	return Vector3.new(x + way.X * low, top.y, z + way.Z * low), below.y, top.normal
end

-- Looks for the edge of a roof, from (x, z) towards `way` (level, one stud long).
function Downpour.edge(down: Down, x: number, z: number, way: Vector3): Edge?
	local a, floor, normal = breaks(down, x, z, way)
	if a == nil or normal == nil or normal:Dot(way) < -UPHILL then
		return nil
	end
	local inside = down(a.X - way.X * INSIDE, a.Z - way.Z * INSIDE)
	if inside == nil or math.abs(inside.y - a.Y) > INSIDE * 1.5 then
		return nil
	end
	local aside = Vector3.new(-way.Z, 0, way.X) * ALONG
	local start = a - way * (STEP / 2) + aside
	local b, floorB = breaks(down, start.X, start.Z, way)
	if b == nil or math.abs(b.Y - a.Y) > 1 or (b - a).Magnitude > ALONG * 2 then
		return nil
	end
	local out = way * OUT
	return { a = a + out, b = b + out, floor = math.max(floor, floorB) }
end

Downpour.DRIP = 85 -- studs per second squared

-- How far below the edge a drop is after `t` seconds, and how long it takes down.
function Downpour.fallen(t: number): number
	return Downpour.DRIP / 2 * t * t
end

function Downpour.takes(deep: number): number
	return math.sqrt(2 * deep / Downpour.DRIP)
end

return Downpour
